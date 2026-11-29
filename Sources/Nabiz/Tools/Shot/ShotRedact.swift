// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import Vision

/// "Hide sensitive info": reads the text in a screenshot on this Mac and covers emails, phone numbers, card
/// numbers, IBANs, IP addresses and key-like tokens with black boxes, each an ordinary mark that can be moved or
/// removed. Nothing is sent anywhere.
enum ShotRedact {
    enum Kind: String, Sendable {
        case email, phone, card, iban, ip, token
    }

    struct Match: Equatable, Sendable {
        let kind: Kind
        let range: Range<String.Index>
    }

    // MARK: Finding

    private static let patterns: [(Kind, String)] = [
        (.email, #"[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}"#),
        (.iban, #"(?<![A-Za-z0-9])[A-Z]{2}\d{2}(?:[ ]?[A-Z0-9]{4}){2,7}(?:[ ]?[A-Z0-9]{1,4})?(?![A-Za-z0-9])"#),
        (.card, #"(?<![\d])(?:\d[ \-]?){12,18}\d(?![\d])"#),
        (.ip, #"(?<![\d.])(?:(?:25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)\.){3}(?:25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)(?![\d.])"#),
        (.ip, #"(?<![0-9A-Fa-f:])(?:[0-9A-Fa-f]{1,4}:){7}[0-9A-Fa-f]{1,4}(?![0-9A-Fa-f:])"#),
        (.token, #"(?<![A-Za-z0-9])(?:sk|pk|rk|ghp|gho|ghs|github_pat|xox[abprs]|AKIA|AIza)[A-Za-z0-9_\-]{12,}"#),
        (.token, #"(?<![A-Za-z0-9+/=_\-])[A-Za-z0-9+/=_\-]{24,}(?![A-Za-z0-9+/=_\-])"#),
        (.phone, #"(?<![\d+])(?:\+\d{1,3}[ .\-]?)?\(?\d{2,4}\)?[ .\-]?\d{3}[ .\-]?\d{2,4}(?:[ .\-]?\d{2})?(?!\d)"#),
    ]

    /// Everything sensitive in one line of text, first come first served where two overlap (keys before phone
    /// numbers, so the digits inside a key aren't taken for one).
    static func find(_ text: String) -> [Match] {
        let ns = text as NSString
        var taken: [NSRange] = []
        var found: [Match] = []
        for (kind, pattern) in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            for result in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
                let range = result.range
                guard !taken.contains(where: { NSIntersectionRange($0, range).length > 0 }),
                      accepts(kind, ns.substring(with: range)), let swiftRange = Range(range, in: text) else { continue }
                taken.append(range)
                found.append(Match(kind: kind, range: swiftRange))
            }
        }
        return found.sorted { $0.range.lowerBound < $1.range.lowerBound }
    }

    /// The checks a pattern alone can't make: a card's Luhn digit, an IBAN's checksum, a phone's length, a token's mix.
    private static func accepts(_ kind: Kind, _ text: String) -> Bool {
        let digits = text.filter(\.isNumber)
        switch kind {
        case .email, .ip: return true
        case .card: return (13...19).contains(digits.count) && luhn(digits)
        case .iban: return ibanValid(text)
        case .phone: return (10...13).contains(digits.count)
        case .token:
            let letters = text.filter(\.isLetter)
            guard !digits.isEmpty, !letters.isEmpty else { return false }
            let hex = text.allSatisfy(\.isHexDigit) && text.count >= 32
            let mixedCase = letters.contains(where: \.isUppercase) && letters.contains(where: \.isLowercase)
            return hex || mixedCase || text.contains("_") || text.contains("-")
        }
    }

    /// The Luhn check every card number passes.
    static func luhn(_ digits: String) -> Bool {
        let values = digits.compactMap(\.wholeNumberValue)
        guard values.count == digits.count, values.count > 1 else { return false }
        let sum = values.reversed().enumerated().reduce(0) { total, item in
            guard item.offset % 2 == 1 else { return total + item.element }
            let doubled = item.element * 2
            return total + (doubled > 9 ? doubled - 9 : doubled)
        }
        return sum % 10 == 0
    }

    /// ISO 13616: the country's length is not checked, only the mod-97 checksum (TR IBANs are 26 characters).
    static func ibanValid(_ text: String) -> Bool {
        let compact = text.replacingOccurrences(of: " ", with: "").uppercased()
        guard (15...34).contains(compact.count), compact.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) else { return false }
        if compact.hasPrefix("TR") && compact.count != 26 { return false }
        let moved = compact.dropFirst(4) + compact.prefix(4)
        var remainder = 0
        for character in moved {
            let value: Int
            if let digit = character.wholeNumberValue { value = digit } else if let ascii = character.asciiValue { value = Int(ascii) - 55 } else { return false }
            for digit in String(value) {
                remainder = (remainder * 10 + (digit.wholeNumberValue ?? 0)) % 97
            }
        }
        return remainder == 1
    }

    // MARK: Covering

    /// Reads the screenshot and adds a black box over each find, all as one undo step. Returns how many.
    @MainActor
    static func hideSensitive(in doc: ShotDocument) async -> Int {
        let image = doc.image
        // Self.boxes: the local constant would otherwise shadow the function inside its own closure.
        let found: [CGRect] = await Task.detached(priority: .userInitiated) { Self.boxes(in: image) }.value
        guard !found.isEmpty else { return 0 }
        let size = doc.bounds.size
        let marks = found.map { (box: CGRect) -> ShotItem in
            // Vision's boxes are 0…1 from the bottom-left; marks are points from the top-left, with a little room.
            // Spelled out in steps so older compilers type-check it in time.
            let x: CGFloat = box.minX * size.width
            let y: CGFloat = (1 - box.maxY) * size.height
            let width: CGFloat = box.width * size.width
            let height: CGFloat = box.height * size.height
            let rect = CGRect(x: x, y: y, width: width, height: height).insetBy(dx: -2, dy: -2)
            return ShotItem(kind: .blur, start: rect.origin, end: CGPoint(x: rect.maxX, y: rect.maxY), ink: ShotInk.palette[6], size: .medium, style: 2)
        }
        doc.checkpoint()
        doc.items.append(contentsOf: marks)
        doc.selection = nil
        return marks.count
    }

    /// Where the sensitive bits are, as Vision's normalised boxes.
    nonisolated private static func boxes(in image: CGImage) -> [CGRect] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        request.recognitionLanguages = ["tr-TR", "en-US"]
        do {
            try VNImageRequestHandler(cgImage: image).perform([request])
        } catch {
            return []
        }
        var boxes: [CGRect] = []
        for observation in request.results ?? [] {
            guard let candidate = observation.topCandidates(1).first else { continue }
            for match in find(candidate.string) {
                if let box = try? candidate.boundingBox(for: match.range)?.boundingBox { boxes.append(box) }
            }
        }
        return boxes
    }
}
