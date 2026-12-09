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

    /// A copy of its own, for saving on another thread while the page goes on showing this one.
    func detached() -> PageMark { PageMark(bounds: bounds) }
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
    /// Where the old line's first letter sat on its baseline, when the page's own instructions tell.
    let origin: CGPoint?
    /// Which way the old line ran on the page (radians; 0 is left to right): a turned page's lines run up or down
    /// it, so they read level on screen.
    let angle: CGFloat
    /// Where the mark sits when it hasn't been moved: over the old line, as long as the new words.
    private(set) var home: CGRect

    /// `sameFont`: the very font the line was set in, which needs no squeezing.
    init(line: CGRect, before: String, font: NSFont, textColor: NSColor, fill: NSColor, origin: CGPoint? = nil, sameFont: Bool = false,
         angle: CGFloat = 0) {
        self.line = line
        self.before = before
        self.origin = origin
        self.angle = angle
        self.text = before
        self.typeface = font
        self.textColor = textColor
        self.fill = fill
        self.home = line
        super.init(bounds: line)
        // A stand-in font runs wider or narrower than the old one: squeezed or spread a little so the old words
        // would fill the old line, which keeps the line about as long as it was.
        let wanted = line.applying(turn.inverted()).maxX, natural = width(of: before)
        if !sameFont, natural > 1, wanted > 1 { stretch = min(1.15, max(0.85, wanted / natural)) }
        fit()
    }

    required init?(coder: NSCoder) { nil }

    private init(copying other: TextEditMark) {
        line = other.line
        before = other.before
        origin = other.origin
        angle = other.angle
        home = other.home
        text = other.text
        typeface = other.typeface
        textColor = other.textColor
        fill = other.fill
        covers = other.covers
        super.init(bounds: other.bounds)
        stretch = other.stretch
    }

    override func detached() -> PageMark { TextEditMark(copying: self) }

    override var resizable: Bool { false }

    /// Where the letters sit: the old line's bottom is its lowest letter's tail.
    var baseline: CGFloat { origin?.y ?? line.minY - typeface.descender }
    private var start: CGFloat { origin?.x ?? line.minX }
    /// From along the line (its first letter at 0,0, running to the right) to the page.
    private var turn: CGAffineTransform { CGAffineTransform(translationX: start, y: baseline).rotated(by: angle) }
    /// How far the mark was dragged from its line: the new words are written there.
    var shift: CGVector { CGVector(dx: bounds.minX - home.minX, dy: bounds.minY - home.minY) }

    /// How much wider (above 1) or narrower the letters are drawn than the font has them.
    private(set) var stretch: CGFloat = 1

    var textWidth: CGFloat { width(of: text) * stretch }

    private func width(of words: String) -> CGFloat {
        CTLineGetTypographicBounds(PDFTools.line(words, size: typeface.pointSize, color: textColor.cgColor, font: typeface), nil, nil, nil)
    }

    /// As long as the old line or the new words, whichever is longer; worked out along the line, so a line running
    /// up a turned page grows up it. Stays where it was dragged.
    private func fit() {
        let moved = shift
        let level = line.applying(turn.inverted())
        let box = CGRect(x: level.minX - 1, y: level.minY - 1, width: max(level.width, -level.minX + textWidth) + 2, height: level.height + 2)
        home = box.applying(turn)
        bounds = home.offsetBy(dx: moved.dx, dy: moved.dy)
    }

    override func draw(with box: PDFDisplayBox, in context: CGContext) {
        context.saveGState()
        // The paper goes over the old line, even when the new words were dragged elsewhere.
        if covers {
            context.setFillColor(fill.cgColor)
            context.fill(home)
        }
        context.textMatrix = .identity
        context.translateBy(x: shift.dx, y: shift.dy)
        context.concatenate(turn)
        context.scaleBy(x: stretch, y: 1)
        context.textPosition = .zero
        CTLineDraw(PDFTools.line(text, size: typeface.pointSize, color: textColor.cgColor, font: typeface), context)
        context.restoreGState()
    }
}

/// A picture or a signature, placed on the page.
final class ImageMark: PageMark {
    let image: CGImage
    /// Quarter turns of the page it was put on (its rotation / 90): drawn turned back that much, so it stands
    /// upright on screen as it was placed.
    let turns: Int

    init(image: CGImage, bounds: CGRect, turns: Int = 0) {
        self.image = image
        self.turns = (turns % 4 + 4) % 4
        super.init(bounds: bounds)
    }

    required init?(coder: NSCoder) { nil }

    override var keepsAspect: Bool { true }

    override func detached() -> PageMark { ImageMark(image: image, bounds: bounds, turns: turns) }

