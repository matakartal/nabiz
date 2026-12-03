// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import CoreImage
import ImageIO
import UniformTypeIdentifiers
import Vision

/// Picture tools on this Mac with ImageIO and Vision: nothing is uploaded. Every tool writes a new file and leaves the
/// original as it was. Plain functions, run off the main thread.
enum ImageTools {
    enum Format: String, CaseIterable, Sendable {
        case jpeg, png, heic, avif, tiff

        var type: UTType {
            switch self {
            case .jpeg: .jpeg
            case .png: .png
            case .heic: .heic
            case .avif: UTType("public.avif") ?? .heic
            case .tiff: .tiff
            }
        }

        var fileExtension: String { self == .jpeg ? "jpg" : rawValue }
        var title: String { self == .jpeg ? "JPEG" : rawValue.uppercased() }
        var keepsTransparency: Bool { self != .jpeg }

        /// This Mac can save it (AVIF needs a newer macOS).
        var isWritable: Bool {
            (CGImageDestinationCopyTypeIdentifiers() as? [String] ?? []).contains(type.identifier)
        }

        static func of(_ url: URL) -> Format? {
            guard let type = UTType(filenameExtension: url.pathExtension.lowercased()) else { return nil }
            return allCases.first { type.conforms(to: $0.type) }
        }
    }

    struct Info: Equatable, Sendable {
        let width: Int
        let height: Int
        let hasAlpha: Bool
        /// Where it was taken, as saved in the photo.
        let hasLocation: Bool
        /// Camera, date and other EXIF details.
        let hasCameraDetails: Bool
    }

    /// Images this Mac can open (not PDFs, which have their own tools).
    static func isImage(_ url: URL) -> Bool {
        guard let type = UTType(filenameExtension: url.pathExtension.lowercased()) else { return false }
        return type.conforms(to: .image) && !type.conforms(to: .pdf)
    }

