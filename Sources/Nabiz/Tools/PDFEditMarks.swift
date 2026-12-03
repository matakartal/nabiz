// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import CoreText
import PDFKit

/// What the editor adds that becomes part of the page when saved: changed text, pictures, signatures and
/// blacked-out areas. Everything else (highlights, drawings, shapes, notes, text boxes) stays an ordinary PDF
/// annotation, which Preview and every other app can still change.
class PageMark: PDFAnnotation {
    init(bounds: CGRect) {
        super.init(bounds: bounds, forType: .stamp, withProperties: nil)
        // The editor's overlay draws it, sharp at any zoom; PDFKit would draw it blurred.
        shouldDisplay = false
    }

    required init?(coder: NSCoder) { nil }

    /// Can be dragged bigger or smaller.
    var resizable: Bool { true }
    /// Keeps its shape when resized (pictures).
    var keepsAspect: Bool { false }
}

/// A line of the page's own text, rewritten: the old line is taken out of the page when saved (or covered,
/// when it can't be), and the new one is written in its place in a matching font.
final class TextEditMark: PageMark {
    /// Where the old line was on the page, and what it said.
    let line: CGRect
    let before: String
    var text: String { didSet { fit() } }
    var typeface: NSFont { didSet { fit() } }
    var textColor: NSColor
    /// The paper's colour around the line, painted over the old text.
    var fill: NSColor
    /// Paint over the old line too (it couldn't be taken out of the page).
    var covers = true

    init(line: CGRect, before: String, font: NSFont, textColor: NSColor, fill: NSColor) {
        self.line = line
        self.before = before
        self.text = before
        self.typeface = font
        self.textColor = textColor
        self.fill = fill
        super.init(bounds: line)
        fit()
    }

    required init?(coder: NSCoder) { nil }

    override var resizable: Bool { false }

    /// Where the letters sit: the old line's bottom is its lowest letter's tail.
    var baseline: CGFloat { line.minY - typeface.descender }

    var textWidth: CGFloat { CTLineGetTypographicBounds(PDFTools.line(text, size: typeface.pointSize, color: textColor.cgColor, font: typeface), nil, nil, nil) }

    private func fit() {
        bounds = CGRect(x: line.minX - 1, y: line.minY - 1, width: max(line.width, textWidth) + 2, height: line.height + 2)
    }

    override func draw(with box: PDFDisplayBox, in context: CGContext) {
        context.saveGState()
        if covers {
            context.setFillColor(fill.cgColor)
            context.fill(bounds)
        }
        context.textMatrix = .identity
        context.textPosition = CGPoint(x: line.minX, y: baseline)
        CTLineDraw(PDFTools.line(text, size: typeface.pointSize, color: textColor.cgColor, font: typeface), context)
        context.restoreGState()
    }
}

/// A picture or a signature, placed on the page.
final class ImageMark: PageMark {
    let image: CGImage

    init(image: CGImage, bounds: CGRect) {
        self.image = image
        super.init(bounds: bounds)
    }

    required init?(coder: NSCoder) { nil }

    override var keepsAspect: Bool { true }

    override func draw(with box: PDFDisplayBox, in context: CGContext) {
        context.saveGState()
        context.interpolationQuality = .high
        context.draw(image, in: bounds)
        context.restoreGState()
    }
}

/// An area blacked out for good: when saved, the page becomes a picture with the area black, so nothing under it
/// (text, pictures, drawings) can be got back; the rest of the text stays searchable.
final class RedactMark: PageMark {
    override func draw(with box: PDFDisplayBox, in context: CGContext) {
        context.saveGState()
        context.setFillColor(CGColor(gray: 0, alpha: 1))
        context.fill(bounds)
        context.restoreGState()
    }
}

extension PDFTools {
    static func line(_ text: String, size: CGFloat, color: CGColor, font: NSFont) -> CTLine {
        let attributes: [NSAttributedString.Key: Any] = [.font: font.pointSize == size ? font : NSFont(descriptor: font.fontDescriptor, size: size) ?? font,
                                                         NSAttributedString.Key(kCTForegroundColorAttributeName as String): color]
        return CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
    }

