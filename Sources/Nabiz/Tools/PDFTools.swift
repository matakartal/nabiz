// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import PDFKit
import Quartz

/// What went wrong with a file tool, in words for the user.
enum FileToolError: LocalizedError, Equatable {
    case unreadable(String)
    case locked(String)
    case wrongPassword
    case notLocked(String)
    case pagesOutOfRange(Int)
    case noPagesLeft
    case notSmaller
    case noText
    case noSubject
    case tooSmall(Int)
    case alreadyThatSmall
    case cantWrite(String)

    var errorDescription: String? {
        switch self {
        case .unreadable(let name): L("\(name) açılamadı", "Couldn't open \(name)")
        case .locked(let name): L("\(name) şifreli; önce şifresini kaldır", "\(name) is locked; unlock it first")
        case .wrongPassword: L("Şifre yanlış", "Wrong password")
        case .notLocked(let name): L("\(name) zaten şifresiz", "\(name) isn't locked")
        case .pagesOutOfRange(let count): L("Bu PDF'te \(count) sayfa var", "This PDF has \(count) pages")
        case .noPagesLeft: L("Hiç sayfa kalmazdı", "No pages would be left")
        case .notSmaller: L("Zaten küçük; daha fazla küçülmedi", "Already small; it didn't get smaller")
        case .noText: L("İçinde okunacak metin yok", "There's no text in it to read")
        case .noSubject: L("Ayrılacak bir şey bulunamadı", "Couldn't find anything to cut out")
        case .tooSmall(let size): L("Görsel en az \(size) px olmalı", "The image needs to be at least \(size) px")
        case .alreadyThatSmall: L("Zaten bu boyuttan küçük", "It's already smaller than that")
        case .cantWrite(let name): L("\(name) kaydedilemedi", "Couldn't save \(name)")
        }
    }
}

/// PDF tools on this Mac with PDFKit: nothing is uploaded. Every tool writes a new file and leaves the original as it
/// was. Plain functions, run off the main thread.
enum PDFTools {
    static func open(_ url: URL) throws -> PDFDocument {
        guard let document = PDFDocument(url: url) else { throw FileToolError.unreadable(url.lastPathComponent) }
        return document
    }

    /// Open and readable: a locked PDF can't be changed without its password.
    static func openUnlocked(_ url: URL) throws -> PDFDocument {
        let document = try open(url)
        if document.isLocked { throw FileToolError.locked(url.lastPathComponent) }
        return document
    }

    static func pageCount(_ url: URL) -> Int? { PDFDocument(url: url)?.pageCount }

