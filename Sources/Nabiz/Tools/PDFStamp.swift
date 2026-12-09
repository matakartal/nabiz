// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import CoreText
import PDFKit
import Vision

/// PDF tools that draw on the pages: page numbers, a watermark, an invisible text layer for scans (so they can be
/// searched and copied), and flattening forms and notes into the page.
extension PDFTools {
    /// A line of text Vision found on a page, and where it sits on the page as it is seen (0…1, from the bottom left).
    struct Found {
        let text: String
        let rect: CGRect
    }

    /// The lines on a page that is a picture, read with Vision (Turkish and English).
    static func recognize(_ page: PDFPage) throws -> [Found] {
        let bounds = page.bounds(for: .mediaBox)
        // Read at about 300 dpi, but no bigger than Vision needs.
        let scale = min(300.0 / 72.0, 4000.0 / max(bounds.width, bounds.height, 1))
        guard let image = render(page, scale: scale) else { return [] }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.recognitionLanguages = ["tr-TR", "en-US"]
        try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
        return (request.results ?? []).compactMap { observation in
            guard let text = observation.topCandidates(1).first?.string, !text.isEmpty else { return nil }
            return Found(text: text, rect: observation.boundingBox)
        }
    }

    /// How the new pages are drawn, and what goes on top.
    private enum Draw {
        /// The page's own content; notes, links and form fields are put back afterwards.
        case content
        /// Everything as it is seen, notes and filled-in forms included.
        case flattened
    }