    /// The font a PDF's text was set in, or the nearest one this Mac has: embedded fonts carry a made-up prefix
    /// ("ABCDEF+Arial-BoldMT"), and some only exist inside the file.
    static func matchingFont(_ font: NSFont?, size: CGFloat) -> NSFont {
        let size = max(4, size)
        guard let font else { return NSFont(name: "Helvetica", size: size) ?? .systemFont(ofSize: size) }
        var name = font.fontName
        if let plus = name.firstIndex(of: "+"), name.distance(from: name.startIndex, to: plus) == 6 { name = String(name[name.index(after: plus)...]) }
        if let exact = NSFont(name: name, size: size), !exact.fontName.hasPrefix(".") { return exact }
        let lower = name.lowercased()
        let family: String
        if ["courier", "mono", "consol", "menlo", "code"].contains(where: lower.contains) {
            family = "Courier"
        } else if ["times", "serif", "georgia", "garamond", "roman", "cambria", "minion", "book", "palatino", "baskerville"].contains(where: lower.contains)
                    && !lower.contains("sans") {
            family = "Times New Roman"
        } else {
            family = "Helvetica"
        }
        var traits: NSFontTraitMask = []
        if lower.contains("bold") || lower.contains("black") || lower.contains("heavy") || lower.contains("semibold") { traits.insert(.boldFontMask) }
        if lower.contains("italic") || lower.contains("oblique") { traits.insert(.italicFontMask) }
        return NSFontManager.shared.font(withFamily: family, traits: traits, weight: 5, size: size)
            ?? NSFont(name: family, size: size) ?? .systemFont(ofSize: size)
    }

