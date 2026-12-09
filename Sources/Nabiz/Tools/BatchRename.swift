// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import CoreServices
import Foundation
import ImageIO

/// Renaming many files at once from the file tools: "rename Holiday ###", "rename date", "rename IMG_=>Holiday ",
/// "rename lower". What each file will be called is worked out first (pure, tested), then done in two steps through
/// temporary names so swaps (a→b, b→a) work and nothing is ever written over.
enum BatchRename {
    enum Rule: Equatable, Sendable {
        /// "Holiday ###": the #s become 001, 002… in the files' order. `digits` 0 is a name typed without #s:
        /// one file gets just the name, several get "Holiday 1", "Holiday 2"…
        case numbered(prefix: String, digits: Int, suffix: String)
        /// When the photo was taken (else when the file was made): "2026-12-09 14.30.05".
        case date
        /// Find and replace in the name, never in the extension.
        case replace(find: String, with: String)
        case lower, upper, title
    }

    /// One file's old and new place.
    struct Change: Equatable, Sendable {
        let from: URL
        let to: URL
    }

    // MARK: Reading what was typed

    /// The words that start a rename: "rename", "adlandır", "isim" (with or without Turkish letters). Not "ad": it is
    /// on the way to typing "add" in the tools' search.
    static let keywords: Set<String> = ["rename", "adlandir", "isim"]

    /// Only the keyword, nothing after it yet: the row says what can be typed.
    static func isKeywordOnly(_ query: String) -> Bool {
        keywords.contains(Fuzzy.fold(query.trimmingCharacters(in: .whitespaces)))
    }

    /// "rename Holiday ###" → its rule. The text after the arrow keeps its spaces ("IMG_=>Holiday " gives
    /// "Holiday 0001"), so the query is read as typed, not trimmed.
    static func parse(_ query: String) -> Rule? {
        let text = query.drop(while: \.isWhitespace)
        guard let space = text.firstIndex(where: \.isWhitespace),
              keywords.contains(Fuzzy.fold(String(text[..<space]))) else { return nil }
        let rest = String(text[text.index(after: space)...])
        guard !rest.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }

