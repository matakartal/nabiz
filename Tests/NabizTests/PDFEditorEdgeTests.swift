// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import PDFKit
import Testing
@testable import Nabiz

/// The PDF editor on unusual files: pages whose corner isn't at 0,0, turned pages, fonts kept inside the file,
/// Turkish letters, and damaged files.
@Suite struct PDFEditorEdgeTests {
    let folder: URL

    init() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("nabiz-pdfedge-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    /// A one-page PDF written by hand: `page` goes into the page's dictionary, `content` is what it draws.
    private func handmade(page: String, content: String) -> Data {
        var bytes = Array("%PDF-1.4\n".utf8)
        var offsets: [Int: Int] = [:]
        func add(_ number: Int, _ body: String) {
            offsets[number] = bytes.count
            bytes += Array("\(number) 0 obj\n\(body)\nendobj\n".utf8)
        }
        add(1, "<< /Type /Catalog /Pages 2 0 R >>")
        add(2, "<< /Type /Pages /Kids [3 0 R] /Count 1 >>")
        add(3, "<< /Type /Page /Parent 2 0 R \(page) /Resources << /Font << /F1 5 0 R >> >> /Contents 4 0 R >>")
        add(4, "<< /Length \(content.utf8.count) >>\nstream\n\(content)\nendstream")
        add(5, "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>")
        let xref = bytes.count
        var table = "xref\n0 6\n0000000000 65535 f \n"
        for number in 1...5 { table += String(format: "%010d 00000 n \n", offsets[number]!) }
        bytes += Array((table + "trailer\n<< /Size 6 /Root 1 0 R >>\nstartxref\n\(xref)\n%%EOF\n").utf8)
        return Data(bytes)
    }

    private func lineRect(_ text: String, in document: PDFDocument, page index: Int = 0) -> CGRect? {
        guard let page = document.page(at: index), let found = document.findString(text, withOptions: []).first else { return nil }
        return page.selectionForLine(at: CGPoint(x: found.bounds(for: page).midX, y: found.bounds(for: page).midY))?.bounds(for: page)
    }

    /// Changes `old` to `new` as the editor does (font, size and place read from the file), saves, opens the result.
    private func retype(_ url: URL, _ old: String, to new: String) throws -> (PDFDocument, Int) {
        let document = try #require(PDFDocument(url: url))
        let page = try #require(document.page(at: 0))
        let rect = try #require(lineRect(old, in: document))
        let raw = try PDFRaw(try Data(contentsOf: url))
        let run = try #require(raw.textRuns(ofPage: 0).first { $0.origin.y >= rect.minY - 2 && $0.origin.y <= rect.maxY + 1 })
        let font = run.font.map { PDFTools.pdfFont($0, in: raw, size: run.size, letters: old) } ?? PDFTools.matchingFont(nil, size: run.size)
        let mark = TextEditMark(line: rect, before: old, font: font, textColor: .black, fill: .white, origin: run.origin, sameFont: true,
                                angle: run.angle)
        mark.text = new
        page.addAnnotation(mark)
        let output = folder.appendingPathComponent("out-\(UUID().uuidString).pdf")
        let leftovers = try PDFTools.saveEdited(document, original: url, to: output)
        return (try #require(PDFDocument(url: output)), leftovers)
    }

    @Test func changedLineStaysInPlaceOnAnOffsetPage() throws {
        let url = folder.appendingPathComponent("offset.pdf")
        try handmade(page: "/MediaBox [0 100 400 600]",
                     content: "BT /F1 18 Tf 40 520 Td (Total: 100 TL) Tj 0 -40 Td (Thank you) Tj ET").write(to: url)
        let (saved, leftovers) = try retype(url, "Total: 100 TL", to: "Total: 250 TL")
        #expect(leftovers == 0)
        let changed = try #require(lineRect("250", in: saved))
        let kept = try #require(lineRect("Thank", in: saved))
        // Still 40 points above the next line, starting where it does.
        #expect(abs(changed.minX - kept.minX) < 2)
        #expect(abs((changed.midY - kept.midY) - 40) < 3)
    }

    @Test func blacksOutTheRightPlaceOnAnOffsetPage() throws {
        let url = folder.appendingPathComponent("offset-black.pdf")
        try handmade(page: "/MediaBox [0 100 400 600]",
                     content: "BT /F1 18 Tf 40 520 Td (Card 1234 5678) Tj 0 -40 Td (Name Ata) Tj ET").write(to: url)
        let document = try #require(PDFDocument(url: url))
        let page = try #require(document.page(at: 0))
        let rect = try #require(lineRect("Card", in: document))
        page.addAnnotation(RedactMark(bounds: rect.insetBy(dx: -2, dy: -2)))
        let output = folder.appendingPathComponent("offset-black-out.pdf")
        try PDFTools.saveEdited(document, original: url, to: output)
        let saved = try #require(PDFDocument(url: output))
        #expect(!(saved.string ?? "").contains("1234"))
        #expect((saved.string ?? "").contains("Name Ata"))
        let savedPage = try #require(saved.page(at: 0))
        let box = savedPage.bounds(for: .mediaBox)
        let image = try #require(PDFTools.render(savedPage, scale: 1))
        // The searchable name sits over its picture, and the black box is one line above it, where the card was.
        let name = try #require(lineRect("Name", in: saved))
        let moved = name.offsetBy(dx: -box.minX, dy: -box.minY)
        #expect(Self.dark(image, in: moved) > 20)
        #expect(PDFEditTests.gray(image, at: CGPoint(x: moved.minX + 10, y: moved.midY + 40)) < 60)
        #expect(PDFEditTests.gray(image, at: CGPoint(x: moved.maxX + 60, y: moved.midY)) > 200)
    }

    /// How many dark pixels a picture of a page (rendered at 1×) has inside `rect`.
    static func dark(_ image: CGImage, in rect: CGRect) -> Int {
        var count = 0
        for x in stride(from: rect.minX, to: rect.maxX, by: 1) {
            for y in stride(from: rect.minY, to: rect.maxY, by: 1) where PDFEditTests.gray(image, at: CGPoint(x: x, y: y)) < 128 { count += 1 }
        }
        return count
    }

    @Test func keepsTurkishLettersWhenRetyping() throws {
        // A line set in a font kept inside the file, as almost every PDF has.
        let url = folder.appendingPathComponent("embedded.pdf")
        var box = CGRect(x: 0, y: 0, width: 400, height: 500)
        let context = try #require(CGContext(url as CFURL, mediaBox: &box, nil))
        context.beginPDFPage(nil)
        for (index, text) in ["Total: 100 TL", "Thank you"].enumerated() {
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: NSFont(name: "Helvetica", size: 18)!]))
            context.textPosition = CGPoint(x: 40, y: 420 - CGFloat(index) * 40)
            CTLineDraw(line, context)
        }
        context.endPDFPage()
        context.closePDF()
        let words = "Ödeme: ğüşıöç İŞĞÜ 250 TL"
        let (saved, _) = try retype(url, "Total: 100 TL", to: words)
        let text = saved.string ?? ""
        #expect(text.contains(words))
        #expect(text.contains("Thank you"))
    }
}

