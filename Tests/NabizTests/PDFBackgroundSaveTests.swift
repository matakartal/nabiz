// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import Foundation
import PDFKit
import Testing
@testable import Nabiz

/// Saving a big PDF doesn't hold up the window: what the editor and the page grid write is read in a moment, and the
/// slow part runs on another thread.
@Suite struct PDFBackgroundSaveTests {
    let folder: URL

    init() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("nabiz-bgsave-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    /// Pages of `size` with the lines given, each page the same.
    private func pdf(_ name: String, pages: Int = 1, size: CGSize = CGSize(width: 400, height: 500), fontSize: CGFloat = 18,
                     lines: [(String, CGPoint)], filled: CGRect? = nil) -> URL {
        let url = folder.appendingPathComponent(name)
        var box = CGRect(origin: .zero, size: size)
        let context = CGContext(url as CFURL, mediaBox: &box, nil)!
        for _ in 0..<pages {
            context.beginPDFPage(nil)
            if let filled {
                context.setFillColor(CGColor(gray: 0, alpha: 1))
                context.fill(filled)
            }
            for (text, at) in lines {
                context.textPosition = at
                CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: NSFont(name: "Helvetica", size: fontSize)!])), context)
            }
            context.endPDFPage()
        }
        context.closePDF()
        return url
    }

    private func lineRect(_ text: String, in document: PDFDocument, page index: Int = 0) -> CGRect? {
        guard let page = document.page(at: index),
              let found = document.findString(text, withOptions: []).first(where: { $0.pages.first === page }) else { return nil }
        let bounds = found.bounds(for: page)
        return page.selectionForLine(at: CGPoint(x: bounds.midX, y: bounds.midY))?.bounds(for: page)
    }

    /// Pages heard of, and whether each was heard on the main thread.
    private final class Heard: @unchecked Sendable {
        private let lock = NSLock()
        private var list: [(page: Int, onMain: Bool)] = []
        func add(_ page: Int) {
            let onMain = pthread_main_np() != 0
            lock.withLock { list.append((page, onMain)) }
        }
        var pages: [Int] { lock.withLock { list.map(\.page) } }
        var anyOnMain: Bool { lock.withLock { list.contains { $0.onMain } } }
    }

    @Test func savesOnAnotherThread() async throws {
        let url = pdf("pages.pdf", pages: 5, lines: [("Price 100 TL", CGPoint(x: 40, y: 420)), ("Card 1234 5678", CGPoint(x: 40, y: 380))])
        let document = try #require(PDFDocument(url: url))
        let price = try #require(lineRect("Price", in: document, page: 1))
        let mark = TextEditMark(line: price, before: "Price 100 TL", font: PDFTools.matchingFont(NSFont(name: "Helvetica", size: 18), size: 18),
                                textColor: .black, fill: .white)
        mark.text = "Price 250 TL"
        try #require(document.page(at: 1)).addAnnotation(mark)
        let card = try #require(lineRect("Card", in: document, page: 3))
        try #require(document.page(at: 3)).addAnnotation(RedactMark(bounds: card.insetBy(dx: -2, dy: -2)))
        let highlight = PDFAnnotation(bounds: card, forType: .highlight, withProperties: nil)
        try #require(document.page(at: 0)).addAnnotation(highlight)

        // Read where the document lives; the marks are copies, so the page on screen is never touched.
        let edit = PDFTools.EditedPDF(document, original: url)
        #expect(edit.marks[1]?.first !== mark)
        let output = folder.appendingPathComponent("background.pdf")
        let heard = Heard()
        let leftovers = try await Task.detached {
            #expect(pthread_main_np() == 0)
            return try PDFTools.saveEdited(edit, to: output) { page, _ in heard.add(page) }
        }.value
        #expect(leftovers == 0)
        #expect(heard.pages == [1, 2, 3, 4, 5])
        #expect(!heard.anyOnMain)
        #expect(mark.covers)

        // The same as saving the old way, in one go on this thread.
        let direct = folder.appendingPathComponent("direct.pdf")
        try PDFTools.saveEdited(document, original: url, to: direct)
        let saved = try #require(PDFDocument(url: output)), same = try #require(PDFDocument(url: direct))
        #expect(saved.pageCount == 5)
        for index in 0..<5 {
            #expect(saved.page(at: index)?.string == same.page(at: index)?.string)
            #expect(saved.page(at: index)?.annotations.map(\.type) == same.page(at: index)?.annotations.map(\.type))
        }
        #expect(saved.page(at: 1)?.string?.contains("250") == true)
        #expect(saved.page(at: 1)?.string?.contains("100") != true)
        #expect(saved.page(at: 3)?.string?.contains("1234") != true)
        #expect(saved.page(at: 0)?.annotations.first?.type == "Highlight")
    }

    @Test func savesWithoutMarksOnAnotherThread() async throws {
        let url = pdf("plain.pdf", pages: 3, lines: [("Hello there", CGPoint(x: 40, y: 420))])
        let document = try #require(PDFDocument(url: url))
        try #require(document.page(at: 2)).addAnnotation(PDFAnnotation(bounds: CGRect(x: 40, y: 410, width: 100, height: 20), forType: .highlight, withProperties: nil))
        let edit = PDFTools.EditedPDF(document, original: url)
        let output = folder.appendingPathComponent("plain-out.pdf")
        let leftovers = try await Task.detached { try PDFTools.saveEdited(edit, to: output) }.value
        #expect(leftovers == 0)
        let saved = try #require(PDFDocument(url: output))
        #expect(saved.pageCount == 3)
        #expect(saved.page(at: 2)?.annotations.first?.type == "Highlight")
    }

    /// A poster-sized page (A0) blacked out over a big area: drawn no bigger than the cap, and not blank.
    @Test func blacksOutAHugePageWithinTheCap() throws {
        let a0 = CGSize(width: 2384, height: 3370)
        let url = pdf("poster.pdf", size: a0, fontSize: 120,
                      lines: [("SECRET 4711", CGPoint(x: 300, y: 1000)), ("Kept words", CGPoint(x: 300, y: 2400))],
                      filled: CGRect(x: 200, y: 2800, width: 600, height: 300))
        let document = try #require(PDFDocument(url: url))
        let black = CGRect(x: 100, y: 800, width: 2100, height: 600)
        try #require(document.page(at: 0)).addAnnotation(RedactMark(bounds: black))
        let output = folder.appendingPathComponent("poster-out.pdf")
        try PDFTools.saveEdited(document, original: url, to: output)

        let sizes = Self.imageSizes(in: output)
        #expect(!sizes.isEmpty)
        for size in sizes { #expect(max(size.width, size.height) <= PDFTools.blackOutMaxPixels) }
        #expect(sizes.contains { max($0.width, $0.height) >= PDFTools.blackOutMaxPixels - 1 })

        let saved = try #require(PDFDocument(url: output))
        let text = saved.string ?? ""
        #expect(!text.contains("4711"))
        #expect(text.contains("Kept words"))
        let savedPage = try #require(saved.page(at: 0))
        let image = try #require(PDFTools.render(savedPage, scale: 1))
        // Black where it was blacked out, the drawing still there, and paper elsewhere.
        #expect(PDFEditTests.gray(image, at: CGPoint(x: black.midX, y: black.midY)) < 30)
        #expect(PDFEditTests.gray(image, at: CGPoint(x: 500, y: 2950)) < 30)
        #expect(PDFEditTests.gray(image, at: CGPoint(x: 2200, y: 200)) > 220)
    }

    /// The pixel sizes of the pictures on the first page, forms looked into.
    static func imageSizes(in url: URL) -> [CGSize] {
        final class Found { var sizes: [CGSize] = [] }
        let found = Found()
        func walk(_ resources: CGPDFDictionaryRef) {
            var objects: CGPDFDictionaryRef?
            guard CGPDFDictionaryGetDictionary(resources, "XObject", &objects), let objects else { return }
            CGPDFDictionaryApplyBlock(objects, { _, object, _ in
                var stream: CGPDFStreamRef?
                guard CGPDFObjectGetValue(object, .stream, &stream), let stream, let info = CGPDFStreamGetDictionary(stream) else { return true }
                var subtype: UnsafePointer<CChar>?
                guard CGPDFDictionaryGetName(info, "Subtype", &subtype), let subtype else { return true }
                switch String(cString: subtype) {
                case "Image":
                    var width: CGPDFInteger = 0, height: CGPDFInteger = 0
                    CGPDFDictionaryGetInteger(info, "Width", &width)
                    CGPDFDictionaryGetInteger(info, "Height", &height)
                    found.sizes.append(CGSize(width: width, height: height))
                case "Form":
                    var inner: CGPDFDictionaryRef?
                    if CGPDFDictionaryGetDictionary(info, "Resources", &inner), let inner { walk(inner) }
                default: break
                }
                return true
            }, nil)
        }
        guard let document = CGPDFDocument(url as CFURL), let page = document.page(at: 1), let dictionary = page.dictionary else { return [] }
        var resources: CGPDFDictionaryRef?
        if CGPDFDictionaryGetDictionary(dictionary, "Resources", &resources), let resources { walk(resources) }
        return found.sizes
    }

    @Test func arrangesPagesOnAnotherThread() async throws {
        let a = pdf("a.pdf", pages: 3, lines: [("Page of a", CGPoint(x: 40, y: 420))])
        let b = pdf("b.pdf", pages: 2, lines: [("Page of b", CGPoint(x: 40, y: 420))])
        let plan = [OrganizerModel.Planned(url: b, index: 1, turns: 1), OrganizerModel.Planned(url: a, index: 0, turns: 0),
                    OrganizerModel.Planned(url: a, index: 2, turns: 3)]
        let output = folder.appendingPathComponent("arranged.pdf")
        let written = await Task.detached {
            #expect(pthread_main_np() == 0)
            return OrganizerModel.write(plan, to: output)
        }.value
        #expect(written)
        let saved = try #require(PDFDocument(url: output))
        #expect(saved.pageCount == 3)
        #expect(saved.page(at: 0)?.string?.contains("Page of b") == true)
        #expect(saved.page(at: 0)?.rotation == 90)
        #expect(saved.page(at: 2)?.rotation == 270)
        // A file gone since: nothing half-made is reported as saved.
        let gone = [OrganizerModel.Planned(url: folder.appendingPathComponent("gone.pdf"), index: 0, turns: 0)]
        #expect(!OrganizerModel.write(gone, to: folder.appendingPathComponent("never.pdf")))
    }
}

