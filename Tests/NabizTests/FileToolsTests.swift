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

    /// A screenshot-like picture: flat panels, a few colours and smooth text, saved as a full-colour PNG.
    func screenshot(_ name: String, width: Int = 1200, height: Int = 800) -> URL {
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(CGColor(srgbRed: 0.96, green: 0.96, blue: 0.97, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.setFillColor(CGColor(srgbRed: 0.12, green: 0.4, blue: 0.96, alpha: 1))
        context.fill(CGRect(x: 0, y: height - 60, width: width, height: 60))
        let graphics = NSGraphicsContext(cgContext: context, flipped: false)
        NSGraphicsContext.current = graphics
        for row in 0..<20 {
            NSAttributedString(string: "Line \(row) of a settings window, with words", attributes: [.font: NSFont.systemFont(ofSize: 16)])
                .draw(at: CGPoint(x: 30, y: height - 100 - row * 32))
        }
        NSGraphicsContext.current = nil
        return image(name, context.makeImage()!)
    }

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
        #expect(selection.all.map(\.lastPathComponent) == ["2.pdf", "10.pdf", "a.jpg", "notes.txt"])
        #expect(selection.pdfs.count == 2 && selection.images.count == 1 && selection.videos.isEmpty)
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

        let sizes = try ImageTools.compress(photo) { files.out("smaller.\($0.fileExtension)") }
        #expect(sizes.after < sizes.before)
        #expect(sizes.url.pathExtension == "jpg")
        #expect(ImageTools.info(sizes.url)?.hasLocation == false)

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

    @Test func screenshotsStaySharpAndSmall() throws {
        let files = try Fixtures()
        defer { files.clean() }
        let shot = files.screenshot("shot.png")
        // Few colours: a palette PNG, which looks the same, not a JPEG with smudged letters.
        let made = try ImageTools.compress(shot) { files.out("shot small.\($0.fileExtension)") }
        #expect(made.url.pathExtension == "png")
        #expect(made.after < made.before / 2)
        let before = try #require(ImageTools.rgba(try ImageTools.load(shot), space: CGColorSpace(name: CGColorSpace.sRGB)))
        let after = try #require(ImageTools.rgba(try ImageTools.load(made.url), space: CGColorSpace(name: CGColorSpace.sRGB)))
        #expect(before.count == after.count)
        let moved = zip(before, after).reduce(0) { $0 + abs(Int($1.0) - Int($1.1)) }
        #expect(Double(moved) / Double(before.count) < 1.5)
        // The main colours: the panel's grey and the bar's blue first.
        let colors = try ImageTools.mainColors(shot, count: 3)
        let rgb = colors.compactMap { hex -> [Int]? in
            guard let value = Int(hex.dropFirst(), radix: 16) else { return nil }
            return [value >> 16, value >> 8 & 0xFF, value & 0xFF]
        }
        func near(_ color: [Int], _ wanted: [Int]) -> Bool { zip(color, wanted).allSatisfy { abs($0 - $1) <= 3 } }
        #expect(rgb.first.map { near($0, [245, 245, 247]) } == true, "\(colors)")
        #expect(rgb.contains { near($0, [31, 102, 245]) }, "\(colors)")
    }

    @Test func getsUnderAFileSize() throws {
        #expect(ImageTools.byteLimit("500kb") == 500_000)
        #expect(ImageTools.byteLimit("1,5 MB") == 1_500_000)
        #expect(ImageTools.byteLimit("800k") == 800_000)
        #expect(ImageTools.byteLimit("1200") == nil)
        let files = try Fixtures()
        defer { files.clean() }
        let photo = files.photo("photo.jpg", width: 1600, height: 1200)
        let limit = FileTools.size(photo) / 4
        let made = try ImageTools.fit(photo, under: limit) { files.out("fit.\($0.fileExtension)") }
        #expect(made.after <= limit)
        #expect(FileTools.size(made.url) <= limit)
        #expect(ImageTools.info(made.url)?.hasLocation == false)
        // A screenshot only gets smaller pictures, and stays a PNG.
        let shot = files.screenshot("shot.png", width: 2400, height: 1600)
        let tight = try ImageTools.fit(shot, under: 30_000) { files.out("tight.\($0.fileExtension)") }
        #expect(tight.url.pathExtension == "png" && tight.after <= 30_000)
        #expect(throws: FileToolError.alreadyThatSmall) { try ImageTools.fit(photo, under: 400_000_000) { files.out("x.\($0.fileExtension)") } }
    }

    @Test func joinsHidesAndMarksPictures() throws {
        let files = try Fixtures()
        defer { files.clean() }
        let wide = files.screenshot("a.png", width: 1200, height: 800)
        let narrow = files.screenshot("b.png", width: 600, height: 400)
        // None is made bigger: the wide one is brought down to the narrow one's width.
        let stacked = try ImageTools.join([wide, narrow], .stacked) { files.out("stacked.\($0.fileExtension)") }
        #expect(ImageTools.info(stacked).map { ($0.width, $0.height) } ?? (0, 0) == (600, 800))
        let side = try ImageTools.join([wide, narrow], .sideBySide) { files.out("side.\($0.fileExtension)") }
        #expect(ImageTools.info(side).map { ($0.width, $0.height) } ?? (0, 0) == (1200, 400))
        // No face in a screenshot: said so, and no file left.
        let hidden = files.out("hidden.png")
        #expect(throws: FileToolError.noFaces) { try ImageTools.hideFaces(wide, output: hidden) }
        #expect(!FileManager.default.fileExists(atPath: hidden.path))
        // The watermark reaches the corners.
        let marked = files.out("marked.png")
        try ImageTools.watermark(wide, text: "DRAFT", output: marked)
        let plain = try #require(ImageTools.rgba(try ImageTools.load(wide)))
        let stamped = try #require(ImageTools.rgba(try ImageTools.load(marked)))
        let changed = stride(from: 0, to: plain.count, by: 4).filter { plain[$0] != stamped[$0] }.count
        #expect(changed > plain.count / 4 / 50)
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

    // MARK: More PDF

    /// How many dark pixels a rendered page has in the band at its bottom middle (as it is seen).
    private func darkAtBottom(_ url: URL, page: Int = 0) -> Int {
        guard let pdfPage = PDFDocument(url: url)?.page(at: page), let image = PDFTools.render(pdfPage, scale: 2),
              let data = image.dataProvider?.data as Data? else { return 0 }
        var dark = 0
        let rowBytes = image.bytesPerRow
        // CGImage rows start at the top: the bottom band is the last 8% of rows.
        for y in Int(Double(image.height) * 0.92)..<image.height {
            for x in Int(Double(image.width) * 0.35)..<Int(Double(image.width) * 0.65) where data[y * rowBytes + x * 4] < 180 { dark += 1 }
        }
        return dark
    }

    @Test func numbersPagesUprightHoweverTheyTurn() throws {
        let files = try Fixtures()
        defer { files.clean() }
        for rotation in [0, 90, 180, 270] {
            let source = files.pdf("r\(rotation).pdf", pages: 2)
            let turned = files.out("t\(rotation).pdf")
            try PDFTools.rotate(source, by: rotation, to: turned)
            #expect(darkAtBottom(turned) == 0)
            let numbered = files.out("n\(rotation).pdf")
            try PDFTools.addPageNumbers(turned, to: numbered)
            #expect(darkAtBottom(numbered) > 10, "rotation \(rotation)")
            #expect(PDFDocument(url: numbered)?.page(at: 0)?.rotation == rotation)
            // The page's own text is still text.
            #expect(try PDFTools.text(numbered, readScans: false).contains("Page 2"))
        }
    }

    @Test func stampsAWatermarkAndKeepsLinksAndBookmarks() throws {
        let files = try Fixtures()
        defer { files.clean() }
        let source = files.pdf("a.pdf", pages: 2)
        // A link and a bookmark that must survive the redraw (in a fresh document: PDFKit only saves bookmarks of those).
        let read = try #require(PDFDocument(url: source))
        let document = PDFDocument()
        for index in 0..<read.pageCount {
            if let page = read.page(at: index)?.copy() as? PDFPage { document.insert(page, at: document.pageCount) }
        }
        let page = try #require(document.page(at: 0))
        let link = PDFAnnotation(bounds: CGRect(x: 10, y: 10, width: 50, height: 20), forType: .link, withProperties: nil)
        link.url = URL(string: "https://example.com")
        page.addAnnotation(link)
        let root = PDFOutline()
        let mark = PDFOutline()
        mark.label = "Intro"
        mark.destination = PDFDestination(page: page, at: .zero)
        root.insertChild(mark, at: 0)
        document.outlineRoot = root
        // Written to a new file: writing over the one it reads from would lose what it hasn't read yet.
        let linked = files.out("linked.pdf")
        #expect(document.write(to: linked))

        // Picking pages keeps the bookmarks of the pages kept.
        let picked = files.out("picked.pdf")
        try PDFTools.keep(linked, pages: [1, 0], to: picked)
        let pickedDocument = try #require(PDFDocument(url: picked))
        let pickedMark = try #require(pickedDocument.outlineRoot?.child(at: 0)?.destination?.page)
        #expect(pickedDocument.index(for: pickedMark) == 1)
        let dropped = files.out("dropped.pdf")
        try PDFTools.keep(linked, pages: [1], to: dropped)
        #expect(PDFDocument(url: dropped)?.outlineRoot == nil)

        let marked = files.out("marked.pdf")
        try PDFTools.addWatermark(linked, text: "DRAFT", to: marked)
        let result = try #require(PDFDocument(url: marked))
        #expect(result.pageCount == 2)
        #expect(result.page(at: 0)?.annotations.contains { $0.url?.host == "example.com" } == true)
        #expect(result.outlineRoot?.child(at: 0)?.label == "Intro")
        #expect(try PDFTools.text(marked, readScans: false).contains("Page 1"))
    }

    @Test func flattensNotes() throws {
        let files = try Fixtures()
        defer { files.clean() }
        let source = files.pdf("form.pdf", pages: 1)
        let document = try #require(PDFDocument(url: source))
        let note = PDFAnnotation(bounds: CGRect(x: 20, y: 20, width: 120, height: 40), forType: .freeText, withProperties: nil)
        note.contents = "Signed"
        document.page(at: 0)?.addAnnotation(note)
        let annotated = files.out("annotated.pdf")
        #expect(document.write(to: annotated))
        #expect(PDFDocument(url: annotated)?.page(at: 0)?.annotations.isEmpty == false)
        let flat = files.out("flat.pdf")
        try PDFTools.flatten(annotated, to: flat)
        #expect(PDFDocument(url: flat)?.page(at: 0)?.annotations.isEmpty == true)
    }

    @Test func readsAndSearchesScans() throws {
        let files = try Fixtures()
        defer { files.clean() }
        // A "scan": a picture of words, with no text layer.
        let context = CGContext(data: nil, width: 1240, height: 1754, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 1240, height: 1754))
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        NSAttributedString(string: "Kira sözleşmesi 2026", attributes: [.font: NSFont.systemFont(ofSize: 60), .foregroundColor: NSColor.black])
            .draw(at: CGPoint(x: 120, y: 1500))
        NSGraphicsContext.current = nil
        let picture = files.image("scan.png", context.makeImage()!)
        let scan = files.out("scan.pdf")
        try PDFTools.merge([picture], to: scan)
        #expect(throws: FileToolError.noText) { try PDFTools.text(scan, readScans: false) }
        #expect(try PDFTools.text(scan).contains("sözleşmesi"))

        let searchable = files.out("searchable.pdf")
        #expect(try PDFTools.makeSearchable(scan, to: searchable) == 1)
        let found = try #require(PDFDocument(url: searchable)).findString("Kira", withOptions: .caseInsensitive)
        #expect(!found.isEmpty)
        // Where it was read is where it is selected: near the top of the page.
        let selection = try #require(found.first)
        let page = try #require(selection.pages.first)
        #expect(selection.bounds(for: page).minY > page.bounds(for: .mediaBox).height * 0.7)
        #expect(throws: FileToolError.alreadySearchable) { try PDFTools.makeSearchable(files.pdf("text.pdf", pages: 1), to: files.out("x.pdf")) }
    }

    @Test func splitsInPartsAndBookmarksMerges() throws {
        let files = try Fixtures()
        defer { files.clean() }
        let a = files.pdf("a.pdf", pages: 7), b = files.pdf("b.pdf", pages: 2)
        let parts = try PDFTools.split(a, into: files.out("parts"), base: "a", every: 3)
        #expect(parts.map(\.lastPathComponent) == ["a 1-3.pdf", "a 4-6.pdf", "a 7.pdf"])
        #expect(PDFTools.pageCount(parts[1]) == 3)
        let merged = files.out("merged.pdf")
        try PDFTools.merge([a, b], to: merged)
        // Kept in a variable: the outline only points weakly at the document's pages.
        let document = try #require(PDFDocument(url: merged))
        let outline = try #require(document.outlineRoot)
        #expect(outline.numberOfChildren == 2)
        #expect(outline.child(at: 1)?.label == "b")
        let target = try #require(outline.child(at: 1)?.destination?.page)
        #expect(document.index(for: target) == 7)
    }

    @Test func liftsRestrictionsWithoutAPassword() throws {
        let files = try Fixtures()
        defer { files.clean() }
        let url = files.out("restricted.pdf")
        var box = CGRect(x: 0, y: 0, width: 200, height: 200)
        let info: [CFString: Any] = [kCGPDFContextOwnerPassword: "owner", kCGPDFContextAllowsPrinting: false, kCGPDFContextAllowsCopying: false]
        let context = CGContext(url as CFURL, mediaBox: &box, info as CFDictionary)!
        context.beginPDFPage(nil)
        context.endPDFPage()
        context.closePDF()
        let document = try #require(PDFDocument(url: url))
        #expect(document.isEncrypted && !document.isLocked && !document.allowsPrinting)
        let free = files.out("free.pdf")
        try PDFTools.unlock(url, password: "", to: free)
        #expect(PDFDocument(url: free)?.allowsPrinting == true)
        #expect(PDFDocument(url: free)?.isEncrypted == false)
    }

    @Test func compressesHarderWhenAsked() throws {
        let files = try Fixtures()
        defer { files.clean() }
        let heavy = files.out("heavy.pdf")
        try PDFTools.merge([files.image("big.png", files.noise(width: 4000, height: 3000))], to: heavy)
        let normal = try PDFTools.compress(heavy, to: files.out("normal.pdf"))
        let strong = try PDFTools.compress(heavy, to: files.out("strong.pdf"), strong: true)
        #expect(strong.after < normal.after)
    }

    @Test func readsTypedWatermarksAndParts() {
        #expect(LauncherModel.watermarkText("filigran GİZLİ") == "GİZLİ")
        #expect(LauncherModel.watermarkText("watermark Draft copy") == "Draft copy")
        #expect(LauncherModel.watermarkText("filigran") == nil)
        #expect(LauncherModel.splitEvery("her 5") == 5)
        #expect(LauncherModel.splitEvery("every 10") == 10)
        #expect(LauncherModel.splitEvery("3'er") == 3)
        #expect(LauncherModel.splitEvery("2 sayfada bir") == 2)
        #expect(LauncherModel.splitEvery("1-3") == nil)
        #expect(PDFTools.pageSizeName(CGSize(width: 595, height: 842)) == "A4")
        #expect(PDFTools.pageSizeName(CGSize(width: 792, height: 612)) == "Letter landscape")
    }

    // MARK: Arranging pages

    @MainActor @Test func arrangesPages() async throws {
        let files = try Fixtures()
        defer { files.clean() }
        let model = OrganizerModel()
        #expect(model.add([files.pdf("a.pdf", pages: 3), files.pdf("b.pdf", pages: 2), files.out("missing.pdf")]) == ["missing.pdf"])
        #expect(model.pages.count == 5)
        let ids = model.pages.map(\.id)
        // Move b's first page to the front, then turn and delete.
        model.selection = []
        model.move([ids[3]], before: ids[0])
        #expect(model.pages.map(\.id) == [ids[3], ids[0], ids[1], ids[2], ids[4]])
        model.click(ids[0], modifiers: [])
        model.click(ids[2], modifiers: .shift)
        #expect(model.selection == [ids[0], ids[1], ids[2]])
        model.rotate(1)
        #expect(model.pages.filter { $0.turns == 1 }.count == 3)
        model.deleteSelected()
        #expect(model.pages.map(\.id) == [ids[3], ids[4]])
        model.undo()
        #expect(model.pages.count == 5)
        model.selection = [ids[4]]
        model.duplicateSelected()
        #expect(model.pages.count == 6)

        let saved = try #require(await model.save(selectedOnly: false))
        let document = try #require(PDFDocument(url: saved))
        #expect(document.pageCount == 6)
        #expect(document.page(at: 1)?.rotation == 90)
        #expect(document.page(at: 0)?.string?.contains("Page 1") == true)
        #expect(saved.lastPathComponent == "a (arranged).pdf")
        #expect(!model.edited)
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
