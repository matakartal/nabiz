// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import ImageIO
import PDFKit
import Testing
import UniformTypeIdentifiers
@testable import Nabiz

/// Edge cases of the PDF and picture tools, on files made here in a fresh folder.
private struct EdgeFiles {
    let folder: URL

    init() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("nabiz-fileedge-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    func out(_ name: String) -> URL { folder.appendingPathComponent(name) }
    func clean() { try? FileManager.default.removeItem(at: folder) }

    /// Pages that say "Page 1", "Page 2"…
    func pdf(_ name: String, pages: Int, box: CGRect = CGRect(x: 0, y: 0, width: 300, height: 400)) -> URL {
        let url = out(name)
        var box = box
        let context = CGContext(url as CFURL, mediaBox: &box, nil)!
        for page in 1...pages {
            context.beginPDFPage(nil)
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
            NSAttributedString(string: "Page \(page)", attributes: [.font: NSFont.systemFont(ofSize: 24)]).draw(at: CGPoint(x: box.minX + 40, y: box.minY + 300))
            NSGraphicsContext.current = nil
            context.endPDFPage()
        }
        context.closePDF()
        return url
    }

    func save(_ name: String, _ image: CGImage, type: UTType, properties: [CFString: Any] = [:]) -> URL {
        let url = out(name)
        let destination = CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
        return url
    }

    /// Left half red, right half blue (or see-through when `clearRight`).
    func halves(width: Int = 200, height: Int = 100, clearRight: Bool = false) -> CGImage {
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width / 2, height: height))
        if !clearRight {
            context.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 1, alpha: 1))
            context.fill(CGRect(x: width / 2, y: 0, width: width - width / 2, height: height))
        }
        return context.makeImage()!
    }

    /// A grey picture, with see-through parts when `alpha`.
    func gray(width: Int = 120, height: Int = 80, alpha: Bool) -> CGImage {
        // Built from bytes: a drawing context can't hold grey with transparency.
        var bytes: [UInt8] = []
        for _ in 0..<height {
            for x in 0..<width {
                bytes += x < width / 2 ? [77] : [alpha ? 0 : 255]
                if alpha { bytes += x < width / 2 ? [255] : [0] }
            }
        }
        let channels = alpha ? 2 : 1
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 8 * channels, bytesPerRow: width * channels,
                       space: CGColorSpaceCreateDeviceGray(),
                       bitmapInfo: CGBitmapInfo(rawValue: (alpha ? CGImageAlphaInfo.premultipliedLast : CGImageAlphaInfo.none).rawValue),
                       provider: CGDataProvider(data: Data(bytes) as CFData)!, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
    }
}

/// One pixel of a picture file, as 0-255 RGBA, counted from the top left.
private func pixel(_ url: URL, x: Int, y: Int) -> [Int] {
    guard let image = try? ImageTools.load(url), let data = ImageTools.rgba(image, space: CGColorSpace(name: CGColorSpace.sRGB)) else { return [] }
    let at = (y * image.width + x) * 4
    return (0..<4).map { Int(data[at + $0]) }
}

@Suite struct FileToolsEdgeTests {
    @Test func pageRangesWithSpacesAroundTheDash() {
        #expect(FileTools.pages("2 - 4", count: 10) == [1, 2, 3])
        #expect(FileTools.pages("1- 3", count: 10) == [0, 1, 2])
        #expect(FileTools.pages("2 -4, last", count: 10) == [1, 2, 3, 9])
        #expect(FileTools.pages("4-2", count: 10) == nil)
        #expect(FileTools.pages("last-2", count: 10) == nil)
        #expect(FileTools.pages("SON", count: 3) == [2])
    }

    @Test func typedSizes() {
        #expect(ImageTools.byteLimit("1,5mb") == 1_500_000)
        #expect(ImageTools.byteLimit("2 MB") == 2_000_000)
        #expect(ImageTools.byteLimit("500KB") == 500_000)
        #expect(ImageTools.byteLimit(" 800k ") == 800_000)
        #expect(ImageTools.byteLimit("0") == nil)
        #expect(ImageTools.byteLimit("0kb") == nil)
    }

    @Test func aSlashInTheNoteStaysInTheName() throws {
        let files = try EdgeFiles()
        defer { files.clean() }
        let source = files.pdf("a.pdf", pages: 1)
        let output = FileTools.output(for: source, note: "2024/12")
        #expect(output.deletingLastPathComponent().standardizedFileURL == files.folder.standardizedFileURL)
        try PDFTools.keep(source, pages: [0], to: output)
        #expect(FileManager.default.fileExists(atPath: output.path))
    }