    override func draw(with box: PDFDisplayBox, in context: CGContext) {
        context.saveGState()
        context.interpolationQuality = .high
        context.translateBy(x: bounds.midX, y: bounds.midY)
        context.rotate(by: CGFloat(turns) * .pi / 2)
        let size = turns % 2 == 0 ? bounds.size : CGSize(width: bounds.height, height: bounds.width)
        context.draw(image, in: CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height))
        context.restoreGState()
    }
}

/// An area blacked out for good: when saved, the page becomes a picture with the area black, so nothing under it
/// (text, pictures, drawings) can be got back; the rest of the text stays searchable.
final class RedactMark: PageMark {
    override func detached() -> PageMark { RedactMark(bounds: bounds) }

    override func draw(with box: PDFDisplayBox, in context: CGContext) {
        context.saveGState()
        context.setFillColor(CGColor(gray: 0, alpha: 1))
        context.fill(bounds)
        context.restoreGState()
    }
}

extension PDFTools {
    static func line(_ text: String, size: CGFloat, color: CGColor, font: NSFont) -> CTLine {
        let attributes: [NSAttributedString.Key: Any] = [.font: resized(font, to: size),
                                                         NSAttributedString.Key(kCTForegroundColorAttributeName as String): color]
        return CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
    }

    /// The same font at another size; also for fonts read from inside a file, which have no name to look up.
    static func resized(_ font: NSFont, to size: CGFloat) -> NSFont {
        font.pointSize == size ? font : CTFontCreateCopyWithAttributes(font as CTFont, size, nil, nil) as NSFont
    }

    /// A font's name without the made-up prefix of an embedded one ("ABCDEF+Arial-BoldMT").
    static func plainName(_ name: String) -> String {
        guard let plus = name.firstIndex(of: "+"), name.distance(from: name.startIndex, to: plus) == 6 else { return name }
        return String(name[name.index(after: plus)...])
    }

    /// The nearest font this Mac has to one a PDF names.
    static func matchingFont(_ font: NSFont?, size: CGFloat) -> NSFont {
        nearestFont(named: font?.fontName ?? "", flags: 0, weight: nil, size: size)
    }

