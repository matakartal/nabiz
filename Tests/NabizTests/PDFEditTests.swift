// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import PDFKit
import Testing
@testable import Nabiz

/// The PDF editor's saving: text really taken out of pages, changed lines written again, areas blacked out for good.
@Suite struct PDFEditTests {
    let folder: URL

    init() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("nabiz-pdfedit-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    /// A page with a few lines of text, written by Core Graphics (a classic cross-reference table).
    private func lines(_ texts: [String], name: String = "lines.pdf") -> URL {
        let url = folder.appendingPathComponent(name)
        var box = CGRect(x: 0, y: 0, width: 400, height: 500)
        let context = CGContext(url as CFURL, mediaBox: &box, nil)!
        context.beginPDFPage(nil)
        for (index, text) in texts.enumerated() {
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: NSFont(name: "Helvetica", size: 18)!]))
            context.textPosition = CGPoint(x: 40, y: 420 - CGFloat(index) * 40)
            CTLineDraw(line, context)
        }
        context.endPDFPage()
        context.closePDF()
        return url
    }

    private func lineRect(_ text: String, in document: PDFDocument) -> CGRect? {
        guard let page = document.page(at: 0), let found = document.findString(text, withOptions: []).first else { return nil }
        return page.selectionForLine(at: CGPoint(x: found.bounds(for: page).midX, y: found.bounds(for: page).midY))?.bounds(for: page)
    }

    @Test func takesTextOutOfAPage() throws {
        let url = lines(["Secret number 4711", "This line stays"])
        let document = try #require(PDFDocument(url: url))
        let rect = try #require(lineRect("Secret", in: document))
        let result = try PDFTools.removeText(try Data(contentsOf: url), lines: [0: [rect]])
        #expect(result.removed >= 1)
        let after = try #require(PDFDocument(data: result.data))
        let text = after.string ?? ""
        #expect(!text.contains("4711"))
        #expect(text.contains("This line stays"))
        // Written as an update at the end: the old file is still there, whole, in front.
        #expect(result.data.starts(with: try Data(contentsOf: url)))
    }

    /// A small PDF written by hand with a cross-reference stream and a compressed page, as newer PDF writers do.
    private func streamPDF() -> Data {
        var bytes = Array("%PDF-1.5\n".utf8)
        var offsets: [Int: Int] = [:]
        func add(_ number: Int, _ body: [UInt8]) {
            offsets[number] = bytes.count
            bytes += Array("\(number) 0 obj\n".utf8) + body + Array("\nendobj\n".utf8)
        }
        let content = PDFRaw.deflate(Array("BT /F1 18 Tf 1 0 0 1 40 420 Tm (Hidden words) Tj 0 -40 Td (Kept words) Tj ET".utf8))
        add(1, Array("<< /Type /Catalog /Pages 2 0 R >>".utf8))
        add(2, Array("<< /Type /Pages /Kids [3 0 R] /Count 1 >>".utf8))
        add(3, Array("<< /Type /Page /Parent 2 0 R /MediaBox [0 0 400 500] /Resources << /Font << /F1 5 0 R >> >> /Contents 4 0 R >>".utf8))
        add(4, Array("<< /Length \(content.count) /Filter /FlateDecode >>\nstream\n".utf8) + content + Array("\nendstream".utf8))
        add(5, Array("<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>".utf8))
        let xref = bytes.count
        var rows: [UInt8] = [0, 0, 0, 255]
        for number in 1...5 { rows += [1, UInt8(offsets[number]! >> 8), UInt8(offsets[number]! & 255), 0] }
        rows += [1, UInt8(xref >> 8), UInt8(xref & 255), 0]
        add(6, Array("<< /Type /XRef /Size 7 /W [1 2 1] /Root 1 0 R /Length \(rows.count) >>\nstream\n".utf8) + rows + Array("\nendstream".utf8))
        bytes += Array("startxref\n\(xref)\n%%EOF\n".utf8)
        return Data(bytes)
    }

    /// A page whose words sit in a form it draws (as Word, Chrome and many invoice makers write them), set at size 1
    /// and made big by the text matrix, on a page whose corner isn't at 0,0.
    private func formPDF() -> Data {
        var bytes = Array("%PDF-1.4\n".utf8)
        var offsets: [Int: Int] = [:]
        func add(_ number: Int, _ body: String) {
            offsets[number] = bytes.count
            bytes += Array("\(number) 0 obj\n\(body)\nendobj\n".utf8)
        }
        let form = "BT /F1 1 Tf 18 0 0 18 40 420 Tm (Total: 100 TL) Tj 0 -2 Td (Thank you) Tj ET"
        add(1, "<< /Type /Catalog /Pages 2 0 R >>")
        add(2, "<< /Type /Pages /Kids [3 0 R] /Count 1 /Resources << /XObject << /X1 6 0 R >> >> >>")
        add(3, "<< /Type /Page /Parent 2 0 R /MediaBox [0 8 400 508] /Contents 4 0 R >>")
        add(4, "<< /Length 12 >>\nstream\nq /X1 Do Q\n\nendstream")
        add(5, "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold >>")
        add(6, "<< /Type /XObject /Subtype /Form /BBox [0 0 400 508] /Matrix [1 0 0 1 0 10] /Resources << /Font << /F1 5 0 R >> >> /Length \(form.utf8.count) >>\nstream\n\(form)\nendstream")
        let xref = bytes.count
        var table = "xref\n0 7\n0000000000 65535 f \n"
        for number in 1...6 { table += String(format: "%010d 00000 n \n", offsets[number]!) }
        bytes += Array((table + "trailer\n<< /Size 7 /Root 1 0 R >>\nstartxref\n\(xref)\n%%EOF\n").utf8)
        return Data(bytes)
    }

    @Test func changesTextInsideForms() throws {
        let data = formPDF()
        let url = folder.appendingPathComponent("form.pdf")
        try data.write(to: url)
        let raw = try PDFRaw(data)
        // Where the line starts, how big it really is, and its font, as the file says (PDFKit says size 1 Helvetica).
        let total = try #require(raw.textRuns(ofPage: 0).first)
        #expect(abs(total.origin.x - 40) < 0.01 && abs(total.origin.y - 430) < 0.01)
        #expect(abs(total.size - 18) < 0.01)
        #expect(total.font?["BaseFont"]?.name == "Helvetica-Bold")
        let font = PDFTools.pdfFont(try #require(total.font), in: raw, size: total.size, letters: "Total: 100 TL")
        #expect(font.fontName == "Helvetica-Bold")

        let document = try #require(PDFDocument(url: url))
        let page = try #require(document.page(at: 0))
        let rect = try #require(lineRect("Total", in: document))
        let highlight = PDFAnnotation(bounds: try #require(lineRect("Thank", in: document)), forType: .highlight, withProperties: nil)
        page.addAnnotation(highlight)
        let mark = TextEditMark(line: rect, before: "Total: 100 TL", font: font, textColor: .black, fill: .white, origin: total.origin, sameFont: true)
        mark.text = "Total: 250 TL"
        page.addAnnotation(mark)
        let output = folder.appendingPathComponent("form-edited.pdf")
        #expect(try PDFTools.saveEdited(document, original: url, to: output) == 0)
        let saved = try #require(PDFDocument(url: output))
        let text = saved.string ?? ""
        #expect(text.contains("250") && !text.contains("100") && text.contains("Thank you"))
        // The page moved to 0,0 when drawn again: the highlight moved with it and still covers its line.
        let savedPage = try #require(saved.page(at: 0))
        let kept = try #require(savedPage.annotations.first)
        let thank = try #require(lineRect("Thank", in: saved))
        #expect(kept.bounds.intersects(thank))
        #expect(abs(kept.bounds.midY - thank.midY) < 2)
    }

    @Test func readsCrossReferenceStreams() throws {
        let data = streamPDF()
        let document = try #require(PDFDocument(data: data))
        #expect(document.string?.contains("Hidden words") == true)
        let rect = try #require(lineRect("Hidden", in: document))
        let result = try PDFTools.removeText(data, lines: [0: [rect]])
        let after = try #require(PDFDocument(data: result.data))
        #expect(after.string?.contains("Hidden") == false)
        #expect(after.string?.contains("Kept words") == true)
        // Opened again by our own reader: the update's cross-reference stream points at the new page.
        let raw = try PDFRaw(result.data)
        #expect(try raw.pages().count == 1)
    }

    @Test func rewritesALine() throws {
        let url = lines(["Total: 100 TL", "Thank you"])
        let document = try #require(PDFDocument(url: url))
        let page = try #require(document.page(at: 0))
        let rect = try #require(lineRect("Total", in: document))
        let mark = TextEditMark(line: rect, before: "Total: 100 TL", font: PDFTools.matchingFont(NSFont(name: "Helvetica", size: 18), size: 18),
                                textColor: .black, fill: PDFTools.paperColor(around: rect, on: page))
        mark.text = "Total: 250 TL"
        page.addAnnotation(mark)
        let output = folder.appendingPathComponent("edited.pdf")
        let leftovers = try PDFTools.saveEdited(document, original: url, to: output)
        #expect(leftovers == 0)
        let saved = try #require(PDFDocument(url: output))
        let text = saved.string ?? ""
        #expect(text.contains("250"))
        #expect(!text.contains("100"))
        #expect(text.contains("Thank you"))
        #expect(saved.page(at: 0)?.annotations.isEmpty == true)
        // The paper around the line was found to be white.
        let paper = try #require(mark.fill.usingColorSpace(.sRGB))
        #expect(paper.redComponent > 0.95 && paper.greenComponent > 0.95)
    }

    @Test func blacksOutForGood() throws {
        let url = lines(["Card 1234 5678", "Name Ata"])
        let document = try #require(PDFDocument(url: url))
        let page = try #require(document.page(at: 0))
        let rect = try #require(lineRect("Card", in: document))
        page.addAnnotation(RedactMark(bounds: rect.insetBy(dx: -2, dy: -2)))
        let output = folder.appendingPathComponent("redacted.pdf")
        try PDFTools.saveEdited(document, original: url, to: output)
        let saved = try #require(PDFDocument(url: output))
        let text = saved.string ?? ""
        #expect(!text.contains("1234"))
        // The rest can still be found and copied.
        #expect(text.contains("Name Ata"))
        let savedPage = try #require(saved.page(at: 0))
        let image = try #require(PDFTools.render(savedPage, scale: 1))
        #expect(PDFEditTests.gray(image, at: CGPoint(x: rect.midX, y: rect.midY)) < 30)
    }

    @Test func burnsInPicturesAndKeepsHighlights() throws {
        let url = lines(["Sign below", "Highlighted words"])
        let document = try #require(PDFDocument(url: url))
        let page = try #require(document.page(at: 0))
        // A black square picture.
        let context = CGContext(data: nil, width: 20, height: 20, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(CGColor(gray: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 20, height: 20))
        page.addAnnotation(ImageMark(image: context.makeImage()!, bounds: CGRect(x: 200, y: 100, width: 60, height: 60)))
        let rect = try #require(lineRect("Highlighted", in: document))
        let highlight = PDFAnnotation(bounds: rect, forType: .highlight, withProperties: nil)
        highlight.color = .yellow
        page.addAnnotation(highlight)
        let output = folder.appendingPathComponent("signed.pdf")
        try PDFTools.saveEdited(document, original: url, to: output)
        let saved = try #require(PDFDocument(url: output))
        let annotations = saved.page(at: 0)?.annotations ?? []
        #expect(annotations.count == 1)
        #expect(annotations.first?.type == "Highlight")
        let savedPage = try #require(saved.page(at: 0))
        let image = try #require(PDFTools.render(savedPage, scale: 1))
        #expect(PDFEditTests.gray(image, at: CGPoint(x: 230, y: 130)) < 30)
        #expect((saved.string ?? "").contains("Sign below"))
    }

    @Test func findsTheNearestFont() {
        #expect(PDFTools.matchingFont(NSFont(name: "Helvetica-Bold", size: 10), size: 12).fontName == "Helvetica-Bold")
        let serif = PDFTools.matchingFont(nil, size: 12)
        #expect(serif.pointSize == 12)
    }

    /// How dark the page is at a point (page coordinates, rendered at 1×): 0 black, 255 white.
    static func gray(_ image: CGImage, at point: CGPoint) -> Int {
        let width = image.width, height = image.height
        var pixel = [UInt8](repeating: 0, count: 4)
        let context = CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        context.draw(image, in: CGRect(x: -point.x, y: -point.y, width: CGFloat(width), height: CGFloat(height)))
        return (Int(pixel[0]) + Int(pixel[1]) + Int(pixel[2])) / 3
    }
}

/// The editor's mouse and typing, in a window off screen.
@MainActor @Suite struct PDFEditorCanvasTests {
    private func editor() throws -> (EditorModel, NSWindow, URL) {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("nabiz-editor-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("letter.pdf")
        var box = CGRect(x: 0, y: 0, width: 400, height: 500)
        let context = CGContext(url as CFURL, mediaBox: &box, nil)!
        context.beginPDFPage(nil)
        for (index, text) in ["Dear Sir", "The price is 100 TL"].enumerated() {
            context.textPosition = CGPoint(x: 40, y: 420 - CGFloat(index) * 40)
            CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: NSFont(name: "Helvetica", size: 18)!])), context)
        }
        context.endPDFPage()
        context.closePDF()
        let model = EditorModel(url: url, document: PDFDocument(url: url)!)
        let window = NSWindow(contentRect: NSRect(x: -3000, y: 0, width: 600, height: 700), styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = model.canvas
        model.canvas.frame = window.contentView!.bounds
        model.canvas.layoutSubtreeIfNeeded()
        model.canvas.layoutDocumentView()
        return (model, window, url)
    }

    private func event(_ type: NSEvent.EventType, at point: CGPoint, on page: PDFPage, in model: EditorModel, window: NSWindow) -> NSEvent {
        let inView = model.canvas.convert(point, from: page)
        let inWindow = model.canvas.convert(inView, to: nil)
        return NSEvent.mouseEvent(with: type, location: inWindow, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
                                  context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
    }

    @Test func changesALineByTyping() throws {
        let (model, window, url) = try editor()
        let page = try #require(model.document.page(at: 0))
        let word = try #require(model.document.findString("price", withOptions: []).first)
        let spot = CGPoint(x: word.bounds(for: page).midX, y: word.bounds(for: page).midY)
        model.tool = .editText
        model.canvas.mouseDown(with: event(.leftMouseDown, at: spot, on: page, in: model, window: window))
        // The typing box opens as the mouse is let go.
        #expect(model.canvas.subviews.compactMap { $0 as? NSTextField }.isEmpty)
        model.canvas.mouseUp(with: event(.leftMouseUp, at: spot, on: page, in: model, window: window))
        let field = try #require(model.canvas.subviews.compactMap { $0 as? NSTextField }.first)
        #expect(field.stringValue == "The price is 100 TL")
        field.stringValue = "The price is 250 TL"
        model.canvas.endEditing(commit: true)
        let mark = try #require(page.annotations.compactMap { $0 as? TextEditMark }.first)
        #expect(mark.text == "The price is 250 TL")
        #expect(model.edited && model.canUndo)

        let output = url.deletingLastPathComponent().appendingPathComponent("out.pdf")
        try PDFTools.saveEdited(model.document, original: url, to: output)
        let text = PDFDocument(url: output)?.string ?? ""
        #expect(text.contains("250") && !text.contains("100") && text.contains("Dear Sir"))

        // Undo takes the change away, redo brings it back.
        model.performUndo()
        #expect(page.annotations.isEmpty)
        model.performRedo()
        #expect(page.annotations.count == 1)
    }

    /// A whole click (press and release), then real keys: the typing box keeps the keys, letters don't pick tools,
    /// and backspace deletes letters, not the mark.
    @Test func keepsTypingAfterTheClick() throws {
        let (model, window, _) = try editor()
        window.makeKeyAndOrderFront(nil)
        let page = try #require(model.document.page(at: 0))
        let word = try #require(model.document.findString("price", withOptions: []).first)
        let spot = CGPoint(x: word.bounds(for: page).maxX + 30, y: word.bounds(for: page).midY)
        model.tool = .editText
        model.canvas.mouseDown(with: event(.leftMouseDown, at: spot, on: page, in: model, window: window))
        model.canvas.mouseUp(with: event(.leftMouseUp, at: spot, on: page, in: model, window: window))
        let field = try #require(model.canvas.subviews.compactMap { $0 as? NSTextField }.first)
        let editor = try #require(field.currentEditor() as? NSTextView)
        #expect(window.firstResponder === editor)
        editor.selectedRange = NSRange(location: (field.stringValue as NSString).length, length: 0)
        editor.deleteBackward(nil)
        editor.deleteBackward(nil)
        editor.insertText("EUR", replacementRange: editor.selectedRange())
        #expect(model.tool == .editText)
        #expect(field.stringValue == "The price is 100 EUR")
        model.canvas.endEditing(commit: true)
        #expect(page.annotations.compactMap { ($0 as? TextEditMark)?.text }.first == "The price is 100 EUR")
    }

    @Test func drawsShapesAndMovesThem() throws {
        let (model, window, _) = try editor()
        let page = try #require(model.document.page(at: 0))
        model.tool = .rectangle
        model.canvas.mouseDown(with: event(.leftMouseDown, at: CGPoint(x: 100, y: 100), on: page, in: model, window: window))
        model.canvas.mouseDragged(with: event(.leftMouseDragged, at: CGPoint(x: 200, y: 160), on: page, in: model, window: window))
        model.canvas.mouseUp(with: event(.leftMouseUp, at: CGPoint(x: 200, y: 160), on: page, in: model, window: window))
        let box = try #require(page.annotations.first)
        #expect(box.type == "Square")
        #expect(abs(box.bounds.width - 100) < 2 && abs(box.bounds.height - 60) < 2)

        model.tool = .draw
        model.canvas.mouseDown(with: event(.leftMouseDown, at: CGPoint(x: 250, y: 250), on: page, in: model, window: window))
        for step in 1...10 {
            model.canvas.mouseDragged(with: event(.leftMouseDragged, at: CGPoint(x: 250 + CGFloat(step) * 5, y: 250 + CGFloat(step * step)), on: page, in: model, window: window))
        }
        model.canvas.mouseUp(with: event(.leftMouseUp, at: CGPoint(x: 300, y: 350), on: page, in: model, window: window))
        let ink = try #require(page.annotations.last)
        #expect(ink.type == "Ink")
        #expect(ink.bounds.width < 80 && ink.bounds.height < 130)

        // Picked and dragged 20 points right.
        model.tool = .select
        model.canvas.mouseDown(with: event(.leftMouseDown, at: CGPoint(x: 150, y: 130), on: page, in: model, window: window))
        #expect(model.selected === box)
        model.canvas.mouseDragged(with: event(.leftMouseDragged, at: CGPoint(x: 170, y: 130), on: page, in: model, window: window))
        model.canvas.mouseUp(with: event(.leftMouseUp, at: CGPoint(x: 170, y: 130), on: page, in: model, window: window))
        #expect(abs(box.bounds.minX - 120) < 2)
        model.performUndo()
        #expect(abs(box.bounds.minX - 100) < 2)
        model.deleteSelected()
        #expect(page.annotations.count == 1)
    }
}