    @Test func resizedAndTurnedPicturesGetTheRightExtension() throws {
        let files = try EdgeFiles()
        defer { files.clean() }
        let gif = files.save("anim.gif", files.halves(), type: .gif)
        let resized = try FileJobs.resize(gif, to: .percent(50))
        let rotated = try FileJobs.rotateImage(gif, by: 90)
        for url in resized.outputs + rotated.outputs {
            let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
            let written = try #require(CGImageSourceGetType(source) as String?)
            let named = try #require(UTType(filenameExtension: url.pathExtension))
            #expect(named.identifier == written, "\(url.lastPathComponent) holds \(written)")
        }
    }

    @Test func seeThroughGreyBecomesWhiteInAJPEG() throws {
        let files = try EdgeFiles()
        defer { files.clean() }
        let png = files.save("grey.png", files.gray(alpha: true), type: .png)
        #expect(ImageTools.info(png)?.hasAlpha == true)
        let turned = files.out("grey turned.png")
        try ImageTools.rotate(png, by: 90, output: turned)
        #expect(ImageTools.info(turned)?.hasAlpha == true)
        let jpeg = files.out("grey.jpg")
        try ImageTools.convert(png, to: .jpeg, output: jpeg)
        let corner = pixel(jpeg, x: 110, y: 10)
        #expect(corner.prefix(3).allSatisfy { $0 > 240 }, "\(corner)")
        let colour = files.save("clear.png", files.halves(clearRight: true), type: .png)
        let colourJPEG = files.out("clear.jpg")
        try ImageTools.convert(colour, to: .jpeg, output: colourJPEG)
        #expect(pixel(colourJPEG, x: 190, y: 50).prefix(3).allSatisfy { $0 > 240 })
    }

    @Test func greyPicturesTurn() throws {
        let files = try EdgeFiles()
        defer { files.clean() }
        let png = files.save("grey.png", files.gray(alpha: false), type: .png)
        let turned = files.out("grey turned.png")
        try ImageTools.rotate(png, by: 90, output: turned)
        #expect(ImageTools.info(turned)?.width == 80 && ImageTools.info(turned)?.height == 120)
    }

    @Test func turningRightIsClockwise() throws {
        let files = try EdgeFiles()
        defer { files.clean() }
        // Red on the left: turned right, red is on top.
        let png = files.save("halves.png", files.halves(), type: .png)
        let turned = files.out("turned.png")
        try ImageTools.rotate(png, by: 90, output: turned)
        #expect(Array(pixel(turned, x: 50, y: 10).prefix(3)) == [255, 0, 0])
        let jpeg = files.save("halves.jpg", files.halves(), type: .jpeg, properties: [kCGImageDestinationLossyCompressionQuality: 1.0])
        let turnedJPEG = files.out("turned.jpg")
        try ImageTools.rotate(jpeg, by: 90, output: turnedJPEG)
        let top = pixel(turnedJPEG, x: 50, y: 10)
        #expect(top[0] > 200 && top[2] < 60, "\(top)")
    }