    /// The colour of the paper around `rect`: the most common colour just outside it.
    static func paperColor(around rect: CGRect, on page: PDFPage) -> NSColor {
        let area = rect.insetBy(dx: -3, dy: -3)
        let scale: CGFloat = 2
        let width = Int(area.width * scale), height = Int(area.height * scale)
        guard width > 2, height > 2,
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return .white }
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.scaleBy(x: scale, y: scale)
        context.translateBy(x: -area.minX, y: -area.minY)
        if let ref = page.pageRef { context.drawPDFPage(ref) }
        guard let data = context.data?.assumingMemoryBound(to: UInt8.self) else { return .white }
        var counts: [UInt32: Int] = [:]
        func sample(_ x: Int, _ y: Int) {
            let at = (y * width + x) * 4
            // Rounded a little, so the paper's faint noise counts as one colour.
            let key = UInt32(data[at] & 0xF8) << 16 | UInt32(data[at + 1] & 0xF8) << 8 | UInt32(data[at + 2] & 0xF8)
            counts[key, default: 0] += 1
        }
        for x in 0..<width { sample(x, 0); sample(x, 1); sample(x, height - 1); sample(x, height - 2) }
        for y in 0..<height { sample(0, y); sample(1, y); sample(width - 1, y); sample(width - 2, y) }
        guard let common = counts.max(by: { $0.value < $1.value })?.key else { return .white }
        let channel = { (shift: UInt32) in CGFloat((common >> shift) & 0xFF | 0x04) / 255 }
        return NSColor(srgbRed: channel(16), green: channel(8), blue: channel(0), alpha: 1)
    }

    /// The page's text outside `rects`, in pieces with where each sits, so it can be written again invisibly.
    static func textPieces(of page: PDFPage, avoiding rects: [CGRect]) -> [(text: String, rect: CGRect)] {
        guard let string = page.string as NSString?, let all = page.selection(for: page.bounds(for: .mediaBox)) else { return [] }
        var pieces: [(String, CGRect)] = []
        for line in all.selectionsByLine() {
            let range = line.range(at: 0, on: page)
            guard range.location != NSNotFound, range.length > 0, NSMaxRange(range) <= string.length else { continue }
            var text = ""
            var rect = CGRect.null
            func flush() {
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty, !rect.isNull { pieces.append((trimmed, rect)) }
                text = ""
                rect = .null
            }
            for index in range.location..<NSMaxRange(range) {
                let bounds = page.characterBounds(at: index)
                if rects.contains(where: { $0.intersects(bounds) }) {
                    flush()
                    continue
                }
                let character = string.substring(with: NSRange(location: index, length: 1))
                if character == "\n" || character == "\r" { continue }
                text += character
                if bounds.width > 0, bounds.height > 0 { rect = rect.union(bounds) }
            }
            flush()
        }
        return pieces
    }

    /// Saves what was done in the editor to a new file: changed lines are taken out of the pages and written again,
    /// pictures and signatures become part of the page, blacked-out areas are gone for good, and everything else
    /// stays a normal annotation. Returns how many changed lines could only be covered, not taken out.
    @discardableResult
    static func saveEdited(_ document: PDFDocument, original: URL, to output: URL) throws -> Int {
        var marks: [Int: [PageMark]] = [:]
        for index in 0..<document.pageCount {
            let found = document.page(at: index)?.annotations.compactMap { $0 as? PageMark } ?? []
            if !found.isEmpty { marks[index] = found }
        }
        try FileManager.default.createDirectory(at: output.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard !marks.isEmpty else {
            guard document.write(to: output) else { throw FileToolError.cantWrite(output.lastPathComponent) }
            return 0
        }
        let lines = marks.mapValues { $0.compactMap { ($0 as? TextEditMark)?.line.insetBy(dx: 0, dy: 1) } }.filter { !$0.value.isEmpty }
        let redactions = marks.mapValues { $0.compactMap { $0 is RedactMark ? $0.bounds : nil } }.filter { !$0.value.isEmpty }

        // The pages to draw from: the original's, with the changed lines taken out where that works.
        var base: PDFDocument?
        if !lines.isEmpty || !redactions.isEmpty {
            var source = try? Data(contentsOf: original)
            if let data = source, (try? PDFRaw(data)) == nil, let plain = PDFDocument(url: original), !plain.isLocked {
                // Encrypted with only limits (or damaged in a way PDFKit forgives): PDFKit's own copy, written plainly.
                source = plain.dataRepresentation()
            }
            let wanted = lines.merging(redactions) { $0 + $1 }
            if let data = source, let cleaned = try? removeText(data, lines: wanted), let drawn = PDFDocument(data: cleaned.data),
               drawn.pageCount == document.pageCount {
                base = drawn
            }
        }
        let pages = base ?? document

        var leftovers = 0
        for (index, list) in marks {
            guard let page = pages.page(at: index) else { continue }
            for mark in list.compactMap({ $0 as? TextEditMark }) {
                // Still some of the old text there: paint the paper over it.
                let left = base == nil ? mark.before : (page.selection(for: mark.line.insetBy(dx: 1, dy: 2))?.string ?? "")
                mark.covers = !left.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                if mark.covers { leftovers += 1 }
            }
        }
        defer { for list in marks.values { for case let mark as TextEditMark in list { mark.covers = true } } }

        guard let consumer = CGDataConsumer(url: output as CFURL),
              let context = CGContext(consumer: consumer, mediaBox: nil, nil) else { throw FileToolError.cantWrite(output.lastPathComponent) }
        for index in 0..<document.pageCount {
            guard let page = pages.page(at: index) else { continue }
            var box = page.bounds(for: .mediaBox)
            let pageInfo = [kCGPDFContextMediaBox: Data(bytes: &box, count: MemoryLayout<CGRect>.size)] as CFDictionary
            context.beginPDFPage(pageInfo)
            let list = marks[index] ?? []
            if let black = redactions[index] {
                // The whole page as a picture with the areas black, and its other text written again invisibly.
                let scale: CGFloat = 220 / 72
                let width = Int(box.width * scale), height = Int(box.height * scale)
                if let bitmap = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                          space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) {
                    bitmap.setFillColor(CGColor(gray: 1, alpha: 1))
                    bitmap.fill(CGRect(x: 0, y: 0, width: width, height: height))
                    bitmap.scaleBy(x: scale, y: scale)
                    bitmap.translateBy(x: -box.minX, y: -box.minY)
                    if let ref = page.pageRef { bitmap.drawPDFPage(ref) }
                    for mark in list { mark.draw(with: .mediaBox, in: bitmap) }
                    if let image = bitmap.makeImage() { context.draw(image, in: box) }
                }
                for piece in textPieces(of: page, avoiding: black + list.compactMap { ($0 as? TextEditMark)?.line }) {
                    drawInvisible(piece.text, in: piece.rect, context: context)
                }
                for case let mark as TextEditMark in list where !black.contains(where: { $0.intersects(mark.line) }) {
                    drawInvisible(mark.text, in: CGRect(x: mark.line.minX, y: mark.line.minY, width: mark.textWidth, height: mark.line.height), context: context)
                }
            } else {
                if let ref = page.pageRef { context.drawPDFPage(ref) }
                for mark in list { mark.draw(with: .mediaBox, in: context) }
            }
            context.endPDFPage()
        }
        context.closePDF()
        try rebuild(output, like: document) { index, page in
            let black = redactions[index] ?? []
            return page.annotations.filter { annotation in
                !(annotation is PageMark) && !black.contains { $0.intersects(annotation.bounds) }
            }
        }
        return leftovers
    }
}