        if let arrow = rest.range(of: "=>") {
            var find = String(rest[..<arrow.lowerBound]).drop(while: \.isWhitespace)
            var replacement = Substring(rest[arrow.upperBound...])
            // "IMG_ => Holiday": one space on both sides of the arrow is only spacing.
            if find.hasSuffix(" "), replacement.hasPrefix(" ") {
                find = find.dropLast()
                replacement = replacement.dropFirst()
            }
            guard !find.isEmpty else { return nil }
            return .replace(find: String(find), with: String(replacement))
        }
        let word = Fuzzy.fold(rest.trimmingCharacters(in: .whitespaces))
        switch word {
        case "date", "tarih", "tarihe gore", "by date": return .date
        case "lower", "lowercase", "kucuk", "kucuk harf", "kucuk harfle": return .lower
        case "upper", "uppercase", "buyuk", "buyuk harf", "buyuk harfle": return .upper
        case "title", "title case", "baslik", "bas harfler", "ilk harfler buyuk": return .title
        default: break
        }
        let name = rest.trimmingCharacters(in: .whitespaces)
        if let hashes = name.firstRange(of: /#+/) {
            return .numbered(prefix: String(name[..<hashes.lowerBound]), digits: name[hashes].count,
                             suffix: String(name[hashes.upperBound...]))
        }
        // "rename Holiday": one file gets just that; several get "Holiday 1", "Holiday 2"…
        return .numbered(prefix: name, digits: 0, suffix: "")
    }

    // MARK: Planning

    /// The new name (without the extension) the rule gives the file at `index` of `count`; nil leaves it as it is.
    static func newBase(_ rule: Rule, base: String, index: Int, count: Int, date: Date?, turkish: Bool,
                        timeZone: TimeZone = .current) -> String? {
        let locale = Locale(identifier: turkish ? "tr_TR" : "en_US")
        let made: String
        switch rule {
        case .numbered(let prefix, let digits, let suffix):
            if digits == 0 {
                made = count == 1 ? prefix : "\(prefix) \(index + 1)"
            } else {
                let number = String(index + 1)
                made = prefix + String(repeating: "0", count: max(0, digits - number.count)) + number + suffix
            }
        case .date:
            guard let date else { return nil }
            made = stamp(date, timeZone: timeZone)
        case .replace(let find, let with):
            made = base.replacingOccurrences(of: find, with: with)
        case .lower: made = base.lowercased(with: locale)
        case .upper: made = base.uppercased(with: locale)
        case .title: made = base.capitalized(with: locale)
        }
        // A slash or colon can't be in a name Finder shows; an empty name keeps the old one.
        let clean = made.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        return clean.trimmingCharacters(in: .whitespaces).isEmpty ? nil : clean
    }

    /// "2026-12-09 14.30.05": sorts by time in Finder and has no colons.
    static func stamp(_ date: Date, timeZone: TimeZone = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd HH.mm.ss"
        return formatter.string(from: date)
    }

    /// What every file will be called, in the order given. Files whose name stays the same are left out. A name already
    /// used by another file of the set or by a file outside it gets " 2", " 3"… (two photos taken in the same second
    /// too). `exists` is asked about files outside the set; the set's own names are free once they move away.
    static func plan(_ rule: Rule, files: [URL], dates: [Date?] = [], turkish: Bool, timeZone: TimeZone = .current,
                     exists: (URL) -> Bool = { FileManager.default.fileExists(atPath: $0.path) }) -> [Change] {
        let sources = Set(files.map(key))
        let wanted: [String?] = files.enumerated().map { index, url in
            let base = url.deletingPathExtension().lastPathComponent
            let date = dates.indices.contains(index) ? dates[index] : nil
            guard let made = newBase(rule, base: base, index: index, count: files.count, date: date, turkish: turkish,
                                     timeZone: timeZone) else { return nil }
            return made == base ? nil : made
        }
        // Names that stay are taken first, so nothing moves onto them.
        var taken = Set(zip(files, wanted).filter { $0.1 == nil }.map { key($0.0) })
        var changes: [Change] = []
        for (url, base) in zip(files, wanted) {
            guard let base else { continue }
            let folder = url.deletingLastPathComponent()
            let ext = url.pathExtension
            func candidate(_ number: Int) -> URL {
                let name = number == 1 ? base : "\(base) \(number)"
                return folder.appendingPathComponent(ext.isEmpty ? name : "\(name).\(ext)")
            }
            var number = 1
            var found = false
            // Bounded, so a folder that somehow answers "taken" to every name can't hang the launcher.
            while number < 10_000 {
                let target = candidate(number)
                let id = key(target)
                // Its own name in other letters ("IMG.JPG" → "img.JPG") is fine: it is the same file.
                let ownName = id == key(url)
                if !taken.contains(id), ownName || sources.contains(id) || !exists(target) {
                    found = true
                    break
                }
                number += 1
            }
            guard found else {
                taken.insert(key(url))
                continue
            }
            let target = candidate(number)
            taken.insert(key(target))
            if target.lastPathComponent != url.lastPathComponent { changes.append(Change(from: url, to: target)) }
        }
        return changes
    }

    /// Mac disks ignore case and how accents are stored: "Foto.jpg" and "foto.JPG" are one name.
    private static func key(_ url: URL) -> String {
        url.standardizedFileURL.path.precomposedStringWithCanonicalMapping.lowercased()
    }

    // MARK: Doing it

    enum Failure: LocalizedError {
        case taken(String)
        var errorDescription: String? {
            switch self {
            case .taken(let name): L("“\(name)” adında bir dosya var", "There is already a file called “\(name)”")
            }
        }
    }

    /// Renames them all or none: first each to a temporary name beside it, then to its new name. A name taken in the
    /// meantime, or any other error, puts back what was already moved. Never writes over a file.
    @discardableResult
    static func apply(_ changes: [Change]) throws -> [Change] {
        let manager = FileManager.default
        let sources = Set(changes.map { key($0.from) })
        // Checked again right before acting: a file may have appeared since the rows were drawn.
        for change in changes where !sources.contains(key(change.to)) && manager.fileExists(atPath: change.to.path) {
            throw Failure.taken(change.to.lastPathComponent)
        }
        var done: [(from: URL, to: URL)] = []
        do {
            var parked: [(temp: URL, to: URL)] = []
            for change in changes {
                let temp = change.from.deletingLastPathComponent()
                    .appendingPathComponent(".nabiz-rename-\(UUID().uuidString)-\(change.from.lastPathComponent)")
                try manager.moveItem(at: change.from, to: temp)
                done.append((change.from, temp))
                parked.append((temp, change.to))
            }
            for item in parked {
                guard !manager.fileExists(atPath: item.to.path) else { throw Failure.taken(item.to.lastPathComponent) }
                try manager.moveItem(at: item.temp, to: item.to)
                done.append((item.temp, item.to))
            }
        } catch {
            for move in done.reversed() { try? manager.moveItem(at: move.to, to: move.from) }
            throw error
        }
        return changes
    }

    /// Puts the names back: the same changes the other way round, for those still where the rename left them.
    @discardableResult
    static func undo(_ changes: [Change]) throws -> [Change] {
        let back = changes.filter { FileManager.default.fileExists(atPath: $0.to.path) }.map { Change(from: $0.to, to: $0.from) }
        return try apply(back)
    }

    // MARK: Dates

    /// When the photo was taken (its EXIF date), else when the video or document says it was made, else when the
    /// file was created on the disk.
    static func takenDate(_ url: URL, timeZone: TimeZone = .current) -> Date? {
        if let source = CGImageSourceCreateWithURL(url as CFURL, nil),
           let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] {
            let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any]
            let tiff = properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
            let text = (exif?[kCGImagePropertyExifDateTimeOriginal] ?? exif?[kCGImagePropertyExifDateTimeDigitized]
                ?? tiff?[kCGImagePropertyTIFFDateTime]) as? String
            if let text, let date = exifDate(text, timeZone: timeZone) { return date }
        }
        if let item = MDItemCreateWithURL(nil, url as CFURL),
           let date = MDItemCopyAttribute(item, kMDItemContentCreationDate) as? Date {
            return date
        }
        return (try? url.resourceValues(forKeys: [.creationDateKey]))?.creationDate
    }

    /// "2026:12:09 14:30:05", as cameras write it (local time, no zone).
    static func exifDate(_ text: String, timeZone: TimeZone = .current) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
        return formatter.date(from: text.trimmingCharacters(in: .whitespaces.union(.controlCharacters)))
    }
}