    @Test func cleaningAPhotoKeepsWhichWayUp() throws {
        let files = try EdgeFiles()
        defer { files.clean() }
        let photo = files.save("photo.jpg", files.halves(), type: .jpeg, properties: [
            kCGImageDestinationLossyCompressionQuality: 0.9,
            kCGImagePropertyOrientation: 6,
            kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 41.0, kCGImagePropertyGPSLatitudeRef: "N"],
            kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFModel: "Test Camera"],
            kCGImagePropertyExifDictionary: [kCGImagePropertyExifDateTimeOriginal: "2024:01:01 10:00:00", kCGImagePropertyExifLensModel: "Lens"],
        ])
        let clean = files.out("clean.jpg")
        try ImageTools.stripMetadata(photo, output: clean)
        let info = try #require(ImageTools.info(clean))
        #expect(!info.hasLocation)
        #expect(!info.hasCameraDetails)
        #expect(info.width == 100 && info.height == 200)
        let heic = files.save("photo.heic", files.halves(), type: .heic, properties: [
            kCGImagePropertyOrientation: 6,
            kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 41.0, kCGImagePropertyGPSLatitudeRef: "N"],
        ])
        let cleanHEIC = files.out("clean.heic")
        try ImageTools.stripMetadata(heic, output: cleanHEIC)
        let heicInfo = try #require(ImageTools.info(cleanHEIC))
        #expect(!heicInfo.hasLocation)
        #expect(heicInfo.width == 100 && heicInfo.height == 200)
        #expect(pixel(cleanHEIC, x: 50, y: 10)[0] > 200)
    }

    @Test func picturesOnTheirSideBecomeUprightPages() throws {
        let files = try EdgeFiles()
        defer { files.clean() }
        let photo = files.save("side.jpg", files.halves(), type: .jpeg, properties: [kCGImagePropertyOrientation: 6])
        let merged = files.out("merged.pdf")
        try PDFTools.merge([photo, files.pdf("b.pdf", pages: 1)], to: merged)
        let page = try #require(PDFDocument(url: merged)?.page(at: 0))
        let bounds = page.bounds(for: .mediaBox)
        let turned = page.rotation % 180 != 0
        #expect((turned ? bounds.width > bounds.height : bounds.height > bounds.width), "\(bounds) \(page.rotation)")
    }

    @Test func linksToOtherPagesSurvivePicking() throws {
        let files = try EdgeFiles()
        defer { files.clean() }
        let read = try #require(PDFDocument(url: files.pdf("a.pdf", pages: 3)))
        let document = PDFDocument()
        for index in 0..<read.pageCount {
            if let page = read.page(at: index)?.copy() as? PDFPage { document.insert(page, at: document.pageCount) }
        }
        let first = try #require(document.page(at: 0)), last = try #require(document.page(at: 2))
        let link = PDFAnnotation(bounds: CGRect(x: 10, y: 10, width: 50, height: 20), forType: .link, withProperties: nil)
        link.destination = PDFDestination(page: last, at: CGPoint(x: 0, y: 400))
        first.addAnnotation(link)
        let root = PDFOutline()
        let mark = PDFOutline()
        mark.label = "End"
        mark.destination = PDFDestination(page: last, at: .zero)
        root.insertChild(mark, at: 0)
        document.outlineRoot = root
        let linked = files.out("linked.pdf")
        #expect(document.write(to: linked))

        let picked = files.out("picked.pdf")
        try PDFTools.keep(linked, pages: [0, 2], to: picked)
        let result = try #require(PDFDocument(url: picked))
        let target = result.page(at: 0)?.annotations.first { $0.type == "Link" }?.destination?.page
        #expect(target.map { result.index(for: $0) } ?? -1 == 1)
        // Its page left out: the link goes too, instead of leading nowhere.
        let without = files.out("without.pdf")
        try PDFTools.keep(linked, pages: [0, 1], to: without)
        #expect(PDFDocument(url: without)?.page(at: 0)?.annotations.contains { $0.type == "Link" } == false)
        let reversed = files.out("reversed.pdf")
        try PDFTools.reverse(linked, to: reversed)
        let backwards = try #require(PDFDocument(url: reversed))
        let backTarget = backwards.page(at: 2)?.annotations.first { $0.type == "Link" }?.destination?.page
        #expect(backTarget.map { backwards.index(for: $0) } ?? -1 == 0)

        let merged = files.out("merged.pdf")
        try PDFTools.merge([files.pdf("first.pdf", pages: 2), linked], to: merged)
        let joined = try #require(PDFDocument(url: merged))
        let mergedTarget = joined.page(at: 2)?.annotations.first { $0.type == "Link" }?.destination?.page
        #expect(mergedTarget.map { joined.index(for: $0) } ?? -1 == 4)

        let clean = files.out("clean.pdf")
        try PDFTools.stripMetadata(linked, to: clean)
        #expect(PDFDocument(url: clean)?.outlineRoot?.child(at: 0)?.label == "End")

        let unlocked = files.out("locked.pdf")
        try PDFTools.protect(linked, password: "pw", to: unlocked)
        let opened = files.out("opened.pdf")
        try PDFTools.unlock(unlocked, password: "pw", to: opened)
        let back = try #require(PDFDocument(url: opened))
        #expect(!back.isEncrypted)
        #expect(back.pageCount == 3)
        #expect(back.outlineRoot?.child(at: 0)?.label == "End")
        #expect(throws: FileToolError.wrongPassword) { try PDFTools.unlock(unlocked, password: "nope", to: files.out("x.pdf")) }
        let backLink = back.page(at: 0)?.annotations.first { $0.type == "Link" }?.destination?.page
        #expect(backLink.map { back.index(for: $0) } ?? -1 == 2)
    }

    @MainActor @Test func arrangedPagesKeepTheirLinks() throws {
        let files = try EdgeFiles()
        defer { files.clean() }
        let read = try #require(PDFDocument(url: files.pdf("a.pdf", pages: 3)))
        let document = PDFDocument()
        for index in 0..<read.pageCount {
            if let page = read.page(at: index)?.copy() as? PDFPage { document.insert(page, at: document.pageCount) }
        }
        let link = PDFAnnotation(bounds: CGRect(x: 10, y: 10, width: 50, height: 20), forType: .link, withProperties: nil)
        link.destination = PDFDestination(page: try #require(document.page(at: 2)), at: CGPoint(x: 0, y: 400))
        document.page(at: 0)?.addAnnotation(link)
        let linked = files.out("linked.pdf")
        #expect(document.write(to: linked))

        let model = OrganizerModel()
        model.add([linked])
        let plan = { (pages: [OrganizerModel.Page]) in
            pages.map { OrganizerModel.Planned(url: model.sources[$0.source].url, index: $0.index, turns: $0.turns) }
        }
        let output = files.out("arranged.pdf")
        #expect(OrganizerModel.write(plan(model.pages.reversed()), to: output))
        let result = try #require(PDFDocument(url: output))
        let target = result.page(at: 2)?.annotations.first { $0.type == "Link" }?.destination?.page
        #expect(target.map { result.index(for: $0) } ?? -1 == 0)
        // Saved twice: the window's own pages weren't changed by the first.
        let second = files.out("again.pdf")
        #expect(OrganizerModel.write(plan(model.pages), to: second))
        let again = try #require(PDFDocument(url: second))
        let first = try #require(again.page(at: 0)?.annotations.first { $0.type == "Link" }?.destination?.page)
        #expect(again.index(for: first) == 2)
    }

    @Test func turnedPagesRenderUpright() throws {
        let files = try EdgeFiles()
        defer { files.clean() }
        // A wide page with the words at the left, turned right: a tall picture with them at the top.
        let url = files.pdf("wide.pdf", pages: 1, box: CGRect(x: 50, y: 50, width: 400, height: 200))
        let document = try #require(PDFDocument(url: url))
        let page = try #require(document.page(at: 0))
        page.rotation = 90
        let image = try #require(PDFTools.render(page, scale: 1))
        #expect(image.width == 200 && image.height == 400)
    }

    @Test func emptyAndOnePagePDFs() throws {
        let files = try EdgeFiles()
        defer { files.clean() }
        let one = files.pdf("one.pdf", pages: 1)
        #expect(throws: FileToolError.noPagesLeft) { try PDFTools.remove(one, pages: [0], to: files.out("none.pdf")) }
        let parts = try PDFTools.split(one, into: files.out("parts"), base: "one", every: 5)
        #expect(parts.map(\.lastPathComponent) == ["one 1.pdf"])
        let empty = PDFDocument()
        let emptyURL = files.out("empty.pdf")
        _ = empty.write(to: emptyURL)
        if FileManager.default.fileExists(atPath: emptyURL.path) {
            #expect(throws: (any Error).self) { try PDFTools.text(emptyURL) }
            _ = try? PDFTools.split(emptyURL, into: files.out("e"), base: "e")
            _ = try? PDFTools.compress(emptyURL, to: files.out("e small.pdf"))
        }
    }

    @Test func getsUnderATypedSize() throws {
        let files = try EdgeFiles()
        defer { files.clean() }
        // Noise with see-through parts: stays a PNG, so only a smaller picture gets it under.
        let context = CGContext(data: nil, width: 900, height: 700, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        var generator = SystemRandomNumberGenerator()
        for y in stride(from: 0, to: 700, by: 2) {
            for x in stride(from: 0, to: 900, by: 2) {
                context.setFillColor(CGColor(srgbRed: .random(in: 0...1, using: &generator), green: .random(in: 0...1, using: &generator),
                                             blue: .random(in: 0...1, using: &generator), alpha: x < 100 ? 0 : 1))
                context.fill(CGRect(x: x, y: y, width: 2, height: 2))
            }
        }
        let png = files.save("noise.png", context.makeImage()!, type: .png)
        let limit = try #require(ImageTools.byteLimit("100kb"))
        let made = try ImageTools.fit(png, under: limit) { files.out("fit.\($0.fileExtension)") }
        #expect(made.after <= limit)
        #expect(FileTools.size(made.url) <= limit)
        #expect(ImageTools.info(made.url)?.hasAlpha == true)
    }
}