    /// Draws every page into a new PDF, then `overlay` on top in the page's own coordinates. Text stays text.
    private static func redraw(_ input: URL, to output: URL, draw: Draw = .content,
                               overlay: (CGContext, Int, Int, CGRect) throws -> Void) throws {
        let document = try openUnlocked(input)
        try FileManager.default.createDirectory(at: output.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard let consumer = CGDataConsumer(url: output as CFURL),
              let context = CGContext(consumer: consumer, mediaBox: nil, nil) else { throw FileToolError.cantWrite(output.lastPathComponent) }
        for index in 0..<document.pageCount {
            guard let page = document.page(at: index) else { continue }
            var box = page.bounds(for: .mediaBox)
            let pageInfo = [kCGPDFContextMediaBox: Data(bytes: &box, count: MemoryLayout<CGRect>.size)] as CFDictionary
            context.beginPDFPage(pageInfo)
            switch draw {
            case .content:
                if let ref = page.pageRef { context.drawPDFPage(ref) }
            case .flattened:
                // PDFKit draws from the box's corner and would turn the page too; the new page gets its turn back below.
                let rotation = page.rotation
                page.rotation = 0
                context.saveGState()
                context.translateBy(x: box.minX, y: box.minY)
                page.draw(with: .mediaBox, to: context)
                context.restoreGState()
                page.rotation = rotation
            }
            try overlay(context, index, document.pageCount, box)
            context.endPDFPage()
        }
        context.closePDF()
        try rebuild(output, like: document) { _, old in draw == .content ? old.annotations : [] }
    }

    /// What a page drawn again gets back from the old one: its turn, boxes and the notes, links and form fields to
    /// keep (already copied, so the old document isn't needed any more and this can travel to another thread).
    struct KeptPage {
        struct Kept {
            let copy: PDFAnnotation
            let bounds: CGRect
            let url: URL?
            /// A jump inside the PDF: the page it goes to (by number) and where on it.
            let goTo: (page: Int, point: CGPoint)?
        }

        let rotation: Int
        let mediaBox: CGRect
        let cropBox: CGRect
        let kept: [Kept]
    }

    /// A bookmark with the page it points at by number, so it can be pointed at the same page of a new document.
    struct KeptOutline {
        let label: String?
        let page: Int?
        let point: CGPoint
        let children: [KeptOutline]
    }

    /// Everything `rebuild` takes from the old document, read in one go. `pages[n]` is nil where it had no page n.
    struct Layout: @unchecked Sendable {
        let pages: [KeptPage?]
        /// Nil when it has no bookmarks.
        let outline: [KeptOutline]?
        let attributes: [AnyHashable: Any]?
    }

    /// Reads what `rebuild` needs from `document` (on the thread that owns it); `annotations` picks what each page keeps.
    static func layout(of document: PDFDocument, annotations: (Int, PDFPage) -> [PDFAnnotation]) -> Layout {
        let pages: [KeptPage?] = (0..<document.pageCount).map { index in
            guard let old = document.page(at: index) else { return nil }
            let kept: [KeptPage.Kept] = annotations(index, old).compactMap { annotation in
                guard let copy = annotation.copy() as? PDFAnnotation else { return nil }
                var goTo: (Int, CGPoint)?
                if let action = annotation.action as? PDFActionGoTo, let page = action.destination.page {
                    goTo = (document.index(for: page), action.destination.point)
                }
                return KeptPage.Kept(copy: copy, bounds: annotation.bounds, url: annotation.url ?? (annotation.action as? PDFActionURL)?.url, goTo: goTo)
            }
            return KeptPage(rotation: old.rotation, mediaBox: old.bounds(for: .mediaBox), cropBox: old.bounds(for: .cropBox), kept: kept)
        }
        func outline(_ item: PDFOutline) -> [KeptOutline] {
            (0..<item.numberOfChildren).compactMap { index in
                guard let child = item.child(at: index) else { return nil }
                let page = child.destination?.page.map { document.index(for: $0) }
                return KeptOutline(label: child.label, page: page, point: child.destination?.point ?? .zero, children: outline(child))
            }
        }
        let root = document.outlineRoot.flatMap { $0.numberOfChildren > 0 ? outline($0) : nil }
        return Layout(pages: pages, outline: root, attributes: document.documentAttributes)
    }

    /// The pages just drawn to `output` get back the old ones' turn, crop, notes, links and form fields (those
    /// `annotations` gives for each page), and the bookmarks come along. Read whole into memory (it is written over),
    /// and moved into a fresh document: PDFKit doesn't save bookmarks given to a document it read from a file.
    static func rebuild(_ output: URL, like document: PDFDocument, annotations: (Int, PDFPage) -> [PDFAnnotation]) throws {
        try rebuild(output, as: layout(of: document, annotations: annotations))
    }

    /// The same, from what was read from the old document beforehand: runs on any thread.
    static func rebuild(_ output: URL, as layout: Layout) throws {
        guard let data = try? Data(contentsOf: output), let drawn = PDFDocument(data: data) else { throw FileToolError.cantWrite(output.lastPathComponent) }
        let made = PDFDocument()
        for index in 0..<drawn.pageCount {
            if let page = drawn.page(at: index)?.copy() as? PDFPage { made.insert(page, at: made.pageCount) }
        }
        for index in 0..<min(made.pageCount, layout.pages.count) {
            guard let old = layout.pages[index], let new = made.page(at: index) else { continue }
            new.rotation = old.rotation
            // Drawing a page again puts its corner at 0,0: what was placed on the old page moves with it.
            let newBox = new.bounds(for: .mediaBox)
            let dx = newBox.minX - old.mediaBox.minX, dy = newBox.minY - old.mediaBox.minY
            new.setBounds(old.cropBox.offsetBy(dx: dx, dy: dy), for: .cropBox)
            for kept in old.kept {
                let copy = kept.copy
                copy.bounds = kept.bounds.offsetBy(dx: dx, dy: dy)
                // A copy loses where a link goes: a web address is set again, a jump inside the PDF is pointed at
                // the same page of the new one.
                if let url = kept.url { copy.url = url }
                if let goTo = kept.goTo, let target = made.page(at: goTo.page) {
                    copy.action = PDFActionGoTo(destination: PDFDestination(page: target, at: goTo.point))
                }
                new.addAnnotation(copy)
            }
        }
        if let outline = layout.outline {
            let root = PDFOutline()
            insert(outline, into: root, in: made)
            made.outlineRoot = root
        }
        if let attributes = layout.attributes { made.documentAttributes = attributes }
        guard made.write(to: output) else { throw FileToolError.cantWrite(output.lastPathComponent) }
    }

    /// `copyOutline` for bookmarks read beforehand: one whose page is gone (and has nothing under it) is left out.
    private static func insert(_ items: [KeptOutline], into parent: PDFOutline, in made: PDFDocument) {
        for item in items {
            let copy = PDFOutline()
            copy.label = item.label
            if let page = item.page, let target = made.page(at: page) {
                copy.destination = PDFDestination(page: target, at: item.point)
            }
            insert(item.children, into: copy, in: made)
            if copy.destination != nil || copy.numberOfChildren > 0 { parent.insertChild(copy, at: parent.numberOfChildren) }
        }
    }

    /// Text nobody sees, stretched over `rect` (page coordinates): it can be found, selected and copied there.
    static func drawInvisible(_ text: String, in rect: CGRect, context: CGContext) {
        guard rect.height > 1, rect.width > 1, !text.isEmpty else { return }
        let words = line(text, size: rect.height * 0.85, color: CGColor(gray: 0, alpha: 1))
        let width = max(1, CTLineGetTypographicBounds(words, nil, nil, nil))
        context.saveGState()
        context.setTextDrawingMode(.invisible)
        context.textMatrix = .identity
        context.translateBy(x: rect.minX, y: rect.minY + rect.height * 0.15)
        context.scaleBy(x: rect.width / width, y: 1)
        context.textPosition = .zero
        CTLineDraw(words, context)
        context.restoreGState()
    }

    /// The page's visible rectangle in its own coordinates, and which way is up on screen.
    private static func upright(_ context: CGContext, box: CGRect, rotation: Int) -> CGRect {
        // Turn the drawing so text reads upright however the page is turned when shown.
        let turns = ((rotation / 90) % 4 + 4) % 4
        switch turns {
        case 1:
            context.translateBy(x: box.maxX, y: box.minY)
            context.rotate(by: .pi / 2)
            return CGRect(x: 0, y: 0, width: box.height, height: box.width)
        case 2:
            context.translateBy(x: box.maxX, y: box.maxY)
            context.rotate(by: .pi)
            return CGRect(x: 0, y: 0, width: box.width, height: box.height)
        case 3:
            context.translateBy(x: box.minX, y: box.maxY)
            context.rotate(by: -.pi / 2)
            return CGRect(x: 0, y: 0, width: box.height, height: box.width)
        default:
            return box
        }
    }

    static func line(_ text: String, size: CGFloat, color: CGColor, weight: NSFont.Weight = .regular) -> CTLine {
        // CoreText's own colour key: AppKit's would be ignored when the line is drawn straight into a CGContext.
        let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: size, weight: weight),
                                                         NSAttributedString.Key(kCTForegroundColorAttributeName as String): color]
        return CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
    }

    /// "1 / 12" at the bottom middle of every page, small and grey.
    static func addPageNumbers(_ input: URL, to output: URL) throws {
        let rotations = try pageRotations(input)
        try redraw(input, to: output) { context, index, count, box in
            context.saveGState()
            let rect = upright(context, box: box, rotation: rotations[index])
            let size = max(8, min(11, rect.width / 50))
            let text = line("\(index + 1) / \(count)", size: size, color: CGColor(gray: 0.35, alpha: 1))
            let width = CTLineGetTypographicBounds(text, nil, nil, nil)
            context.textPosition = CGPoint(x: rect.midX - width / 2, y: rect.minY + max(18, rect.height * 0.03))
            CTLineDraw(text, context)
            context.restoreGState()
        }
    }

    /// Big see-through words across every page ("DRAFT", "CONFIDENTIAL"), corner to corner.
    static func addWatermark(_ input: URL, text: String, to output: URL) throws {
        let rotations = try pageRotations(input)
        try redraw(input, to: output) { context, index, _, box in
            context.saveGState()
            let rect = upright(context, box: box, rotation: rotations[index])
            let angle = atan2(rect.height, rect.width)
            let diagonal = hypot(rect.width, rect.height)
            // As big as fits along the diagonal, with a margin.
            let probe = line(text, size: 100, color: CGColor(gray: 0.5, alpha: 0.18), weight: .bold)
            let probeWidth = max(1, CTLineGetTypographicBounds(probe, nil, nil, nil))
            let size = min(160, 100 * diagonal * 0.75 / probeWidth)
            let words = line(text, size: size, color: CGColor(gray: 0.5, alpha: 0.18), weight: .bold)
            let width = CTLineGetTypographicBounds(words, nil, nil, nil)
            context.translateBy(x: rect.midX, y: rect.midY)
            context.rotate(by: angle)
            context.textPosition = CGPoint(x: -width / 2, y: -size * 0.35)
            CTLineDraw(words, context)
            context.restoreGState()
        }
    }

    /// Notes, drawings and filled-in form fields become part of the page, so they look the same everywhere and
    /// can't be changed any more.
    static func flatten(_ input: URL, to output: URL) throws {
        try redraw(input, to: output, draw: .flattened) { _, _, _, _ in }
    }

    /// Scanned pages get an invisible layer of the text read from them: the PDF can then be searched, and text
    /// selected and copied, in Preview and everywhere else. Pages that already have text stay as they are.
    @discardableResult
    static func makeSearchable(_ input: URL, to output: URL, progress: (Int, Int) -> Void = { _, _ in }) throws -> Int {
        let document = try openUnlocked(input)
        let scanned = Set(scannedPages(document))
        guard !scanned.isEmpty else { throw FileToolError.alreadySearchable }
        var found: [Int: [Found]] = [:]
        var done = 0
        for index in scanned.sorted() {
            if let page = document.page(at: index) { found[index] = (try? recognize(page)) ?? [] }
            done += 1
            progress(done, scanned.count)
        }
        guard found.values.contains(where: { !$0.isEmpty }) else { throw FileToolError.noText }
        let rotations = try pageRotations(input)
        try redraw(input, to: output) { context, index, _, box in
            guard let lines = found[index] else { return }
            context.saveGState()
            let page = upright(context, box: box, rotation: rotations[index])
            for found in lines {
                drawInvisible(found.text, in: CGRect(x: page.minX + found.rect.minX * page.width, y: page.minY + found.rect.minY * page.height,
                                                     width: found.rect.width * page.width, height: found.rect.height * page.height), context: context)
            }
            context.restoreGState()
        }
        return found.values.filter { !$0.isEmpty }.count
    }

    private static func pageRotations(_ input: URL) throws -> [Int] {
        let document = try openUnlocked(input)
        return (0..<document.pageCount).map { document.page(at: $0)?.rotation ?? 0 }
    }

    /// Facts for the preview: page size by name ("A4", "Letter"), whether it has text, a password or limits.
    static func pageSizeName(_ size: CGSize) -> String {
        let short = min(size.width, size.height), long = max(size.width, size.height)
        let named: [(String, CGFloat, CGFloat)] = [("A4", 595, 842), ("A3", 842, 1191), ("A5", 420, 595), ("Letter", 612, 792), ("Legal", 612, 1008)]
        let orientation = size.width > size.height ? L(" yatay", " landscape") : ""
        if let match = named.first(where: { abs($0.1 - short) < 4 && abs($0.2 - long) < 4 }) { return match.0 + orientation }
        let mm = { (points: CGFloat) in Int((points / 72 * 25.4).rounded()) }
        return "\(mm(size.width))×\(mm(size.height)) mm"
    }
}
