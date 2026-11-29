// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import ImageIO
import PDFKit
import UniformTypeIdentifiers

/// Quick changes to files from the launcher's ⌘K and the file shelf: pictures to JPEG or PNG, half the size, or into
/// one PDF, and PDFs joined into one. A new file is always written next to the first one ("photo 2.jpg" when
/// "photo.jpg" is taken); the originals are never changed. New pictures carry no location or camera details.
enum FileConvert {
    enum Operation: String, CaseIterable, Sendable {
        case jpeg, png, half, imagesToPDF, mergePDFs

        var title: String {
            switch self {
            case .jpeg: L("JPEG'e dönüştür", "Convert to JPEG")
            case .png: L("PNG'ye dönüştür", "Convert to PNG")
            case .half: L("Yarı boyuta küçült", "Make it half the size")
            case .imagesToPDF: L("Tek PDF yap", "Make one PDF")
            case .mergePDFs: L("PDF'leri birleştir", "Join the PDFs")
            }
        }

        var symbol: String {
            switch self {
            case .jpeg, .png: "photo"
            case .half: "arrow.down.right.and.arrow.up.left"
            case .imagesToPDF: "doc.richtext"
            case .mergePDFs: "doc.on.doc"
            }
        }
    }

    nonisolated static func isImage(_ url: URL) -> Bool {
        guard let type = UTType(filenameExtension: url.pathExtension) else { return false }
        return type.conforms(to: .image) && !type.conforms(to: .pdf)
    }

    nonisolated static func isPDF(_ url: URL) -> Bool {
        UTType(filenameExtension: url.pathExtension)?.conforms(to: .pdf) == true
    }

    /// What fits these files: picture changes when they are all pictures, a PDF from two or more pictures,
    /// joining when there are two or more PDFs and nothing else. Converting to the format a file already has is left out.
    nonisolated static func operations(for urls: [URL]) -> [Operation] {
        guard !urls.isEmpty else { return [] }
        if urls.allSatisfy(isImage) {
            var list: [Operation] = []
            if !urls.allSatisfy({ ["jpg", "jpeg"].contains($0.pathExtension.lowercased()) }) { list.append(.jpeg) }
            if !urls.allSatisfy({ $0.pathExtension.lowercased() == "png" }) { list.append(.png) }
            list.append(.half)
            list.append(.imagesToPDF)
            return list
        }
        if urls.count >= 2, urls.allSatisfy(isPDF) { return [.mergePDFs] }
        return []
    }

    /// A name that isn't taken yet, in `folder`: "photo.jpg", then "photo 2.jpg", "photo 3.jpg"…
    nonisolated static func freeURL(in folder: URL, name: String, ext: String,
                                    exists: (String) -> Bool = { FileManager.default.fileExists(atPath: $0) }) -> URL {
        var candidate = folder.appendingPathComponent(name).appendingPathExtension(ext)
        var number = 2
        while exists(candidate.path) {
            candidate = folder.appendingPathComponent("\(name) \(number)").appendingPathExtension(ext)
            number += 1
        }
        return candidate
    }

    /// Runs off the main thread; returns the new files (empty when nothing could be made).
    nonisolated static func run(_ operation: Operation, on urls: [URL]) -> [URL] {
        switch operation {
        case .jpeg: return urls.compactMap { writeImage($0, type: .jpeg, scale: 1) }
        case .png: return urls.compactMap { writeImage($0, type: .png, scale: 1) }
        case .half: return urls.compactMap { writeImage($0, type: nil, scale: 0.5) }
        case .imagesToPDF: return [imagesToPDF(urls)].compactMap { $0 }
        case .mergePDFs: return [mergePDFs(urls)].compactMap { $0 }
        }
    }

    /// Reads the picture upright (its orientation applied), scales it and writes it without its metadata.
    /// `type` nil keeps the file's own format when it can be written, JPEG otherwise.
    nonisolated private static func writeImage(_ url: URL, type: UTType?, scale: Double) -> URL? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int, width > 0, height > 0 else { return nil }
        let longest = max(1, Int((Double(max(width, height)) * scale).rounded()))
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                        kCGImageSourceCreateThumbnailWithTransform: true,
                                        kCGImageSourceThumbnailMaxPixelSize: longest]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let writable = Set((CGImageDestinationCopyTypeIdentifiers() as? [String]) ?? [])
        let own = UTType(filenameExtension: url.pathExtension)
        let target = type ?? (own.map { writable.contains($0.identifier) } == true ? own : nil) ?? .jpeg
        let ext = target == .jpeg ? "jpg" : target.preferredFilenameExtension ?? "jpg"
        let base = url.deletingPathExtension().lastPathComponent
        let name = scale < 1 ? L("\(base) küçük", "\(base) small") : base
        let output = freeURL(in: url.deletingLastPathComponent(), name: name, ext: ext)
        guard let destination = CGImageDestinationCreateWithURL(output as CFURL, target.identifier as CFString, 1, nil) else { return nil }
        let quality: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: 0.85]
        CGImageDestinationAddImage(destination, image, quality as CFDictionary)
        return CGImageDestinationFinalize(destination) ? output : nil
    }

    nonisolated private static func imagesToPDF(_ urls: [URL]) -> URL? {
        let document = PDFDocument()
        for url in urls {
            guard let image = NSImage(contentsOf: url), let page = PDFPage(image: image) else { continue }
            document.insert(page, at: document.pageCount)
        }
        return save(document, near: urls)
    }

    nonisolated private static func mergePDFs(_ urls: [URL]) -> URL? {
        let document = PDFDocument()
        for url in urls {
            // A locked PDF can't be read without its password, so it is skipped rather than joined blank.
            guard let part = PDFDocument(url: url), !part.isLocked else { continue }
            for index in 0..<part.pageCount {
                if let page = part.page(at: index) { document.insert(page, at: document.pageCount) }
            }
        }
        return save(document, near: urls)
    }

    nonisolated private static func save(_ document: PDFDocument, near urls: [URL]) -> URL? {
        guard document.pageCount > 0, let first = urls.first else { return nil }
        let name = first.deletingPathExtension().lastPathComponent + (urls.count > 1 ? L(" ve diğerleri", " and others") : "")
        let output = freeURL(in: first.deletingLastPathComponent(), name: name, ext: "pdf")
        return document.write(to: output) ? output : nil
    }

    /// Does the work, then says how it went; `done` gets the new files (on the main thread).
    @MainActor
    static func perform(_ operation: Operation, on urls: [URL], done: @escaping @MainActor ([URL]) -> Void = { _ in }) {
        Monitor.panelActions.flash(L("Hazırlanıyor…", "Working…"))
        Task {
            let made = await Task.detached(priority: .userInitiated) { run(operation, on: urls) }.value
            if made.isEmpty {
                Monitor.panelActions.flash(L("Yapılamadı", "Couldn't do it"))
            } else {
                Monitor.panelActions.flash(made.count == 1 ? L("\(made[0].lastPathComponent) hazır", "\(made[0].lastPathComponent) is ready")
                                                           : L("\(made.count) dosya hazır", "\(made.count) files ready"))
            }
            done(made)
        }
    }
}