/// The editor while it saves: a message with how far it has come, no second save, and the pages locked until done.
@MainActor @Suite struct PDFEditorSavingTests {
    @Test func savesWhileTheWindowGoesOn() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("nabiz-editor-save-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("letter.pdf")
        var box = CGRect(x: 0, y: 0, width: 400, height: 500)
        let context = CGContext(url as CFURL, mediaBox: &box, nil)!
        for _ in 0..<3 {
            context.beginPDFPage(nil)
            context.textPosition = CGPoint(x: 40, y: 420)
            CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(string: "Account 998877", attributes: [.font: NSFont(name: "Helvetica", size: 18)!])), context)
            context.endPDFPage()
        }
        context.closePDF()
        let model = EditorModel(url: url, document: try #require(PDFDocument(url: url)))
        let page = try #require(model.document.page(at: 1))
        let mark = RedactMark(bounds: CGRect(x: 30, y: 400, width: 300, height: 50))
        model.add(mark, to: page)
        model.select(mark)
        #expect(model.edited)

        let output = folder.appendingPathComponent("out.pdf")
        let task = try #require(model.save(to: output))
        #expect(model.isSaving)
        #expect(model.message == L("Kaydediliyor…", "Saving…"))
        #expect(model.save() == nil)
        // Nothing can be changed meanwhile.
        model.deleteSelected()
        #expect(page.annotations.contains { $0 === mark })

        #expect(await task.value == output)
        #expect(!model.isSaving)
        #expect(model.saveTask == nil)
        #expect(!model.edited)
        #expect(model.output == output)
        #expect(model.message == L("Kaydedildi: out.pdf", "Saved: out.pdf"))
        let saved = try #require(PDFDocument(url: output))
        #expect(saved.pageCount == 3)
        #expect(saved.page(at: 1)?.string?.contains("998877") != true)
        #expect(saved.page(at: 0)?.string?.contains("998877") == true)
    }
}

/// The launcher's PDF rows are built on every key typed: a PDF's details are read once per version of the file.
@MainActor @Suite struct PDFDetailsCacheTests {
    @Test func readsDetailsOncePerVersion() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("nabiz-details-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("report.pdf")
        func write(author: String) throws {
            var box = CGRect(x: 0, y: 0, width: 200, height: 200)
            let context = CGContext(url as CFURL, mediaBox: &box, [kCGPDFContextAuthor: author] as CFDictionary)!
            context.beginPDFPage(nil)
            context.endPDFPage()
            context.closePDF()
        }
        try write(author: "Ada Lovelace")
        // A whole second, so setting it again later gives the very same date.
        let date = Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded(.down) - 600)
        try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: url.path)
        #expect(FileFacts.metadata(url).contains("Ada Lovelace"))
        // Written again but with the same date: the kept details are used, the file isn't opened again.
        try write(author: "Grace Hopper")
        try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: url.path)
        #expect(FileFacts.metadata(url).contains("Ada Lovelace"))
        // A newer version is read again.
        try FileManager.default.setAttributes([.modificationDate: date.addingTimeInterval(60)], ofItemAtPath: url.path)
        #expect(FileFacts.metadata(url).contains("Grace Hopper"))
    }
}