    /// The font this Mac has that is closest to `name` ("ABCDEF+Roboto-Bold": embedded fonts carry a made-up
    /// prefix): the same one when installed, otherwise the same kind (plain, serif or typewriter) at the same
    /// weight and slant. `flags` and `weight` are the file's own description of the font.
    static func nearestFont(named name: String, flags: Int, weight: Double?, size: CGFloat) -> NSFont {
        let size = max(4, size)
        let name = plainName(name)
        if !name.isEmpty, let exact = NSFont(name: name, size: size), !exact.fontName.hasPrefix(".") { return exact }
        let lower = name.lowercased()
        let italic = lower.contains("italic") || lower.contains("oblique") || flags & 64 != 0
        let heavy: NSFont.Weight? = switch true {
        case lower.contains("extrabold") || lower.contains("ultrabold") || lower.contains("heavy"): .heavy
        case lower.contains("black"): .black
        case lower.contains("semibold") || lower.contains("demibold") || lower.contains("demi"): .semibold
        case lower.contains("bold"): .bold
        case lower.contains("medium"): .medium
        case lower.contains("light"): .light
        case lower.contains("thin") || lower.contains("hairline"): .thin
        // "MuseoSans-300": the weight as a number.
        case lower.contains("100") || lower.contains("200"): .thin
        case lower.contains("300"): .light
        case lower.contains("500"): .medium
        case lower.contains("600"): .semibold
        case lower.contains("700"): .bold
        case lower.contains("800") || lower.contains("900"): .heavy
        default: nil
        }
        let weight: NSFont.Weight = heavy ?? {
            if flags & 262_144 != 0 { return .bold }
            guard let weight else { return .regular }
            return weight >= 800 ? .heavy : weight >= 650 ? .bold : weight >= 550 ? .semibold : weight >= 450 ? .medium : weight <= 300 ? .light : .regular
        }()
        let bold = weight.rawValue >= NSFont.Weight.semibold.rawValue
        var font: NSFont
        if flags & 1 != 0 || ["courier", "mono", "consol", "menlo", "code"].contains(where: lower.contains) {
            font = NSFont(name: lower.contains("courier") ? (bold ? "Courier-Bold" : "Courier") : "Menlo", size: size)
                ?? .monospacedSystemFont(ofSize: size, weight: weight)
            if bold, !lower.contains("courier") { font = NSFontManager.shared.convert(font, toHaveTrait: .boldFontMask) }
        } else if (flags & 2 != 0 || ["times", "serif", "georgia", "garamond", "roman", "cambria", "minion", "book", "palatino", "baskerville"].contains(where: lower.contains))
                    && !lower.contains("sans") {
            font = NSFontManager.shared.font(withFamily: "Times New Roman", traits: bold ? .boldFontMask : [], weight: 5, size: size)
                ?? NSFont(name: "Times New Roman", size: size) ?? .systemFont(ofSize: size)
        } else if ["arial", "helvetica", "liberation"].contains(where: lower.contains) || lower.isEmpty {
            font = NSFontManager.shared.font(withFamily: "Helvetica", traits: bold ? .boldFontMask : [], weight: 5, size: size)
                ?? .systemFont(ofSize: size, weight: weight)
        } else {
            // Roboto, Open Sans, Inter, Calibri and the like are nearest to the Mac's own.
            font = .systemFont(ofSize: size, weight: weight)
        }
        if italic { font = NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask) }
        return font
    }

    /// The font a piece of a PDF's text is set in (`dict` is its description in the file): the very one inside the
    /// file when it has the line's letters, with the nearest Mac font standing in for letters it lacks (files
    /// usually keep only the letters they use); otherwise the nearest Mac font.
    static func pdfFont(_ dict: PDFRaw.Dict, in raw: PDFRaw, size: CGFloat, letters: String) -> NSFont {
        var name = dict["BaseFont"]?.name ?? ""
        var described = dict
        if dict["Subtype"]?.name == "Type0", let first = (try? raw.resolve(dict["DescendantFonts"]))?.array?.first,
           let child = (try? raw.resolve(first))?.dict {
            described = child
            if name.isEmpty { name = child["BaseFont"]?.name ?? "" }
        }
        let descriptor = (try? raw.resolve(described["FontDescriptor"]))?.dict
        let similar = nearestFont(named: name, flags: descriptor?["Flags"]?.int ?? 0, weight: descriptor?["FontWeight"]?.number, size: size)
        let needed = Array(letters.filter { !$0.isWhitespace }.utf16)
        guard let descriptor, !needed.isEmpty else { return similar }
        for key in ["FontFile2", "FontFile3", "FontFile"] {
            guard let stream = try? raw.resolve(descriptor[key]), let bytes = try? raw.decode(stream),
                  let provider = CGDataProvider(data: Data(bytes) as CFData), let graphics = CGFont(provider) else { continue }
            let cascade = CTFontDescriptorCreateWithAttributes([kCTFontCascadeListAttribute: [similar.fontDescriptor]] as CFDictionary)
            let embedded = CTFontCreateWithGraphicsFont(graphics, max(4, size), nil, cascade)
            var glyphs = [CGGlyph](repeating: 0, count: needed.count)
            if CTFontGetGlyphsForCharacters(embedded, needed, &glyphs, needed.count), !glyphs.contains(0) { return embedded as NSFont }
        }
        return similar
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
        // Rounded a little, so the paper's faint noise counts as one colour; the colour itself is the average of
        // the pixels counted.
        var counts: [UInt32: (count: Int, red: Int, green: Int, blue: Int)] = [:]
        func sample(_ x: Int, _ y: Int) {
            let at = (y * width + x) * 4
            let key = UInt32(data[at] & 0xF8) << 16 | UInt32(data[at + 1] & 0xF8) << 8 | UInt32(data[at + 2] & 0xF8)
            let old = counts[key] ?? (0, 0, 0, 0)
            counts[key] = (old.count + 1, old.red + Int(data[at]), old.green + Int(data[at + 1]), old.blue + Int(data[at + 2]))
        }
        for x in 0..<width { sample(x, 0); sample(x, 1); sample(x, height - 1); sample(x, height - 2) }
        for y in 0..<height { sample(0, y); sample(1, y); sample(width - 1, y); sample(width - 2, y) }
        guard let common = counts.values.max(by: { $0.count < $1.count }) else { return .white }
        let total = CGFloat(common.count) * 255
        return NSColor(srgbRed: CGFloat(common.red) / total, green: CGFloat(common.green) / total, blue: CGFloat(common.blue) / total, alpha: 1)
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

    /// What saving the editor's work needs from its document, read in a moment on the thread that owns it: the marks
    /// (copied), the notes, links and form fields to keep (copied), and the pages' turn and boxes. The slow part
    /// (taking text out, drawing the pages again, writing the file) then runs from this alone, on any thread, while
    /// the document stays on screen.
    struct EditedPDF: @unchecked Sendable {
        let original: URL
        let pageCount: Int
        let marks: [Int: [PageMark]]
        /// What the pages get back after being drawn again; nil when there are no marks.
        let layout: Layout?
        /// No marks: the document as it is, written as it is.
        let plain: Data?
        /// The original can't be read any more (moved or deleted since): the pages are drawn from this instead.
        let fallback: Data?

        init(_ document: PDFDocument, original: URL) {
            self.original = original
            pageCount = document.pageCount
            var marks: [Int: [PageMark]] = [:]
            for index in 0..<document.pageCount {
                let found = document.page(at: index)?.annotations.compactMap { $0 as? PageMark } ?? []
                if !found.isEmpty { marks[index] = found.map { $0.detached() } }
            }
            self.marks = marks
            if marks.isEmpty {
                layout = nil
                plain = document.dataRepresentation()
                fallback = nil
            } else {
                let redactions = marks.mapValues { $0.compactMap { $0 is RedactMark ? $0.bounds : nil } }
                layout = PDFTools.layout(of: document) { index, page in
                    let black = redactions[index] ?? []
                    return page.annotations.filter { annotation in
                        !(annotation is PageMark) && !black.contains { $0.intersects(annotation.bounds) }
                    }
                }
                plain = nil
                fallback = FileManager.default.isReadableFile(atPath: original.path) ? nil : document.dataRepresentation()
            }
        }
    }

    /// The most pixels a blacked-out page is drawn at on its longer side (as for reading a scan): a poster-sized page
    /// at full sharpness would need gigabytes, and a picture that can't be made would leave the page blank.
    static let blackOutMaxPixels: CGFloat = 4000

    /// Saves what was done in the editor to a new file: changed lines are taken out of the pages and written again,
    /// pictures and signatures become part of the page, blacked-out areas are gone for good, and everything else
    /// stays a normal annotation. Returns how many changed lines could only be covered, not taken out.
    @discardableResult
    static func saveEdited(_ document: PDFDocument, original: URL, to output: URL) throws -> Int {
        try saveEdited(EditedPDF(document, original: original), to: output)
    }

    /// The same from what was read beforehand, on any thread; `progress` hears of each page as it is drawn
    /// (page, pages).
    @discardableResult
    static func saveEdited(_ edit: EditedPDF, to output: URL, progress: (@Sendable (Int, Int) -> Void)? = nil) throws -> Int {
        let marks = edit.marks
        try FileManager.default.createDirectory(at: output.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard let layout = edit.layout, !marks.isEmpty else {
            guard let data = edit.plain, (try? data.write(to: output)) != nil else { throw FileToolError.cantWrite(output.lastPathComponent) }
            return 0
        }
        let lines = marks.mapValues { $0.compactMap { ($0 as? TextEditMark)?.line.insetBy(dx: 0, dy: 1) } }.filter { !$0.value.isEmpty }
        let redactions = marks.mapValues { $0.compactMap { $0 is RedactMark ? $0.bounds : nil } }.filter { !$0.value.isEmpty }

        // The pages to draw from: the original's, with the changed lines taken out where that works.
        var base: PDFDocument?
        if !lines.isEmpty || !redactions.isEmpty {
            var source = try? Data(contentsOf: edit.original)
            if let data = source, (try? PDFRaw(data)) == nil, let plain = PDFDocument(data: data), !plain.isLocked {
                // Encrypted with only limits (or damaged in a way PDFKit forgives): PDFKit's own copy, written plainly.
                source = plain.dataRepresentation()
            }
            let wanted = lines.merging(redactions) { $0 + $1 }
            if let data = source, let cleaned = try? removeText(data, lines: wanted), let drawn = PDFDocument(data: cleaned.data),
               drawn.pageCount == edit.pageCount {
                base = drawn
            }
        }
        // Otherwise the pages as they are, from the original opened again: the editor never changes what a page draws.
        guard let pages = base ?? edit.fallback.flatMap({ PDFDocument(data: $0) }) ?? PDFDocument(url: edit.original) else {
            throw FileToolError.unreadable(edit.original.lastPathComponent)
        }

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

        guard let consumer = CGDataConsumer(url: output as CFURL),
              let context = CGContext(consumer: consumer, mediaBox: nil, nil) else { throw FileToolError.cantWrite(output.lastPathComponent) }
        for index in 0..<edit.pageCount {
            progress?(index + 1, edit.pageCount)
            guard let page = pages.page(at: index) else { continue }
            var box = page.bounds(for: .mediaBox)
            let pageInfo = [kCGPDFContextMediaBox: Data(bytes: &box, count: MemoryLayout<CGRect>.size)] as CFDictionary
            context.beginPDFPage(pageInfo)
            let list = marks[index] ?? []
            if let black = redactions[index] {
                // The whole page as a picture with the areas black, and its other text written again invisibly.
                let scale = min(220 / 72, blackOutMaxPixels / max(box.width, box.height, 1))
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
                for case let mark as TextEditMark in list where !black.contains(where: { $0.intersects(mark.bounds) }) {
                    drawInvisible(mark.text, in: CGRect(x: mark.line.minX + mark.shift.dx, y: mark.line.minY + mark.shift.dy, width: mark.textWidth,
                                                        height: mark.line.height), context: context)
                }
            } else {
                if let ref = page.pageRef { context.drawPDFPage(ref) }
                for mark in list { mark.draw(with: .mediaBox, in: context) }
            }
            context.endPDFPage()
        }
        context.closePDF()
        try rebuild(output, as: layout)
        return leftovers
    }
}