    private static func write(_ document: PDFDocument, to output: URL, options: [PDFDocumentWriteOption: Any] = [:]) throws {
        try FileManager.default.createDirectory(at: output.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard document.write(to: output, withOptions: options.isEmpty ? nil : options) else {
            throw FileToolError.cantWrite(output.lastPathComponent)
        }
    }

    /// One PDF from PDFs and pictures, in the order given; each picture becomes a page of its own size.
    static func merge(_ inputs: [URL], to output: URL) throws {
        let merged = PDFDocument()
        for input in inputs {
            if input.pathExtension.lowercased() == "pdf" {
                let document = try openUnlocked(input)
                for index in 0..<document.pageCount {
                    // A copy: a page can only belong to one document.
                    if let page = document.page(at: index)?.copy() as? PDFPage { merged.insert(page, at: merged.pageCount) }
                }
            } else {
                guard let image = NSImage(contentsOf: input), let page = imagePage(image) else { throw FileToolError.unreadable(input.lastPathComponent) }
                merged.insert(page, at: merged.pageCount)
            }
        }
        try write(merged, to: output)
    }

    /// A page as big as the picture at 72 dpi, so it prints at its real size.
    private static func imagePage(_ image: NSImage) -> PDFPage? {
        guard let rep = image.representations.first else { return PDFPage(image: image) }
        let pixels = CGSize(width: rep.pixelsWide, height: rep.pixelsHigh)
        // Photos with no size of their own come out huge; keep them at screen size instead.
        if pixels.width > 0, rep.size.width <= 0 { image.size = pixels }
        return PDFPage(image: image)
    }

    /// Every page as its own PDF in `folder`, named "<base> 01.pdf"…
    static func split(_ input: URL, into folder: URL, base: String) throws -> [URL] {
        let document = try openUnlocked(input)
        let digits = String(document.pageCount).count
        var outputs: [URL] = []
        for index in 0..<document.pageCount {
            guard let page = document.page(at: index)?.copy() as? PDFPage else { continue }
            let single = PDFDocument()
            single.insert(page, at: 0)
            let number = String(format: "%0\(max(2, digits))d", index + 1)
            let output = folder.appendingPathComponent("\(base) \(number).pdf")
            try write(single, to: output)
            outputs.append(output)
        }
        return outputs
    }

    /// Only these pages (0-based), in the order given.
    static func keep(_ input: URL, pages: [Int], to output: URL) throws {
        let document = try openUnlocked(input)
        guard pages.allSatisfy({ (0..<document.pageCount).contains($0) }) else { throw FileToolError.pagesOutOfRange(document.pageCount) }
        let result = PDFDocument()
        for index in pages {
            if let page = document.page(at: index)?.copy() as? PDFPage { result.insert(page, at: result.pageCount) }
        }
        try write(result, to: output)
    }

    /// Every page but these (0-based).
    static func remove(_ input: URL, pages: [Int], to output: URL) throws {
        let document = try openUnlocked(input)
        guard pages.allSatisfy({ (0..<document.pageCount).contains($0) }) else { throw FileToolError.pagesOutOfRange(document.pageCount) }
        let kept = (0..<document.pageCount).filter { !pages.contains($0) }
        guard !kept.isEmpty else { throw FileToolError.noPagesLeft }
        try keep(input, pages: kept, to: output)
    }

    static func reverse(_ input: URL, to output: URL) throws {
        let count = try openUnlocked(input).pageCount
        try keep(input, pages: Array((0..<count).reversed()), to: output)
    }

    /// Every page turned by 90, 180 or 270 degrees clockwise.
    static func rotate(_ input: URL, by degrees: Int, to output: URL) throws {
        let document = try openUnlocked(input)
        for index in 0..<document.pageCount {
            guard let page = document.page(at: index) else { continue }
            page.rotation = ((page.rotation + degrees) % 360 + 360) % 360
        }
        try write(document, to: output)
    }

    /// macOS's own "Reduce File Size" filter, a little sharper: pictures inside become JPEGs at 150 dpi and at most
    /// 2400 px; text and drawings stay as they are.
    private static var smallerFilter: QuartzFilter? {
        let properties: [String: Any] = [
            "Domains": ["Applications": true],
            "FilterType": 1,
            "Name": "Nabız",
            "FilterData": ["ColorSettings": ["ImageSettings": [
                "Compression Quality": 0.65,
                "ImageCompression": "ImageJPEGCompress",
                "ImageScaleSettings": ["ImageResolution": 150, "ImageScaleInterpolate": true, "ImageSizeMax": 2400, "ImageSizeMin": 0],
            ]]],
        ]
        return QuartzFilter(properties: properties)
    }

    /// Pictures inside made lighter (see `smallerFilter`). Throws `notSmaller` (and removes the copy) when that
    /// doesn't help, so a text-only PDF isn't replaced by a bigger one.
    @discardableResult
    static func compress(_ input: URL, to output: URL) throws -> (before: Int64, after: Int64) {
        let document = try openUnlocked(input)
        guard let filter = smallerFilter else { throw FileToolError.cantWrite(output.lastPathComponent) }
        try write(document, to: output, options: [PDFDocumentWriteOption(rawValue: "QuartzFilter"): filter])
        let before = FileTools.size(input), after = FileTools.size(output)
        // Less than 5% isn't worth a second file.
        guard after < before - before / 20 else {
            try? FileManager.default.removeItem(at: output)
            throw FileToolError.notSmaller
        }
        return (before, after)
    }

    /// The text layer, page by page.
    static func text(_ input: URL) throws -> String {
        let document = try openUnlocked(input)
        let pages = (0..<document.pageCount).compactMap { document.page(at: $0)?.string?.trimmingCharacters(in: .whitespacesAndNewlines) }
        let text = pages.filter { !$0.isEmpty }.joined(separator: "\n\n")
        guard !text.isEmpty else { throw FileToolError.noText }
        return text
    }

    /// Every page as a PNG, sharp enough to read and print (`scale` × 72 dpi).
    static func images(_ input: URL, into folder: URL, base: String, scale: CGFloat = 2.5) throws -> [URL] {
        let document = try openUnlocked(input)
        let digits = String(document.pageCount).count
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var outputs: [URL] = []
        for index in 0..<document.pageCount {
            guard let page = document.page(at: index), let image = render(page, scale: scale) else { continue }
            let number = String(format: "%0\(max(2, digits))d", index + 1)
            let output = folder.appendingPathComponent("\(base) \(number).png")
            try ImageTools.write(image, to: output, type: .png)
            outputs.append(output)
        }
        return outputs
    }

    /// A page drawn on white (PDF pages have no background of their own).
    static func render(_ page: PDFPage, scale: CGFloat) -> CGImage? {
        let bounds = page.bounds(for: .mediaBox)
        let rotated = page.rotation % 180 != 0
        let size = CGSize(width: (rotated ? bounds.height : bounds.width) * scale, height: (rotated ? bounds.width : bounds.height) * scale)
        guard size.width >= 1, size.height >= 1,
              let context = CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(origin: .zero, size: size))
        context.scaleBy(x: scale, y: scale)
        page.draw(with: .mediaBox, to: context)
        return context.makeImage()
    }