    static func info(_ url: URL) -> Info? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else { return nil }
        var width = properties[kCGImagePropertyPixelWidth] as? Int ?? 0
        var height = properties[kCGImagePropertyPixelHeight] as? Int ?? 0
        // Sideways photos: the size as it is seen.
        if let orientation = properties[kCGImagePropertyOrientation] as? Int, orientation >= 5 { swap(&width, &height) }
        let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any] ?? [:]
        let tiff = properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any] ?? [:]
        return Info(width: width, height: height, hasAlpha: properties[kCGImagePropertyHasAlpha] as? Bool ?? false,
                    hasLocation: !(properties[kCGImagePropertyGPSDictionary] as? [CFString: Any] ?? [:]).isEmpty,
                    hasCameraDetails: tiff[kCGImagePropertyTIFFModel] != nil || exif[kCGImagePropertyExifDateTimeOriginal] != nil
                        || exif[kCGImagePropertyExifLensModel] != nil)
    }

    /// The picture upright (its orientation applied), at most `maxPixels` on its long side.
    static func load(_ url: URL, maxPixels: Int? = nil) throws -> CGImage {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), CGImageSourceGetCount(source) > 0 else {
            throw FileToolError.unreadable(url.lastPathComponent)
        }
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] ?? [:]
        let full = max(properties[kCGImagePropertyPixelWidth] as? Int ?? 0, properties[kCGImagePropertyPixelHeight] as? Int ?? 0)
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: min(maxPixels ?? full, full > 0 ? full : (maxPixels ?? 16_384)),
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw FileToolError.unreadable(url.lastPathComponent)
        }
        return image
    }

    /// The source's details (date, camera, colour profile) carried over, but upright now.
    private static func carriedProperties(_ url: URL) -> [CFString: Any] {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              var properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else { return [:] }
        properties[kCGImagePropertyOrientation] = 1
        if var tiff = properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any] {
            tiff[kCGImagePropertyTIFFOrientation] = 1
            properties[kCGImagePropertyTIFFDictionary] = tiff
        }
        for key in [kCGImagePropertyPixelWidth, kCGImagePropertyPixelHeight, kCGImagePropertyHasAlpha] { properties[key] = nil }
        return properties
    }

    static func write(_ image: CGImage, to output: URL, type: UTType, quality: Double? = nil, properties: [CFString: Any] = [:]) throws {
        try FileManager.default.createDirectory(at: output.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard let destination = CGImageDestinationCreateWithURL(output as CFURL, type.identifier as CFString, 1, nil) else {
            throw FileToolError.cantWrite(output.lastPathComponent)
        }
        var options = properties
        if let quality { options[kCGImageDestinationLossyCompressionQuality] = quality }
        CGImageDestinationAddImage(destination, image, options as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw FileToolError.cantWrite(output.lastPathComponent) }
    }

    /// JPEG has no transparency: put the picture on white first, or see-through parts turn black.
    private static func flattened(_ image: CGImage) -> CGImage {
        guard image.alphaInfo != .none, image.alphaInfo != .noneSkipLast, image.alphaInfo != .noneSkipFirst,
              let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: image.colorSpace ?? CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return image }
        let rect = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(rect)
        context.draw(image, in: rect)
        return context.makeImage() ?? image
    }

    /// The same picture in another format; photos keep their date and camera details.
    static func convert(_ input: URL, to format: Format, output: URL) throws {
        var image = try load(input)
        if !format.keepsTransparency { image = flattened(image) }
        let quality: Double? = switch format {
        case .jpeg: 0.9
        case .heic, .avif: 0.8
        case .png, .tiff: nil
        }
        try write(image, to: output, type: format.type, quality: quality, properties: carriedProperties(input))
    }

    /// The format a smaller copy is saved in: photos stay photos; a PNG without transparency becomes a JPEG.
    static func compressedFormat(for input: URL) -> Format {
        switch Format.of(input) {
        case .heic: .heic
        case .avif: .avif
        case .png, .tiff: info(input)?.hasAlpha == true ? .png : .jpeg
        default: .jpeg
        }
    }

    /// A smaller copy without the hidden details (location, camera). Throws `notSmaller` when it doesn't help.
    @discardableResult
    static func compress(_ input: URL, output: URL) throws -> (before: Int64, after: Int64) {
        let format = compressedFormat(for: input)
        var image = try load(input)
        if !format.keepsTransparency { image = flattened(image) }
        let quality: Double? = switch format {
        case .jpeg: 0.72
        case .heic, .avif: 0.6
        case .png, .tiff: nil
        }
        // Only the colour profile is carried over; it doesn't cost much and keeps the colours right.
        try write(image, to: output, type: format.type, quality: quality)
        let before = FileTools.size(input), after = FileTools.size(output)
        guard after < before - before / 20 else {
            try? FileManager.default.removeItem(at: output)
            throw FileToolError.notSmaller
        }
        return (before, after)
    }

    /// How big to make it: a share of the size, a longest side, or a box to fit in.
    enum Resize: Equatable, Sendable {
        case percent(Int)
        case longSide(Int)
        case box(Int, Int)

        /// "50%", "1200", "800x600" (also "800×600" or "800 x 600").
        static func parse(_ text: String) -> Resize? {
            let text = text.lowercased().replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "px", with: "")
            if text.hasSuffix("%"), let value = Int(text.dropLast()), (1...99).contains(value) { return .percent(value) }
            if text.hasPrefix("%"), let value = Int(text.dropFirst()), (1...99).contains(value) { return .percent(value) }
            let box = text.split(whereSeparator: { $0 == "x" || $0 == "×" }).compactMap { Int($0) }
            if box.count == 2, box.allSatisfy({ (16...20_000).contains($0) }), text.contains(where: { $0 == "x" || $0 == "×" }) {
                return .box(box[0], box[1])
            }
            if let value = Int(text), (16...20_000).contains(value) { return .longSide(value) }
            return nil
        }

        var label: String {
            switch self {
            case .percent(let value): "%\(value)"
            case .longSide(let value): "\(value) px"
            case .box(let width, let height): "\(width)×\(height)"
            }
        }

        /// The longest side to ask for, for a picture of this size.
        func longSide(for width: Int, _ height: Int) -> Int {
            let long = max(width, height)
            switch self {
            case .percent(let value): return max(1, long * value / 100)
            case .longSide(let value): return value
            case .box(let boxWidth, let boxHeight):
                let scale = min(Double(boxWidth) / Double(max(1, width)), Double(boxHeight) / Double(max(1, height)))
                return max(1, Int((Double(long) * scale).rounded()))
            }
        }
    }

    /// A smaller copy in the same format. Never makes a picture bigger.
    static func resize(_ input: URL, to size: Resize, output: URL) throws {
        guard let info = info(input) else { throw FileToolError.unreadable(input.lastPathComponent) }
        let long = size.longSide(for: info.width, info.height)
        guard long < max(info.width, info.height) else { throw FileToolError.alreadyThatSmall }
        let image = try load(input, maxPixels: long)
        let format = Format.of(input) ?? .png
        let writable = format.isWritable ? format : .png
        let quality: Double? = writable == .jpeg ? 0.9 : (writable == .heic || writable == .avif) ? 0.8 : nil
        try write(writable.keepsTransparency ? image : flattened(image), to: output, type: writable.type, quality: quality,
                  properties: carriedProperties(input))
    }

    /// A copy without location, camera, dates or other hidden details. JPEG, HEIC, PNG and TIFF are copied as they
    /// are (no quality lost); only which way up it is stays.
    static func stripMetadata(_ input: URL, output: URL) throws {
        guard let source = CGImageSourceCreateWithURL(input as CFURL, nil), let type = CGImageSourceGetType(source) else {
            throw FileToolError.unreadable(input.lastPathComponent)
        }
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] ?? [:]
        let metadata = CGImageMetadataCreateMutable()
        if let orientation = properties[kCGImagePropertyOrientation] as? Int, orientation != 1 {
            CGImageMetadataSetValueMatchingImageProperty(metadata, kCGImagePropertyTIFFDictionary, kCGImagePropertyTIFFOrientation,
                                                         orientation as CFNumber)
        }
        try FileManager.default.createDirectory(at: output.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard let destination = CGImageDestinationCreateWithURL(output as CFURL, type, 1, nil) else {
            throw FileToolError.cantWrite(output.lastPathComponent)
        }
        let options: [CFString: Any] = [
            kCGImageDestinationMetadata: metadata,
            kCGImageDestinationMergeMetadata: false,
            kCGImageMetadataShouldExcludeGPS: true,
            kCGImageMetadataShouldExcludeXMP: true,
        ]
        var error: Unmanaged<CFError>?
        if CGImageDestinationCopyImageSource(destination, source, options as CFDictionary, &error) { return }
        // Formats that can't be copied as they are: saved again, without the details.
        let image = try load(input)
        try write(image, to: output, type: UTType(type as String) ?? .png, quality: 0.95)
    }

    /// Turned clockwise by 90, 180 or 270 degrees. JPEG and HEIC only get a new "which way up" mark (no quality
    /// lost); other formats are drawn again.
    static func rotate(_ input: URL, by degrees: Int, output: URL) throws {
        let turns = ((degrees / 90) % 4 + 4) % 4
        guard let source = CGImageSourceCreateWithURL(input as CFURL, nil), let type = CGImageSourceGetType(source) else {
            throw FileToolError.unreadable(input.lastPathComponent)
        }
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] ?? [:]
        let current = properties[kCGImagePropertyOrientation] as? Int ?? 1
        let cycle = [1, 6, 3, 8]
        let format = Format.of(input)
        if format == .jpeg || format == .heic, let index = cycle.firstIndex(of: current) {
            try FileManager.default.createDirectory(at: output.deletingLastPathComponent(), withIntermediateDirectories: true)
            if let destination = CGImageDestinationCreateWithURL(output as CFURL, type, 1, nil) {
                let options: [CFString: Any] = [kCGImageDestinationOrientation: cycle[(index + turns) % 4]]
                var error: Unmanaged<CFError>?
                if CGImageDestinationCopyImageSource(destination, source, options as CFDictionary, &error) { return }
            }
        }
        let image = try load(input)
        let swapSides = turns % 2 == 1
        let width = swapSides ? image.height : image.width, height = swapSides ? image.width : image.height
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: image.colorSpace ?? CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { throw FileToolError.cantWrite(output.lastPathComponent) }
        context.translateBy(x: CGFloat(width) / 2, y: CGFloat(height) / 2)
        context.rotate(by: -CGFloat(turns) * .pi / 2)
        context.draw(image, in: CGRect(x: -CGFloat(image.width) / 2, y: -CGFloat(image.height) / 2, width: CGFloat(image.width), height: CGFloat(image.height)))
        guard let rotated = context.makeImage() else { throw FileToolError.cantWrite(output.lastPathComponent) }
        let target = format.flatMap { $0.isWritable ? $0 : nil } ?? .png
        try write(target.keepsTransparency ? rotated : flattened(rotated), to: output, type: target.type,
                  quality: target == .jpeg ? 0.92 : nil, properties: carriedProperties(input))
    }

    /// The main subject on a transparent background, as a PNG (Vision, on this Mac).
    static func removeBackground(_ input: URL, output: URL) throws {
        let image = try load(input)
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        try handler.perform([request])
        guard let result = request.results?.first, !result.allInstances.isEmpty else { throw FileToolError.noSubject }
        let buffer = try result.generateMaskedImage(ofInstances: result.allInstances, from: handler, croppedToInstancesExtent: false)
        let picture = CIImage(cvPixelBuffer: buffer)
        guard let cut = CIContext().createCGImage(picture, from: picture.extent, format: .RGBA8,
                                                  colorSpace: image.colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB)) else {
            throw FileToolError.noSubject
        }
        try write(cut, to: output, type: .png)
    }

    /// Vision's text reader can take half a minute to load the first time after launch: started in the background as
    /// soon as the picture tools are shown, so it is ready when "Copy the text" is picked.
    nonisolated(unsafe) private static var warmedUp = false

    static func warmUpTextReader() {
        guard !warmedUp else { return }
        warmedUp = true
        Task.detached(priority: .utility) {
            guard let context = CGContext(data: nil, width: 64, height: 32, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue), let blank = context.makeImage() else { return }
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["tr-TR", "en-US"]
            try? VNImageRequestHandler(cgImage: blank, options: [:]).perform([request])
        }
    }

    /// The words in the picture, top to bottom (Vision, on this Mac; Turkish and English).
    static func recognizeText(_ input: URL) throws -> String {
        let image = try load(input, maxPixels: 4096)
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.recognitionLanguages = ["tr-TR", "en-US"]
        try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
        let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
        guard !lines.isEmpty else { throw FileToolError.noText }
        return lines.joined(separator: "\n")
    }

    /// The middle square of the picture.
    static func square(_ image: CGImage) -> CGImage {
        let side = min(image.width, image.height)
        let rect = CGRect(x: (image.width - side) / 2, y: (image.height - side) / 2, width: side, height: side)
        return image.cropping(to: rect) ?? image
    }

    static func scaled(_ image: CGImage, to side: Int) -> CGImage? {
        guard let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        return context.makeImage()
    }

    /// An app icon set from one picture (its middle square): AppIcon.icns for a Mac app, favicon.ico and PNGs for a
    /// website, and the 1024 px picture App Store Connect and Xcode ask for.
    static func appIcon(_ input: URL, into folder: URL) throws -> [URL] {
        let source = square(try load(input))
        guard source.width >= 512 else { throw FileToolError.tooSmall(512) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var outputs: [URL] = []

        // The Mac's icon file: each size once, and again twice as sharp for Retina screens.
        let icns = folder.appendingPathComponent("AppIcon.icns")
        let icnsSizes: [(side: Int, retina: Bool)] = [(16, false), (32, true), (32, false), (64, true), (128, false), (256, true),
                                                      (256, false), (512, true), (512, false), (1024, true)]
        if let destination = CGImageDestinationCreateWithURL(icns as CFURL, UTType.icns.identifier as CFString, icnsSizes.count, nil) {
            for entry in icnsSizes {
                guard let image = scaled(source, to: entry.side) else { continue }
                let dpi = entry.retina ? 144 : 72
                CGImageDestinationAddImage(destination, image, [kCGImagePropertyDPIWidth: dpi, kCGImagePropertyDPIHeight: dpi] as CFDictionary)
            }
            if CGImageDestinationFinalize(destination) { outputs.append(icns) }
        }

        let ico = folder.appendingPathComponent("favicon.ico")
        if let destination = CGImageDestinationCreateWithURL(ico as CFURL, "com.microsoft.ico" as CFString, 3, nil) {
            for side in [16, 32, 48] {
                if let image = scaled(source, to: side) { CGImageDestinationAddImage(destination, image, nil) }
            }
            if CGImageDestinationFinalize(destination) { outputs.append(ico) }
        }

        for (name, side) in [("icon-1024.png", 1024), ("icon-512.png", 512), ("icon-192.png", 192), ("apple-touch-icon.png", 180), ("favicon-32.png", 32)] {
            guard side <= max(source.width, 1024), let image = scaled(source, to: side) else { continue }
            let output = folder.appendingPathComponent(name)
            try write(image, to: output, type: .png)
            outputs.append(output)
        }
        return outputs
    }
}