extension PDFEditorEdgeTests {
    /// A turned page (as scanners and some printers write them) whose lines read upright on screen.
    @Test func changedLineReadsUprightOnATurnedPage() throws {
        let url = folder.appendingPathComponent("turned.pdf")
        try handmade(page: "/MediaBox [0 0 400 500] /Rotate 90",
                     content: "BT /F1 18 Tf 0 1 -1 0 100 40 Tm (Total: 100 TL) Tj 0 1 -1 0 140 40 Tm (Thank you) Tj ET").write(to: url)
        let (saved, leftovers) = try retype(url, "Total: 100 TL", to: "Total: 250 TL")
        #expect(leftovers == 0)
        let text = saved.string ?? ""
        #expect(text.contains("250") && !text.contains("100") && text.contains("Thank you"))
        let page = try #require(saved.page(at: 0))
        let changed = try #require(saved.findString("Total: 250 TL", withOptions: []).first).bounds(for: page)
        let kept = try #require(saved.findString("Thank you", withOptions: []).first).bounds(for: page)
        // Runs up the page like the line next to it, starting level with it.
        #expect(changed.height > changed.width * 2)
        #expect(abs(changed.minY - kept.minY) < 3)
    }
}

extension PDFEditorEdgeTests {
    /// A changed line dragged somewhere else is saved there, and the paper is painted only where it was.
    @Test func movedLineIsSavedWhereItWasMoved() throws {
        let url = folder.appendingPathComponent("move.pdf")
        try handmade(page: "/MediaBox [0 0 400 500]",
                     content: "BT /F1 18 Tf 40 420 Td (Total: 100 TL) Tj 0 -40 Td (Thank you) Tj 0 -40 Td (Third line) Tj ET").write(to: url)
        let document = try #require(PDFDocument(url: url))
        let page = try #require(document.page(at: 0))
        let rect = try #require(lineRect("Total", in: document))
        let mark = TextEditMark(line: rect, before: "Total: 100 TL", font: PDFTools.matchingFont(nil, size: 18), textColor: .black, fill: .white,
                                origin: CGPoint(x: 40, y: 420))
        mark.text = "Total: 250 TL"
        page.addAnnotation(mark)
        // Dragged 200 points down, below the last line.
        mark.bounds = mark.bounds.offsetBy(dx: 0, dy: -200)
        let output = folder.appendingPathComponent("move-out.pdf")
        try PDFTools.saveEdited(document, original: url, to: output)
        let saved = try #require(PDFDocument(url: output))
        let changed = try #require(lineRect("250", in: saved))
        #expect(abs(changed.midY - (rect.midY - 200)) < 3)
        // Changing the words again keeps it where it was moved.
        mark.text = "Total: 300 TL"
        #expect(abs(mark.bounds.midY - (rect.midY - 200)) < 3)
    }

