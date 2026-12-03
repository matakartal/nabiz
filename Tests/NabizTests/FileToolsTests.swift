// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import ImageIO
import PDFKit
import Testing
import UniformTypeIdentifiers
@testable import Nabiz

/// Real files in a fresh folder: PDFs with text pages, photos with a location.
private struct Fixtures {
    let folder: URL

    init() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("nabiz-filetools-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    /// A PDF whose pages say "Page 1", "Page 2"…
    func pdf(_ name: String, pages: Int, author: String? = nil) -> URL {
        let url = folder.appendingPathComponent(name)
        var box = CGRect(x: 0, y: 0, width: 300, height: 400)
        var info: [CFString: Any] = [:]
        if let author { info[kCGPDFContextAuthor] = author }
        let context = CGContext(url as CFURL, mediaBox: &box, info as CFDictionary)!
        for page in 1...pages {
            context.beginPDFPage(nil)
            let graphics = NSGraphicsContext(cgContext: context, flipped: false)
            NSGraphicsContext.current = graphics
            NSAttributedString(string: "Page \(page)", attributes: [.font: NSFont.systemFont(ofSize: 24)]).draw(at: CGPoint(x: 40, y: 300))
            NSGraphicsContext.current = nil
            context.endPDFPage()
        }
        context.closePDF()
        return url
    }

    /// Random colours: hard to compress, like a real photo's detail.
    func noise(width: Int, height: Int, alpha: Bool = false) -> CGImage {
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: (alpha ? CGImageAlphaInfo.premultipliedLast : CGImageAlphaInfo.noneSkipLast).rawValue)!
        var generator = SystemRandomNumberGenerator()
        for y in stride(from: 0, to: height, by: 4) {
            for x in stride(from: 0, to: width, by: 4) {
                context.setFillColor(CGColor(srgbRed: .random(in: 0...1, using: &generator), green: .random(in: 0...1, using: &generator),
                                             blue: .random(in: 0...1, using: &generator), alpha: alpha && x < width / 4 ? 0 : 1))
                context.fill(CGRect(x: x, y: y, width: 4, height: 4))
            }
        }
        return context.makeImage()!
    }

    /// A photo with a location and a camera, saved at top quality.
    func photo(_ name: String, width: Int = 800, height: Int = 600, type: UTType = .jpeg, orientation: Int = 1) -> URL {
        let url = folder.appendingPathComponent(name)
        let destination = CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil)!
        let properties: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: 1.0,
            kCGImagePropertyOrientation: orientation,
            kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 41.0, kCGImagePropertyGPSLatitudeRef: "N",
                                            kCGImagePropertyGPSLongitude: 29.0, kCGImagePropertyGPSLongitudeRef: "E"],
            kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFModel: "Test Camera"],
        ]
        CGImageDestinationAddImage(destination, noise(width: width, height: height), properties as CFDictionary)
        CGImageDestinationFinalize(destination)
        return url
    }

    func image(_ name: String, _ image: CGImage, type: UTType = .png) -> URL {
        let url = folder.appendingPathComponent(name)
        let destination = CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, image, nil)
        CGImageDestinationFinalize(destination)
        return url
    }

    func out(_ name: String) -> URL { folder.appendingPathComponent(name) }

    func clean() { try? FileManager.default.removeItem(at: folder) }
}

@Suite struct FileToolsTests {
    // MARK: Typed values

    @Test func readsPageNumbers() {
        #expect(FileTools.pages("1-3, 5", count: 10) == [0, 1, 2, 4])
        #expect(FileTools.pages("8-", count: 10) == [7, 8, 9])
        #expect(FileTools.pages("-2", count: 10) == [0, 1])
        #expect(FileTools.pages("son", count: 4) == [3])
        #expect(FileTools.pages("3 1 3", count: 4) == [2, 0])
        #expect(FileTools.pages("1–2", count: 4) == [0, 1])
        #expect(FileTools.pages("0", count: 4) == nil)
        #expect(FileTools.pages("2-9", count: 4) == nil)
        #expect(FileTools.pages("merge", count: 4) == nil)
        #expect(FileTools.pageLabel([0, 1, 2, 4, 6, 7]) == "1-3, 5, 7-8")
    }

