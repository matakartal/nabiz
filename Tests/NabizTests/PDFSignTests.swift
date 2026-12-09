// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import PDFKit
import Testing
@testable import Nabiz

/// Signing a PDF: where the signature goes on normal, turned and cropped pages, and that the signed copy has it.
@Suite struct PDFSignTests {
    let folder: URL

    init() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("nabiz-pdfsign-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    private func close(_ a: CGFloat, _ b: CGFloat) -> Bool { abs(a - b) < 0.5 }

    @Test func normalPageBottomRight() {
        let crop = CGRect(x: 0, y: 0, width: 595, height: 842)
        let spot = PDFTools.signatureSpot(crop: crop, rotation: 0, aspect: 0.4)
        let rect = spot.pageRect
        #expect(crop.contains(rect))
        #expect(close(rect.width, 170) && close(rect.height, 68))
        let margin = 595 * 0.06
        #expect(close(rect.maxX, crop.maxX - margin))
        #expect(close(rect.minY, margin))
    }

    @Test func turnedPageGoesWhereItIsSeenBottomRight() {
        // Turned right (90°): what shows at the bottom right is the page's own top right corner.
        let crop = CGRect(x: 0, y: 0, width: 595, height: 842)
        let spot = PDFTools.signatureSpot(crop: crop, rotation: 90, aspect: 0.4)
        let rect = spot.pageRect
        #expect(crop.contains(rect))
        let margin = 595 * 0.06
        #expect(close(rect.maxX, crop.maxX - margin))
        #expect(close(rect.maxY, crop.maxY - margin))
        // Lying along the page's height, so it reads upright once turned.
        #expect(close(rect.height, 170) && close(rect.width, 68))
        let right = CGPoint(x: 1, y: 0).applying(CGAffineTransform(a: spot.transform.a, b: spot.transform.b,
                                                                   c: spot.transform.c, d: spot.transform.d, tx: 0, ty: 0))
        #expect(close(right.x, 0) && close(right.y, 1))
        // Turned left (270°): the bottom left corner of the page.
        let left = PDFTools.signatureSpot(crop: crop, rotation: 270, aspect: 0.4).pageRect
        #expect(close(left.minX, margin) && close(left.minY, margin))
    }

    @Test func croppedPageUsesWhatShows() {
        let crop = CGRect(x: 100, y: 50, width: 400, height: 600)
        let rect = PDFTools.signatureSpot(crop: crop, rotation: 0, aspect: 0.4).pageRect
        #expect(crop.contains(rect))
        let margin = 400 * 0.06
        #expect(close(rect.maxX, crop.maxX - margin))
        #expect(close(rect.minY, crop.minY + margin))
        #expect(close(rect.width, 400 * 0.3))
    }

    @Test func tallSignatureStaysInAStrip() {
        let crop = CGRect(x: 0, y: 0, width: 595, height: 842)
        let rect = PDFTools.signatureSpot(crop: crop, rotation: 0, aspect: 2).pageRect
        #expect(close(rect.height, 842 * 0.12))
        #expect(close(rect.width, 842 * 0.12 / 2))
    }

    // MARK: The signed file

    /// A PDF of `count` white pages with a word on each; the last one turned by `rotation`.
    private func pdf(pages count: Int, rotation: Int = 0, name: String) throws -> URL {
        let url = folder.appendingPathComponent(name)
        var box = CGRect(x: 0, y: 0, width: 595, height: 842)
        let context = try #require(CGContext(url as CFURL, mediaBox: &box, nil))
        for index in 0..<count {
            context.beginPDFPage(nil)
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: "Page \(index + 1)",
                                                                           attributes: [.font: NSFont.systemFont(ofSize: 24)]))
            context.textPosition = CGPoint(x: 60, y: 700)
            CTLineDraw(line, context)
            context.endPDFPage()
        }
        context.closePDF()
        guard rotation != 0 else { return url }
        let document = try #require(PDFDocument(url: url))
        document.page(at: count - 1)?.rotation = rotation
        #expect(document.write(to: url))
        return url
    }

    /// A solid dark picture, wider than tall, like a signature.
    private func signature() throws -> CGImage {
        let context = try #require(CGContext(data: nil, width: 300, height: 100, bitsPerComponent: 8, bytesPerRow: 0,
                                             space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(red: 0.05, green: 0.1, blue: 0.5, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 300, height: 100))
        return try #require(context.makeImage())
    }

    /// How many pixels aren't white in a part of the page as it is seen (0…1 of its width and height, from the top left).
    private func inked(_ page: PDFPage, cropped: Bool = false, x: ClosedRange<CGFloat>, y: ClosedRange<CGFloat>) throws -> Int {
        let image = try #require(cropped ? page.thumbnail(of: page.bounds(for: .cropBox).size, for: .cropBox)
            .cgImage(forProposedRect: nil, context: nil, hints: nil) : PDFTools.render(page, scale: 1))
        let width = image.width, height = image.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let context = try #require(CGContext(data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                             space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        var count = 0
        // The bitmap's first row is the top of the page.
        for row in Int(y.lowerBound * CGFloat(height))..<Int(y.upperBound * CGFloat(height)) {
            for column in Int(x.lowerBound * CGFloat(width))..<Int(x.upperBound * CGFloat(width)) {
                let offset = (row * width + column) * 4
                if pixels[offset] < 200 || pixels[offset + 1] < 200 || pixels[offset + 2] < 200 { count += 1 }
            }
        }
        return count
    }

    @Test func signedCopyHasTheSignatureOnTheLastPage() throws {
        let input = try pdf(pages: 3, name: "contract.pdf")
        let output = folder.appendingPathComponent("contract (signed).pdf")
        try PDFTools.sign(input, signature: try signature(), to: output)
        let signed = try #require(PDFDocument(url: output))
        #expect(signed.pageCount == 3)
        #expect(signed.string?.contains("Page 2") == true)
        let last = try #require(signed.page(at: 2)), first = try #require(signed.page(at: 0))
        #expect(try inked(last, x: 0.6...0.99, y: 0.85...0.99) > 500)
        #expect(try inked(first, x: 0.6...0.99, y: 0.85...0.99) == 0)
        #expect(try inked(last, x: 0.01...0.4, y: 0.85...0.99) == 0)
    }

    @Test func turnedLastPageIsSignedWhereItIsSeen() throws {
        let input = try pdf(pages: 2, rotation: 90, name: "turned.pdf")
        let output = folder.appendingPathComponent("turned (signed).pdf")
        try PDFTools.sign(input, signature: try signature(), to: output)
        let signed = try #require(PDFDocument(url: output))
        #expect(signed.pageCount == 2)
        let last = try #require(signed.page(at: 1))
        #expect(last.rotation == 90)
        #expect(try inked(last, x: 0.6...0.99, y: 0.8...0.99) > 500)
        #expect(try inked(last, x: 0.01...0.4, y: 0.8...0.99) == 0)
    }

    @Test func croppedLastPageIsSignedInsideWhatShows() throws {
        let input = try pdf(pages: 1, name: "cropped.pdf")
        let document = try #require(PDFDocument(url: input))
        document.page(at: 0)?.setBounds(CGRect(x: 100, y: 50, width: 400, height: 600), for: .cropBox)
        #expect(document.write(to: input))
        let output = folder.appendingPathComponent("cropped (signed).pdf")
        try PDFTools.sign(input, signature: try signature(), to: output)
        let last = try #require(PDFDocument(url: output)?.page(at: 0))
        #expect(close(last.bounds(for: .cropBox).width, 400))
        #expect(try inked(last, cropped: true, x: 0.6...0.99, y: 0.85...0.99) > 300)
        #expect(try inked(last, cropped: true, x: 0.01...0.4, y: 0.85...0.99) == 0)
    }
}