    /// A copy that asks for `password` to open (AES encryption from PDFKit).
    static func protect(_ input: URL, password: String, to output: URL) throws {
        let document = try openUnlocked(input)
        try write(document, to: output, options: [.userPasswordOption: password, .ownerPasswordOption: password])
    }

    /// A copy without the password, given the right one.
    static func unlock(_ input: URL, password: String, to output: URL) throws {
        let document = try open(input)
        guard document.isEncrypted || document.isLocked else { throw FileToolError.notLocked(input.lastPathComponent) }
        if document.isLocked, !document.unlock(withPassword: password) { throw FileToolError.wrongPassword }
        // Written page by page into a new document, which carries no password.
        let copy = PDFDocument()
        for index in 0..<document.pageCount {
            if let page = document.page(at: index)?.copy() as? PDFPage { copy.insert(page, at: copy.pageCount) }
        }
        try write(copy, to: output)
    }

    /// Title, author, the app that made it and the dates, as far as they can be read: shown before they're removed.
    static func metadata(_ url: URL) -> [String] {
        guard let attributes = PDFDocument(url: url)?.documentAttributes else { return [] }
        let keys: [PDFDocumentAttribute] = [.titleAttribute, .authorAttribute, .subjectAttribute, .creatorAttribute, .producerAttribute, .keywordsAttribute]
        return keys.compactMap { key in
            if let text = attributes[key] as? String, !text.isEmpty { return text }
            if let list = attributes[key] as? [String], !list.isEmpty { return list.joined(separator: ", ") }
            return nil
        }
    }

    /// A copy without title, author, the app that made it, keywords or dates.
    static func stripMetadata(_ input: URL, to output: URL) throws {
        let document = try openUnlocked(input)
        let copy = PDFDocument()
        for index in 0..<document.pageCount {
            if let page = document.page(at: index)?.copy() as? PDFPage { copy.insert(page, at: copy.pageCount) }
        }
        // An empty producer and creator, or PDFKit fills in its own.
        copy.documentAttributes = [PDFDocumentAttribute.creatorAttribute: "", PDFDocumentAttribute.producerAttribute: ""]
        try write(copy, to: output)
    }
}