    @Test func readsSizes() {
        #expect(ImageTools.Resize.parse("50%") == .percent(50))
        #expect(ImageTools.Resize.parse("%30") == .percent(30))
        #expect(ImageTools.Resize.parse("1200") == .longSide(1200))
        #expect(ImageTools.Resize.parse("1200px") == .longSide(1200))
        #expect(ImageTools.Resize.parse("800 x 600") == .box(800, 600))
        #expect(ImageTools.Resize.parse("800×600") == .box(800, 600))
        #expect(ImageTools.Resize.parse("150%") == nil)
        #expect(ImageTools.Resize.parse("3") == nil)
        #expect(ImageTools.Resize.box(400, 400).longSide(for: 800, 600) == 400)
        #expect(ImageTools.Resize.box(800, 300).longSide(for: 800, 600) == 400)
        #expect(ImageTools.Resize.percent(25).longSide(for: 800, 600) == 200)
    }

    @Test func picksFilesAndNamesOutputs() throws {
        let files = try Fixtures()
        defer { files.clean() }
        let ten = files.pdf("10.pdf", pages: 1), two = files.pdf("2.pdf", pages: 1)
        let photo = files.photo("a.jpg")
        let text = files.out("notes.txt")
        try "x".write(to: text, atomically: true, encoding: .utf8)
        let selection = FileTools.Selection([ten, photo, two, text, two, files.folder])
        #expect(selection.all.map(\.lastPathComponent) == ["2.pdf", "10.pdf", "a.jpg"])
        #expect(selection.pdfs.count == 2 && selection.images.count == 1)
        #expect(FileTools.output(for: two, note: "smaller").lastPathComponent == "2 (smaller).pdf")
        #expect(FileTools.output(for: two, note: nil).lastPathComponent == "2 2.pdf")
        #expect(FileTools.output(for: photo, note: nil, ext: "png").lastPathComponent == "a.png")
        #expect(FileTools.saving(before: 1000, after: 380).hasPrefix("−62%"))
    }

    // MARK: PDF

    @Test func mergesSplitsAndPicksPages() throws {
        let files = try Fixtures()
        defer { files.clean() }
        let a = files.pdf("a.pdf", pages: 3), b = files.pdf("b.pdf", pages: 2)
        let photo = files.photo("c.jpg", width: 200, height: 100)
        let merged = files.out("merged.pdf")
        try PDFTools.merge([a, b, photo], to: merged)
        #expect(PDFTools.pageCount(merged) == 6)

        let parts = try PDFTools.split(a, into: files.out("parts"), base: "a")
        #expect(parts.map(\.lastPathComponent) == ["a 01.pdf", "a 02.pdf", "a 03.pdf"])
        #expect(try PDFTools.text(parts[1]).contains("Page 2"))

        let picked = files.out("picked.pdf")
        try PDFTools.keep(a, pages: [2, 0], to: picked)
        #expect(try PDFTools.text(picked).hasPrefix("Page 3"))
        let removed = files.out("removed.pdf")
        try PDFTools.remove(a, pages: [1], to: removed)
        #expect(PDFTools.pageCount(removed) == 2)
        #expect(throws: FileToolError.noPagesLeft) { try PDFTools.remove(a, pages: [0, 1, 2], to: files.out("none.pdf")) }
        #expect(throws: FileToolError.pagesOutOfRange(3)) { try PDFTools.keep(a, pages: [5], to: files.out("none.pdf")) }

        let reversed = files.out("reversed.pdf")
        try PDFTools.reverse(a, to: reversed)
        #expect(try PDFTools.text(reversed).hasPrefix("Page 3"))
    }

    @Test func rotatesReadsAndRendersPDFs() throws {
        let files = try Fixtures()
        defer { files.clean() }
        let a = files.pdf("a.pdf", pages: 2)
        let rotated = files.out("rotated.pdf")
        try PDFTools.rotate(a, by: 270, to: rotated)
        #expect(PDFDocument(url: rotated)?.page(at: 0)?.rotation == 270)
        #expect(PDFDocument(url: a)?.page(at: 0)?.rotation == 0)

        let pictures = try PDFTools.images(a, into: files.out("pngs"), base: "a")
        #expect(pictures.count == 2)
        #expect(ImageTools.info(pictures[0])?.width == 750)
    }

