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
    case alreadySearchable
    case cantWrite(String)
    case noFaces
    case noColors
    case noVideo
    case noCodes
    case noAudio
    /// The size asked for is too small for this long a video; the smallest that works.
    case limitTooSmall(String)
    /// A part of a video to keep that ends before it starts.
    case trimEmpty
    /// It starts after the video ends; how long the video is.
    case trimOutside(String)
    /// The part typed is the whole video.
    case trimWhole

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
        case .alreadySearchable: L("Bütün sayfalarda zaten metin var", "Every page already has text")
        case .cantWrite(let name): L("\(name) kaydedilemedi", "Couldn't save \(name)")
        case .noFaces: L("Yüz bulunamadı", "No faces found")
        case .noColors: L("Renk bulunamadı; görsel tamamen saydam", "No colours found; the picture is all see-through")
        case .noVideo: L("İçinde görüntü yok", "There's no picture in it")
        case .noCodes: L("QR kodu ya da barkod bulunamadı", "No QR code or barcode found")
        case .noAudio: L("İçinde ses yok", "There's no sound in it")
        case .limitTooSmall(let least): L("Bu uzunlukta bir video için çok küçük; en az \(least) olabilir",
                                          "Too small for a video this long; it can be \(least) at the least")
        case .trimEmpty: L("Başlangıç bitişten önce olmalı", "The start has to come before the end")
        case .trimOutside(let length): L("Video \(length) uzunluğunda; başlangıç bundan önce olmalı",
                                         "The video is \(length) long; the start has to come before that")
        case .trimWhole: L("Bu, videonun tamamı; kesilecek bir şey yok", "That's the whole video; there's nothing to cut")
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
    /// Each file gets a bookmark in the sidebar of Preview and other readers, with its own bookmarks inside it.
    static func merge(_ inputs: [URL], to output: URL) throws {
        let merged = PDFDocument()
        let root = PDFOutline()
        var parts: [(source: PDFDocument, start: Int)] = []
        for input in inputs {
            let start = merged.pageCount
            var sourceOutline: PDFOutline?
            var source: PDFDocument?
            if input.pathExtension.lowercased() == "pdf" {
                let document = try openUnlocked(input)
                for index in 0..<document.pageCount {
                    // A copy: a page can only belong to one document.
                    if let page = document.page(at: index)?.copy() as? PDFPage { merged.insert(page, at: merged.pageCount) }
                }
                sourceOutline = document.outlineRoot
                source = document
                parts.append((document, start))
            } else {
                guard let image = NSImage(contentsOf: input), let page = imagePage(image) else { throw FileToolError.unreadable(input.lastPathComponent) }
                merged.insert(page, at: merged.pageCount)
            }
            guard inputs.count > 1, let first = merged.page(at: start) else { continue }
            let mark = PDFOutline()
            mark.label = input.deletingPathExtension().lastPathComponent
            mark.destination = PDFDestination(page: first, at: CGPoint(x: 0, y: first.bounds(for: .mediaBox).maxY))
            if let sourceOutline, let source { copyOutline(sourceOutline, from: source, into: mark, in: merged, offset: start) }
            root.insertChild(mark, at: root.numberOfChildren)
        }
        if root.numberOfChildren > 0 { merged.outlineRoot = root }
        for (source, start) in parts {
            for index in 0..<source.pageCount {
                if let page = merged.page(at: start + index), let original = source.page(at: index) {
                    retargetLinks(on: page, copiedFrom: original, in: merged) { start + $0 }
                }
            }
        }
        try write(merged, to: output)
    }

    /// A copied page's links to other pages of its document, pointed at the same pages in `result` (`map` gives where
    /// old page n went). A link whose page was left out is taken away; after the copy it would lead nowhere.
    static func retargetLinks(on copy: PDFPage, copiedFrom original: PDFPage, in result: PDFDocument, map: (Int) -> Int?) {
        guard let source = original.document else { return }
        let originals = original.annotations, copies = copy.annotations
        guard originals.count == copies.count else { return }
        for (old, annotation) in zip(originals, copies) where old.type == "Link" {
            // The copy's destination has lost its page; the original's still knows it.
            guard let destination = old.destination ?? (old.action as? PDFActionGoTo)?.destination, let target = destination.page else { continue }
            let index = source.index(for: target)
            guard index != NSNotFound else { continue }
            guard let new = map(index), let moved = result.page(at: new) else {
                copy.removeAnnotation(annotation)
                continue
            }
            let place = PDFDestination(page: moved, at: destination.point)
            if annotation.action is PDFActionGoTo { annotation.action = PDFActionGoTo(destination: place) } else { annotation.destination = place }
        }
    }

    /// A file's own bookmarks, pointed at the same pages in `merged`: page n there is `offset` + n, or `map(n)`. A
    /// bookmark whose page is gone (and has nothing under it) is left out.
    static func copyOutline(_ outline: PDFOutline, from source: PDFDocument, into parent: PDFOutline, in merged: PDFDocument, offset: Int = 0,
                            map: ((Int) -> Int?)? = nil) {
        for index in 0..<outline.numberOfChildren {
            guard let child = outline.child(at: index) else { continue }
            let copy = PDFOutline()
            copy.label = child.label
            if let destination = child.destination, let page = destination.page,
               let at = map.map({ $0(source.index(for: page)) }) ?? offset + source.index(for: page), let target = merged.page(at: at) {
                copy.destination = PDFDestination(page: target, at: destination.point)
            }
            copyOutline(child, from: source, into: copy, in: merged, offset: offset, map: map)
            if copy.destination != nil || copy.numberOfChildren > 0 { parent.insertChild(copy, at: parent.numberOfChildren) }
        }
    }

    /// The source's bookmarks and links between pages on a new document made of some of its pages (`order[n]` = old
    /// page of new page n).
    private static func carryOutline(from source: PDFDocument, to result: PDFDocument, order: [Int]) {
        var position: [Int: Int] = [:]
        for (new, old) in order.enumerated() where position[old] == nil { position[old] = new }
        for (new, old) in order.enumerated() {
            if let page = result.page(at: new), let original = source.page(at: old) {
                retargetLinks(on: page, copiedFrom: original, in: result) { position[$0] }
            }
        }
        guard let outline = source.outlineRoot, outline.numberOfChildren > 0 else { return }
        let root = PDFOutline()
        copyOutline(outline, from: source, into: root, in: result, map: { position[$0] })
        if root.numberOfChildren > 0 { result.outlineRoot = root }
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

    /// The pages in parts of `every` pages: "<base> 1-5.pdf", "<base> 6-10.pdf"…
    static func split(_ input: URL, into folder: URL, base: String, every: Int) throws -> [URL] {
        let document = try openUnlocked(input)
        guard every >= 1 else { return [] }
        var outputs: [URL] = []
        for start in stride(from: 0, to: document.pageCount, by: every) {
            let end = min(start + every, document.pageCount)
            let part = PDFDocument()
            for index in start..<end {
                if let page = document.page(at: index)?.copy() as? PDFPage { part.insert(page, at: part.pageCount) }
            }
            let output = folder.appendingPathComponent(end - start == 1 ? "\(base) \(start + 1).pdf" : "\(base) \(start + 1)-\(end).pdf")
            try write(part, to: output)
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
        carryOutline(from: document, to: result, order: pages)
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
    private static func smallerFilter(strong: Bool) -> QuartzFilter? {
        let properties: [String: Any] = [
            "Domains": ["Applications": true],
            "FilterType": 1,
            "Name": "Nabız",
            "FilterData": ["ColorSettings": ["ImageSettings": [
                "Compression Quality": strong ? 0.5 : 0.65,
                "ImageCompression": "ImageJPEGCompress",
                "ImageScaleSettings": ["ImageResolution": strong ? 100 : 150, "ImageScaleInterpolate": true,
                                       "ImageSizeMax": strong ? 1600 : 2400, "ImageSizeMin": 0],
            ]]],
        ]
        return QuartzFilter(properties: properties)
    }

    /// Pictures inside made lighter (see `smallerFilter`); `strong` for e-mail and upload limits, still readable on a
    /// screen. Throws `notSmaller` (and removes the copy) when that doesn't help, so a text-only PDF isn't replaced by
    /// a bigger one.
    @discardableResult
    static func compress(_ input: URL, to output: URL, strong: Bool = false) throws -> (before: Int64, after: Int64) {
        let document = try openUnlocked(input)
        guard let filter = smallerFilter(strong: strong) else { throw FileToolError.cantWrite(output.lastPathComponent) }
        try write(document, to: output, options: [PDFDocumentWriteOption(rawValue: "QuartzFilter"): filter])
        let before = FileTools.size(input), after = FileTools.size(output)
        // Less than 5% isn't worth a second file.
        guard after < before - before / 20 else {
            try? FileManager.default.removeItem(at: output)
            throw FileToolError.notSmaller
        }
        return (before, after)
    }

    /// The text, page by page. A scanned page (a picture of text) is read with Vision, so scans work too.
    static func text(_ input: URL, readScans: Bool = true) throws -> String {
        let document = try openUnlocked(input)
        let pages = (0..<document.pageCount).compactMap { index -> String? in
            guard let page = document.page(at: index) else { return nil }
            let own = page.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !own.isEmpty || !readScans { return own }
            return (try? recognize(page).map(\.text).joined(separator: "\n")) ?? ""
        }
        let text = pages.filter { !$0.isEmpty }.joined(separator: "\n\n")
        guard !text.isEmpty else { throw FileToolError.noText }
        return text
    }

    /// Pages with no text of their own: scans or photos of paper.
    static func scannedPages(_ document: PDFDocument) -> [Int] {
        (0..<document.pageCount).filter { index in
            (document.page(at: index)?.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "").count < 3
        }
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
        carryOutline(from: document, to: copy, order: Array(0..<document.pageCount))
        if let attributes = document.documentAttributes { copy.documentAttributes = attributes }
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
        carryOutline(from: document, to: copy, order: Array(0..<document.pageCount))
        // An empty producer and creator, or PDFKit fills in its own.
        copy.documentAttributes = [PDFDocumentAttribute.creatorAttribute: "", PDFDocumentAttribute.producerAttribute: ""]
        try write(copy, to: output)
    }
}