    @Test func damagedCountsDontCrash() throws {
        // A cross-reference stream that says it holds -3 objects, and an object stream that says it holds -2.
        var bytes = Array("%PDF-1.5\n".utf8)
        let catalog = bytes.count
        bytes += Array("1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n".utf8)
        let objects = bytes.count
        bytes += Array("2 0 obj\n<< /Type /ObjStm /N -2 /First 4 /Length 30 >>\nstream\n3 0 << /Type /Pages /Kids [] >>\nendstream\nendobj\n".utf8)
        let xref = bytes.count
        let rows: [UInt8] = [0, 0, 0, 255, 1, UInt8(catalog >> 8), UInt8(catalog & 255), 0, 1, UInt8(objects >> 8), UInt8(objects & 255), 0]
        bytes += Array("4 0 obj\n<< /Type /XRef /Size 5 /W [1 2 1] /Index [0 3 3 -3] /Root 1 0 R /Length \(rows.count) >>\nstream\n".utf8)
        bytes += rows + Array("\nendstream\nendobj\nstartxref\n\(xref)\n%%EOF\n".utf8)
        let raw = try? PDFRaw(Data(bytes))
        _ = try? raw?.object(2)
        _ = try? raw?.pages()
        _ = raw?.textRuns(ofPage: 0)
    }
}

/// The editor's own steps: every change can be undone.
@MainActor @Suite struct PDFEditorUndoTests {
    @Test func undoPutsTheLineWidthBack() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("nabiz-editor-undo-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("blank.pdf")
        var box = CGRect(x: 0, y: 0, width: 400, height: 500)
        let context = try #require(CGContext(url as CFURL, mediaBox: &box, nil))
        context.beginPDFPage(nil)
        context.endPDFPage()
        context.closePDF()
        let model = EditorModel(url: url, document: try #require(PDFDocument(url: url)))
        let page = try #require(model.document.page(at: 0))
        let square = PDFAnnotation(bounds: CGRect(x: 50, y: 50, width: 100, height: 80), forType: .square, withProperties: nil)
        let border = PDFBorder()
        border.lineWidth = 2
        square.border = border
        model.add(square, to: page)
        model.select(square)
        model.setSize(.large)
        #expect(square.border?.lineWidth == 3.5)
        model.performUndo()
        // The width goes back; the square stays.
        #expect(square.border?.lineWidth == 2)
        #expect(page.annotations.contains { $0 === square })
        model.performRedo()
        #expect(square.border?.lineWidth == 3.5)
    }
}

extension PDFEditorEdgeTests {
    /// A picture placed on a turned page stands upright on screen, and so in the saved file.
    @Test func pictureStandsUprightOnATurnedPage() throws {
        let url = folder.appendingPathComponent("turned-picture.pdf")
        try handmade(page: "/MediaBox [0 0 400 500] /Rotate 90", content: "BT /F1 18 Tf 0 1 -1 0 100 40 Tm (Sign here) Tj ET").write(to: url)
        let document = try #require(PDFDocument(url: url))
        let page = try #require(document.page(at: 0))
        // Black above, white below, as it is seen.
        let context = try #require(CGContext(data: nil, width: 40, height: 40, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 40, height: 40))
        context.setFillColor(CGColor(gray: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 20, width: 40, height: 20))
        let mark = ImageMark(image: try #require(context.makeImage()), bounds: CGRect(x: 200, y: 200, width: 80, height: 80), turns: page.rotation / 90)
        page.addAnnotation(mark)
        let output = folder.appendingPathComponent("turned-picture-out.pdf")
        try PDFTools.saveEdited(document, original: url, to: output)
        let saved = try #require(PDFDocument(url: output))
        let savedPage = try #require(saved.page(at: 0))
        #expect(savedPage.rotation == 90)
        // Drawn as it is seen: the picture's middle, a little above and a little below.
        let image = try #require(PDFTools.render(savedPage, scale: 1))
        // A page 400 wide turned 90° shows its point (x, y) at (y, 400 - x) of the picture.
        let middle = CGPoint(x: 240, y: 400 - 240)
        #expect(PDFEditTests.gray(image, at: CGPoint(x: middle.x, y: middle.y + 20)) < 60)
        #expect(PDFEditTests.gray(image, at: CGPoint(x: middle.x, y: middle.y - 20)) > 200)
    }
}

extension PDFEditorUndoTests {
    private func blank(pages: Int = 1) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("nabiz-editor-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("letter.pdf")
        var box = CGRect(x: 0, y: 0, width: 400, height: 500)
        let context = try #require(CGContext(url as CFURL, mediaBox: &box, nil))
        for _ in 0..<pages {
            context.beginPDFPage(nil)
            context.textPosition = CGPoint(x: 40, y: 420)
            CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(string: "Dear Sir", attributes: [.font: NSFont(name: "Helvetica", size: 18)!])), context)
            context.endPDFPage()
        }
        context.closePDF()
        return url
    }