    @Test func locksAndUnlocksPDFs() throws {
        let files = try Fixtures()
        defer { files.clean() }
        let a = files.pdf("a.pdf", pages: 1)
        let locked = files.out("locked.pdf")
        try PDFTools.protect(a, password: "s3cret", to: locked)
        #expect(PDFDocument(url: locked)?.isLocked == true)
        #expect(throws: FileToolError.locked("locked.pdf")) { try PDFTools.text(locked) }
        #expect(throws: FileToolError.wrongPassword) { try PDFTools.unlock(locked, password: "nope", to: files.out("x.pdf")) }
        let open = files.out("open.pdf")
        try PDFTools.unlock(locked, password: "s3cret", to: open)
        #expect(PDFDocument(url: open)?.isEncrypted == false)
        #expect(try PDFTools.text(open).contains("Page 1"))
        #expect(throws: FileToolError.notLocked("a.pdf")) { try PDFTools.unlock(a, password: "x", to: files.out("y.pdf")) }
    }

    @Test func removesPDFDetails() throws {
        let files = try Fixtures()
        defer { files.clean() }
        let a = files.pdf("a.pdf", pages: 1, author: "Ada Lovelace")
        #expect(PDFTools.metadata(a).contains("Ada Lovelace"))
        let clean = files.out("clean.pdf")
        try PDFTools.stripMetadata(a, to: clean)
        #expect(!PDFTools.metadata(clean).contains("Ada Lovelace"))
        #expect(try PDFTools.text(clean).contains("Page 1"))
    }

    @Test func compressesOnlyWhenItHelps() throws {
        let files = try Fixtures()
        defer { files.clean() }
        // A page that is one big sharp photo shrinks.
        let photo = files.image("big.png", files.noise(width: 4000, height: 3000))
        let heavy = files.out("heavy.pdf")
        try PDFTools.merge([photo], to: heavy)
        let smaller = files.out("smaller.pdf")
        let sizes = try PDFTools.compress(heavy, to: smaller)
        #expect(sizes.after < sizes.before)
        // Text next to a photo stays text.
        let mixed = files.out("mixed.pdf")
        try PDFTools.merge([files.pdf("words.pdf", pages: 1), photo], to: mixed)
        let mixedSmaller = files.out("mixed smaller.pdf")
        try PDFTools.compress(mixed, to: mixedSmaller)
        #expect(try PDFTools.text(mixedSmaller).contains("Page 1"))
        #expect(PDFTools.pageCount(mixedSmaller) == 2)
        // Text only: nothing to gain, and no second file is left behind.
        let text = files.pdf("text.pdf", pages: 1)
        let attempt = files.out("attempt.pdf")
        #expect(throws: FileToolError.notSmaller) { try PDFTools.compress(text, to: attempt) }
        #expect(!FileManager.default.fileExists(atPath: attempt.path))
    }

    // MARK: Pictures

    @Test func readsAndRemovesPhotoDetails() throws {
        let files = try Fixtures()
        defer { files.clean() }
        let photo = files.photo("photo.jpg", orientation: 6)
        let info = try #require(ImageTools.info(photo))
        #expect(info.hasLocation && info.hasCameraDetails)
        #expect(info.width == 600 && info.height == 800)
        let clean = files.out("clean.jpg")
        try ImageTools.stripMetadata(photo, output: clean)
        let after = try #require(ImageTools.info(clean))
        #expect(!after.hasLocation && !after.hasCameraDetails)
        // Still the right way up, and not saved again (same pixels, about the same size).
        #expect(after.width == 600 && after.height == 800)
        #expect(abs(FileTools.size(clean) - FileTools.size(photo)) < FileTools.size(photo) / 10)
    }

    @Test func convertsCompressesAndResizes() throws {
        let files = try Fixtures()
        defer { files.clean() }
        let photo = files.photo("photo.jpg", width: 1600, height: 1200)
        let png = files.out("photo.png")
        try ImageTools.convert(photo, to: .png, output: png)
        #expect(ImageTools.Format.of(png) == .png)
        #expect(ImageTools.info(png)?.width == 1600)

        let smaller = files.out("smaller.jpg")
        let sizes = try ImageTools.compress(photo, output: smaller)
        #expect(sizes.after < sizes.before)
        #expect(ImageTools.info(smaller)?.hasLocation == false)

        let half = files.out("half.jpg")
        try ImageTools.resize(photo, to: .percent(50), output: half)
        #expect(ImageTools.info(half).map { ($0.width, $0.height) } ?? (0, 0) == (800, 600))
        let boxed = files.out("boxed.jpg")
        try ImageTools.resize(photo, to: .box(400, 400), output: boxed)
        #expect(ImageTools.info(boxed).map { ($0.width, $0.height) } ?? (0, 0) == (400, 300))
        #expect(throws: FileToolError.alreadyThatSmall) { try ImageTools.resize(photo, to: .longSide(4000), output: files.out("big.jpg")) }

        // A see-through PNG stays a PNG when made smaller; an opaque one becomes a JPEG.
        let clear = files.image("clear.png", files.noise(width: 400, height: 300, alpha: true))
        #expect(ImageTools.compressedFormat(for: clear) == .png)
        let opaque = files.image("opaque.png", files.noise(width: 400, height: 300))
        #expect(ImageTools.compressedFormat(for: opaque) == .jpeg)
        // JPEG has no transparency: the see-through part comes out white, not black.
        let flat = files.out("flat.jpg")
        try ImageTools.convert(clear, to: .jpeg, output: flat)
        let pixel = try ImageTools.load(flat).dataProvider.flatMap { $0.data as Data? }
        #expect((pixel?.first ?? 0) > 200)
    }