    /// The same file with its name in other capitals (one file on a Mac's disk) is still the original.
    @Test func neverSavesOverTheOriginal() throws {
        let url = try blank()
        let before = try Data(contentsOf: url)
        let model = EditorModel(url: url, document: try #require(PDFDocument(url: url)))
        let page = try #require(model.document.page(at: 0))
        model.add(PDFAnnotation(bounds: CGRect(x: 40, y: 40, width: 50, height: 50), forType: .square, withProperties: nil), to: page)
        let other = url.deletingLastPathComponent().appendingPathComponent("LETTER.pdf")
        #expect(model.save(to: other) == nil)
        #expect(try Data(contentsOf: url) == before)
        #expect(model.edited)
        // Anywhere else is fine.
        #expect(model.save(to: url.deletingLastPathComponent().appendingPathComponent("copy.pdf")) != nil)
    }

    /// Arrow keys move only marks that can be moved; a highlight stays where its words are.
    @Test func arrowsLeaveHighlightsInPlace() throws {
        let url = try blank()
        let model = EditorModel(url: url, document: try #require(PDFDocument(url: url)))
        let page = try #require(model.document.page(at: 0))
        let highlight = PDFAnnotation(bounds: CGRect(x: 40, y: 415, width: 80, height: 22), forType: .highlight, withProperties: nil)
        model.add(highlight, to: page)
        model.select(highlight)
        let keys: [(UInt16, Int)] = [(123, NSLeftArrowFunctionKey), (124, NSRightArrowFunctionKey), (125, NSDownArrowFunctionKey), (126, NSUpArrowFunctionKey)]
        for (code, character) in keys {
            let typed = String(Character(try #require(UnicodeScalar(character))))
            let key = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .function, timestamp: 0, windowNumber: 0, context: nil,
                                                    characters: typed, charactersIgnoringModifiers: typed, isARepeat: false, keyCode: code))
            model.canvas.keyDown(with: key)
        }
        #expect(highlight.bounds == CGRect(x: 40, y: 415, width: 80, height: 22))
    }
}

extension PDFEditorEdgeTests {
    /// Places below zero in a damaged file (where an object or a table starts) are read as "not there".
    @Test func damagedOffsetsDontCrash() throws {
        // A table saying object 2 starts before the file does, and a second table at -40.
        var bytes = Array("%PDF-1.4\n".utf8)
        let catalog = bytes.count
        bytes += Array("1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n".utf8)
        let xref = bytes.count
        bytes += Array(String(format: "xref\n0 3\n0000000000 65535 f \n%010d 00000 n \n-000000005 00000 n \ntrailer\n<< /Size 3 /Root 1 0 R /XRefStm -40 >>\nstartxref\n%d\n%%%%EOF\n", catalog, xref).utf8)
        let raw = try PDFRaw(Data(bytes))
        #expect((try? raw.object(2)) == nil || (try? raw.object(2)) == .null)
        _ = try? raw.pages()

        // An object stream whose list says its object starts 50 bytes before its first.
        var packed = Array("%PDF-1.5\n".utf8)
        let first = packed.count
        packed += Array("1 0 obj\n<< /Type /Catalog /Pages 3 0 R >>\nendobj\n".utf8)
        let inside = "3 -50 << /Type /Pages /Kids [] /Count 0 >>"
        let objects = packed.count
        packed += Array("2 0 obj\n<< /Type /ObjStm /N 1 /First 6 /Length \(inside.utf8.count) >>\nstream\n\(inside)\nendstream\nendobj\n".utf8)
        let table = packed.count
        let rows: [UInt8] = [0, 0, 0, 255, 1, UInt8(first >> 8), UInt8(first & 255), 0, 1, UInt8(objects >> 8), UInt8(objects & 255), 0, 2, 0, 2, 0,
                             1, UInt8(table >> 8), UInt8(table & 255), 0]
        packed += Array("4 0 obj\n<< /Type /XRef /Size 5 /W [1 2 1] /Root 1 0 R /Length \(rows.count) >>\nstream\n".utf8)
        packed += rows + Array("\nendstream\nendobj\nstartxref\n\(table)\n%%EOF\n".utf8)
        let streamed = try PDFRaw(Data(packed))
        _ = try? streamed.object(3)
        _ = try? streamed.pages()
    }
}

extension PDFEditorEdgeTests {
    /// A big file that keeps its pages packed in one object stream, as most new PDFs do: finding a page's lines took
    /// seconds (the stream was unpacked again for every object); now it's quick, and only the changed page changes.
    @Test func readsBigPackedFilesQuickly() throws {
        let pageCount = 1500
        var bytes = Array("%PDF-1.5\n".utf8)
        let content = PDFRaw.deflate(Array("BT /F1 18 Tf 40 420 Td (Hello) Tj ET".utf8))
        let contentNumber = 3 + pageCount, streamNumber = contentNumber + 1, size = streamNumber + 2
        var objects = ["<< /Type /Catalog /Pages 2 0 R >>",
                       "<< /Type /Pages /Kids [\((0..<pageCount).map { "\(3 + $0) 0 R" }.joined(separator: " "))] /Count \(pageCount) >>"]
        for _ in 0..<pageCount {
            objects.append("<< /Type /Page /Parent 2 0 R /MediaBox [0 0 400 500] /Resources << /Font << /F1 << /Type /Font /Subtype /Type1 /BaseFont /Helvetica >> >> >> /Contents \(contentNumber) 0 R /Note (\(String(repeating: "x", count: 300))) >>")
        }
        var header = "", body = ""
        for (index, text) in objects.enumerated() {
            header += "\(index + 1) \(body.utf8.count) "
            body += text + "\n"
        }
        let packed = PDFRaw.deflate(Array((header + body).utf8))
        let contentAt = bytes.count
        bytes += Array("\(contentNumber) 0 obj\n<< /Length \(content.count) /Filter /FlateDecode >>\nstream\n".utf8) + content + Array("\nendstream\nendobj\n".utf8)
        let streamAt = bytes.count
        bytes += Array("\(streamNumber) 0 obj\n<< /Type /ObjStm /N \(objects.count) /First \(header.utf8.count) /Length \(packed.count) /Filter /FlateDecode >>\nstream\n".utf8)
        bytes += packed + Array("\nendstream\nendobj\n".utf8)
        let xref = bytes.count
        func direct(_ at: Int) -> [UInt8] { [1, UInt8(at >> 16 & 255), UInt8(at >> 8 & 255), UInt8(at & 255), 0, 0] }
        var rows: [UInt8] = [0, 0, 0, 0, 0, 0]
        for number in 1..<size {
            switch number {
            case contentNumber: rows += direct(contentAt)
            case streamNumber: rows += direct(streamAt)
            case size - 1: rows += direct(xref)
            default: rows += [2, 0, UInt8(streamNumber >> 8), UInt8(streamNumber & 255), UInt8((number - 1) >> 8), UInt8((number - 1) & 255)]
            }
        }
        bytes += Array("\(size - 1) 0 obj\n<< /Type /XRef /Size \(size) /W [1 3 2] /Root 1 0 R /Length \(rows.count) >>\nstream\n".utf8)
        bytes += rows + Array("\nendstream\nendobj\nstartxref\n\(xref)\n%%EOF\n".utf8)

        let started = Date()
        let raw = try PDFRaw(Data(bytes))
        #expect(try raw.pages().count == pageCount)
        #expect(raw.textRuns(ofPage: 700).count == 1)
        let result = try PDFTools.removeText(Data(bytes), lines: [700: [CGRect(x: 30, y: 410, width: 200, height: 30)]])
        #expect(Date().timeIntervalSince(started) < 3)
        #expect(result.removed == 1)
        // Every page draws the same instructions: only page 701 (index 700) loses its words.
        let after = try PDFRaw(result.data)
        #expect(after.textRuns(ofPage: 700).isEmpty && after.textRuns(ofPage: 701).count == 1)
    }
}