    @Test func rotatesPictures() throws {
        let files = try Fixtures()
        defer { files.clean() }
        let photo = files.photo("photo.jpg")
        let turned = files.out("turned.jpg")
        try ImageTools.rotate(photo, by: 90, output: turned)
        #expect(ImageTools.info(turned).map { ($0.width, $0.height) } ?? (0, 0) == (600, 800))
        // Only the mark changed: same file size, give or take.
        #expect(abs(FileTools.size(turned) - FileTools.size(photo)) < FileTools.size(photo) / 10)
        let png = files.image("p.png", files.noise(width: 300, height: 100))
        let pngTurned = files.out("p turned.png")
        try ImageTools.rotate(png, by: 270, output: pngTurned)
        #expect(ImageTools.info(pngTurned).map { ($0.width, $0.height) } ?? (0, 0) == (100, 300))
    }

    @Test func makesAppIcons() throws {
        let files = try Fixtures()
        defer { files.clean() }
        let source = files.image("logo.png", files.noise(width: 1200, height: 1024))
        let made = try ImageTools.appIcon(source, into: files.out("icon"))
        let names = Set(made.map(\.lastPathComponent))
        #expect(names.isSuperset(of: ["AppIcon.icns", "favicon.ico", "icon-1024.png", "apple-touch-icon.png"]))
        let icns = try #require(CGImageSourceCreateWithURL(files.out("icon/AppIcon.icns") as CFURL, nil))
        #expect(CGImageSourceGetCount(icns) >= 5)
        #expect(ImageTools.info(files.out("icon/icon-1024.png"))?.width == 1024)
        let tiny = files.image("tiny.png", files.noise(width: 300, height: 300))
        #expect(throws: FileToolError.tooSmall(512)) { try ImageTools.appIcon(tiny, into: files.out("tiny icon")) }
    }

    @Test func namesWhatTheJobsMake() throws {
        let files = try Fixtures()
        defer { files.clean() }
        let photo = files.photo("trip.jpg", width: 1600, height: 1200)
        let smaller = try FileJobs.compressImage(photo)
        #expect(smaller.outputs.map(\.lastPathComponent) == ["trip (smaller).jpg"])
        #expect(smaller.note?.hasPrefix("−") == true)
        #expect(try FileJobs.resize(photo, to: .longSide(800)).note?.hasPrefix("800×600") == true)
        #expect(try FileJobs.convert(photo, to: .heic).outputs.map(\.lastPathComponent) == ["trip.heic"])
        let pdf = files.pdf("deck.pdf", pages: 4)
        #expect(try FileJobs.keepPages(pdf, [0, 1]).outputs.map(\.lastPathComponent) == ["deck (p. 1-2).pdf"])
        let split = try FileJobs.split(pdf)
        #expect(split.outputs.map(\.lastPathComponent) == ["deck pages"])
        #expect(try FileManager.default.contentsOfDirectory(atPath: split.outputs[0].path).count == 4)
    }

    @Test func readsTextInPictures() throws {
        let files = try Fixtures()
        defer { files.clean() }
        let context = CGContext(data: nil, width: 900, height: 200, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 900, height: 200))
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        NSAttributedString(string: "Merhaba Nabız 2026", attributes: [.font: NSFont.systemFont(ofSize: 64), .foregroundColor: NSColor.black])
            .draw(at: CGPoint(x: 30, y: 60))
        NSGraphicsContext.current = nil
        let url = files.image("text.png", context.makeImage()!)
        #expect(try ImageTools.recognizeText(url).contains("Merhaba"))
    }
}
