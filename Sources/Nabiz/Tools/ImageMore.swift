// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import CoreText
import ImageIO
import UniformTypeIdentifiers
import Vision

/// More picture tools: smaller screenshots that stay sharp, a copy under a size, pictures joined into one, faces
/// hidden, the main colours, a watermark. All on this Mac; each writes a new file.
extension ImageTools {
    // MARK: Colours

    /// The colour space a picture's pixels are read and written in: its own when it is RGB (Display P3 screenshots
    /// keep their colours), otherwise sRGB.
    private static func rgbSpace(of image: CGImage) -> CGColorSpace {
        if let own = image.colorSpace, own.model == .rgb { return own }
        return CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
    }

    /// The picture's pixels, four bytes each (red, green, blue, alpha), top row first.
    static func rgba(_ image: CGImage, space: CGColorSpace? = nil) -> [UInt8]? {
        let width = image.width, height = image.height
        var data = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = data.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                          space: space ?? rgbSpace(of: image), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        return drawn ? data : nil
    }

    /// Up to `count` colours standing for all of the picture's, the most used first (median cut over its opaque
    /// pixels; a big picture is sampled).
    static func palette(of pixels: [UInt8], count: Int) -> [SIMD3<UInt8>] {
        var histogram: [UInt32: Int] = [:]
        let total = pixels.count / 4
        let step = max(1, total / 400_000)
        var index = 0
        while index < total {
            let at = index * 4
            if pixels[at + 3] > 127 {
                histogram[UInt32(pixels[at]) << 16 | UInt32(pixels[at + 1]) << 8 | UInt32(pixels[at + 2]), default: 0] += 1
            }
            index += step
        }
        typealias Entry = (color: SIMD3<Int>, weight: Int)
        let entries: [Entry] = histogram.map { (SIMD3(Int($0.key >> 16), Int($0.key >> 8 & 0xFF), Int($0.key & 0xFF)), $0.value) }
        guard !entries.isEmpty else { return [] }
        var boxes: [[Entry]] = [entries]
        func spread(_ box: [Entry]) -> (channel: Int, range: Int) {
            var low = SIMD3(255, 255, 255), high = SIMD3(0, 0, 0)
            for entry in box {
                low = pointwiseMin(low, entry.color)
                high = pointwiseMax(high, entry.color)
            }
            let range = high &- low
            let channel = range[0] >= range[1] && range[0] >= range[2] ? 0 : range[1] >= range[2] ? 1 : 2
            return (channel, range[channel])
        }
        while boxes.count < count {
            // The box whose colours lie furthest apart, weighed by how many pixels it holds, is split where its
            // average lies (a split at the median would keep a big background together with what stands out).
            var best: (index: Int, score: Double, channel: Int)?
            for (number, box) in boxes.enumerated() where box.count > 1 {
                let (channel, range) = spread(box)
                let weight = box.reduce(0) { $0 + $1.weight }
                let score = Double(range) * Double(weight).squareRoot()
                if range > 0, score > (best?.score ?? -1) { best = (number, score, channel) }
            }
            guard let best else { break }
            let sorted = boxes[best.index].sorted { $0.color[best.channel] < $1.color[best.channel] }
            let weight = sorted.reduce(0) { $0 + $1.weight }
            let average = Double(sorted.reduce(0) { $0 + $1.color[best.channel] * $1.weight }) / Double(max(1, weight))
            let cut = min(max(1, sorted.firstIndex { Double($0.color[best.channel]) > average } ?? 1), sorted.count - 1)
            boxes[best.index] = Array(sorted[..<cut])
            boxes.append(Array(sorted[cut...]))
        }
        return boxes.map { box -> (SIMD3<UInt8>, Int) in
            let weight = max(1, box.reduce(0) { $0 + $1.weight })
            let sum = box.reduce(SIMD3(0, 0, 0)) { $0 &+ $1.color &* $1.weight }
            return (SIMD3(UInt8(sum[0] / weight), UInt8(sum[1] / weight), UInt8(sum[2] / weight)), weight)
        }
        .sorted { $0.1 > $1.1 }
        .map(\.0)
    }

    /// The picture in at most 256 colours, which a PNG keeps in a quarter of the room, and how far its colours moved
    /// on average (0 to 255; 0 when it had no more than 256). Nil when it has see-through parts.
    static func paletted(_ image: CGImage) -> (image: CGImage, error: Double)? {
        let space = rgbSpace(of: image)
        guard let pixels = rgba(image, space: space) else { return nil }
        let total = pixels.count / 4
        var exact: [UInt32: UInt8] = [:]
        var tooMany = false
        for index in 0..<total {
            let at = index * 4
            if pixels[at + 3] != 255 { return nil }
            guard !tooMany else { continue }
            let key = UInt32(pixels[at]) << 16 | UInt32(pixels[at + 1]) << 8 | UInt32(pixels[at + 2])
            if exact[key] == nil {
                if exact.count == 256 { tooMany = true } else { exact[key] = UInt8(exact.count) }
            }
        }
        var colors: [SIMD3<UInt8>]
        var indices = [UInt8](repeating: 0, count: total)
        var error = 0
        if !tooMany {
            colors = Array(repeating: SIMD3(0, 0, 0), count: exact.count)
            for (key, number) in exact { colors[Int(number)] = SIMD3(UInt8(key >> 16), UInt8(key >> 8 & 0xFF), UInt8(key & 0xFF)) }
            var lastKey: UInt32 = .max
            var lastIndex: UInt8 = 0
            for index in 0..<total {
                let at = index * 4
                let key = UInt32(pixels[at]) << 16 | UInt32(pixels[at + 1]) << 8 | UInt32(pixels[at + 2])
                if key != lastKey {
                    lastKey = key
                    lastIndex = exact[key] ?? 0
                }
                indices[index] = lastIndex
            }
        } else {
            colors = palette(of: pixels, count: 256)
            guard !colors.isEmpty else { return nil }
            // Each nearby shade (6 bits a channel) looks its nearest colour up once.
            var nearest = [Int16](repeating: -1, count: 1 << 18)
            let table = colors.map { SIMD3<Int>(Int($0[0]), Int($0[1]), Int($0[2])) }
            for index in 0..<total {
                let at = index * 4
                let r = Int(pixels[at]), g = Int(pixels[at + 1]), b = Int(pixels[at + 2])
                let key = (r >> 2) << 12 | (g >> 2) << 6 | (b >> 2)
                var found = Int(nearest[key])
                if found < 0 {
                    var best = Int.max
                    for (number, color) in table.enumerated() {
                        let d = (color[0] - r) * (color[0] - r) + (color[1] - g) * (color[1] - g) + (color[2] - b) * (color[2] - b)
                        if d < best {
                            best = d
                            found = number
                        }
                    }
                    nearest[key] = Int16(found)
                }
                indices[index] = UInt8(found)
                let color = table[found]
                error += abs(color[0] - r) + abs(color[1] - g) + abs(color[2] - b)
            }
        }
        let bytes = colors.flatMap { [$0[0], $0[1], $0[2]] }
        guard let indexed = CGColorSpace(indexedBaseSpace: space, last: colors.count - 1, colorTable: bytes),
              let provider = CGDataProvider(data: Data(indices) as CFData),
              let made = CGImage(width: image.width, height: image.height, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: image.width,
                                 space: indexed, bitmapInfo: CGBitmapInfo(rawValue: 0), provider: provider, decode: nil,
                                 shouldInterpolate: false, intent: .defaultIntent) else { return nil }
        return (made, Double(error) / Double(max(1, total * 3)))
    }

    /// The main colours of the picture as hex codes ("#1E66F5"), the most used first.
    static func mainColors(_ input: URL, count: Int = 6) throws -> [String] {
        let image = try load(input, maxPixels: 400)
        guard let pixels = rgba(image, space: CGColorSpace(name: CGColorSpace.sRGB)) else { throw FileToolError.unreadable(input.lastPathComponent) }
        // More shades than wanted, then the most used ones that look different from each other.
        var colors: [SIMD3<UInt8>] = []
        for color in palette(of: pixels, count: count * 4) where colors.count < count {
            let near = colors.contains { kept in
                let d = SIMD3<Int>(Int(kept[0]) - Int(color[0]), Int(kept[1]) - Int(color[1]), Int(kept[2]) - Int(color[2]))
                return d[0] * d[0] + d[1] * d[1] + d[2] * d[2] < 28 * 28
            }
            if !near { colors.append(color) }
        }
        guard !colors.isEmpty else { throw FileToolError.noColors }
        return colors.map { String(format: "#%02X%02X%02X", $0[0], $0[1], $0[2]) }
    }

    // MARK: Smaller

    /// What a smaller copy is: the picture, its format and the quality to save it at.
    struct Squeeze {
        let image: CGImage
        let format: Format
        let quality: Double?
    }

    /// How to make it smaller: photos stay JPEG, HEIC or AVIF at a lower quality; screenshots and drawings (PNG
    /// with few colours, or ones that hardly change in 256) become a palette PNG and stay sharp; other opaque PNGs
    /// become JPEG; see-through ones stay PNG.
    static func squeeze(_ input: URL) throws -> Squeeze {
        let image = try load(input)
        switch Format.of(input) {
        case .heic: return Squeeze(image: image, format: .heic, quality: 0.6)
        case .avif: return Squeeze(image: image, format: .avif, quality: 0.6)
        case .png, .tiff:
            guard let small = paletted(image) else { return Squeeze(image: image, format: .png, quality: nil) }
            if small.error <= 1.5 { return Squeeze(image: small.image, format: .png, quality: nil) }
            return Squeeze(image: flattened(image), format: .jpeg, quality: 0.72)
        default: return Squeeze(image: flattened(image), format: .jpeg, quality: 0.72)
        }
    }

    /// The format a smaller copy is saved in (see `squeeze`).
    static func compressedFormat(for input: URL) -> Format {
        (try? squeeze(input).format) ?? .jpeg
    }

    /// A smaller copy without the hidden details (location, camera), saved where `output` says for its format.
    /// Throws `notSmaller` when it doesn't help.
    @discardableResult
    static func compress(_ input: URL, output: (Format) -> URL) throws -> (before: Int64, after: Int64, url: URL) {
        let plan = try squeeze(input)
        let url = output(plan.format)
        // Only the colour profile is carried over; it doesn't cost much and keeps the colours right.
        try write(plan.image, to: url, type: plan.format.type, quality: plan.quality)
        let before = FileTools.size(input), after = FileTools.size(url)
        guard after < before - before / 20 else {
            try? FileManager.default.removeItem(at: url)
            throw FileToolError.notSmaller
        }
        return (before, after, url)
    }

    /// "500kb", "1.5 MB", "800k": a file size to stay under, in bytes (1 KB = 1000 bytes, as Finder counts).
    static func byteLimit(_ text: String) -> Int64? {
        let folded = text.lowercased().replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)
        guard let match = folded.firstMatch(of: /^(\d+(?:\.\d+)?)\s*(kb|k|mb)$/), let value = Double(match.1), value > 0 else { return nil }
        let bytes = value * (match.2 == "mb" ? 1_000_000 : 1000)
        return bytes >= 5000 && bytes <= 500_000_000 ? Int64(bytes) : nil
    }

    private static func encoded(_ image: CGImage, as format: Format, quality: Double?) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, format.type.identifier as CFString, 1, nil) else { return nil }
        var options: [CFString: Any] = [:]
        if let quality { options[kCGImageDestinationLossyCompressionQuality] = quality }
        CGImageDestinationAddImage(destination, image, options as CFDictionary)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }

    /// The picture `scale` times its size (below 1: smaller), drawn smoothly.
    static func scaled(_ image: CGImage, by scale: Double) -> CGImage? {
        let width = max(1, Int((Double(image.width) * scale).rounded())), height = max(1, Int((Double(image.height) * scale).rounded()))
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: rgbSpace(of: image),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()
    }

    /// A copy no bigger than `limit` bytes: the quality lowered only as far as needed, then the picture made smaller
    /// when even that isn't enough. Location and camera details are left out.
    static func fit(_ input: URL, under limit: Int64, output: (Format) -> URL) throws -> (before: Int64, after: Int64, url: URL) {
        let before = FileTools.size(input)
        guard before > limit else { throw FileToolError.alreadyThatSmall }
        let plan = try squeeze(input)
        var image = plan.image
        var found: Data?
        for _ in 0..<8 {
            if plan.quality == nil {
                // PNG: only smaller pictures make a smaller file.
                guard let data = encoded(image, as: plan.format, quality: nil) else { break }
                if data.count <= limit {
                    found = data
                    break
                }
                guard let smaller = scaled(image, by: min(0.9, (Double(limit) / Double(data.count)).squareRoot() * 0.95)) else { break }
                // Few colours again after smoothing, when that stays true to it.
                if let small = paletted(smaller), small.error <= 1.5 { image = small.image } else { image = smaller }
                continue
            }
            // The best quality that fits, found by halving the range.
            var low = 0.25, high = 0.92
            var best: Data?
            if let top = encoded(image, as: plan.format, quality: high), top.count <= limit {
                best = top
            } else {
                for _ in 0..<7 {
                    let middle = (low + high) / 2
                    guard let data = encoded(image, as: plan.format, quality: middle) else { break }
                    if data.count <= limit {
                        best = data
                        low = middle
                    } else {
                        high = middle
                    }
                }
            }
            if let best {
                found = best
                break
            }
            guard let floor = encoded(image, as: plan.format, quality: 0.25),
                  let smaller = scaled(image, by: min(0.9, (Double(limit) / Double(floor.count)).squareRoot() * 0.95)) else { break }
            image = smaller
        }
        guard let found else { throw FileToolError.notSmaller }
        let url = output(plan.format)
        do { try found.write(to: url) } catch { throw FileToolError.cantWrite(url.lastPathComponent) }
        return (before, Int64(found.count), url)
    }

    // MARK: Joined

    enum Layout: Sendable {
        /// One under the other, as wide as the narrowest.
        case stacked
        /// Side by side, as tall as the shortest.
        case sideBySide
    }

    /// The pictures joined into one, in the order given. None is made bigger: the others are made as wide (or tall)
    /// as the narrowest (shortest). PNG when any of them is (screenshots stay sharp), otherwise JPEG.
    static func join(_ inputs: [URL], _ layout: Layout, output: (Format) -> URL) throws -> URL {
        let images = try inputs.map { try load($0, maxPixels: 8000) }
        guard images.count >= 2 else { throw FileToolError.unreadable(inputs.first?.lastPathComponent ?? "") }
        let side = layout == .stacked ? images.map(\.width).min()! : images.map(\.height).min()!
        let sizes = images.map { image -> CGSize in
            layout == .stacked
                ? CGSize(width: side, height: Int((Double(image.height) * Double(side) / Double(image.width)).rounded()))
                : CGSize(width: Int((Double(image.width) * Double(side) / Double(image.height)).rounded()), height: side)
        }
        let width = layout == .stacked ? side : Int(sizes.reduce(0) { $0 + $1.width })
        let height = layout == .stacked ? Int(sizes.reduce(0) { $0 + $1.height }) : side
        let space = rgbSpace(of: images[0])
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { throw FileToolError.cantWrite("") }
        context.interpolationQuality = .high
        let format: Format = inputs.contains { [.png, .tiff].contains(Format.of($0)) } ? .png : .jpeg
        if format == .jpeg {
            context.setFillColor(CGColor(gray: 1, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
        // Drawn from the top (or the left), in order.
        var x = 0.0, y = Double(height)
        for (image, size) in zip(images, sizes) {
            if layout == .stacked {
                y -= size.height
                context.draw(image, in: CGRect(x: 0, y: y, width: size.width, height: size.height))
            } else {
                context.draw(image, in: CGRect(x: x, y: 0, width: size.width, height: size.height))
                x += size.width
            }
        }
        guard let joined = context.makeImage() else { throw FileToolError.cantWrite("") }
        let url = output(format)
        if format == .png, let small = paletted(joined), small.error <= 1.5 {
            try write(small.image, to: url, type: .png)
        } else {
            try write(joined, to: url, type: format.type, quality: format == .jpeg ? 0.9 : nil)
        }
        return url
    }

    // MARK: Faces, watermark

    /// The format a changed copy keeps: its own when this Mac can save it, else PNG.
    static func ownFormat(_ input: URL) -> Format {
        Format.of(input).flatMap { $0.isWritable ? $0 : nil } ?? .png
    }

    /// The extension a changed copy needs: the original's while its format is kept, else the new one's (a GIF or BMP
    /// comes back as a PNG and must be named so).
    static func ownExtension(_ input: URL) -> String {
        let format = ownFormat(input)
        return Format.of(input) == format ? input.pathExtension : format.fileExtension
    }

    private static func save(_ image: CGImage, like input: URL, to output: URL) throws {
        let format = ownFormat(input)
        try write(format.keepsTransparency ? image : flattened(image), to: output, type: format.type,
                  quality: format == .jpeg ? 0.92 : format == .heic || format == .avif ? 0.85 : nil)
    }

    /// Every face in the picture turned into big blocks (which, unlike a blur, can't be sharpened back). Location
    /// and camera details are left out. Returns how many faces there were; throws `noFaces` when there's none.
    @discardableResult
    /// What the QR codes and barcodes in the picture hold, top one first.
    static func readCodes(_ input: URL) throws -> [String] {
        let image = try load(input)
        let request = VNDetectBarcodesRequest()
        try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
        let found = (request.results ?? []).sorted { $0.boundingBox.maxY > $1.boundingBox.maxY }.compactMap(\.payloadStringValue)
        var seen = Set<String>()
        return found.filter { seen.insert($0).inserted }
    }

    static func hideFaces(_ input: URL, output: URL) throws -> Int {
        let image = try load(input)
        let request = VNDetectFaceRectanglesRequest()
        try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
        let faces = (request.results ?? []).map { face -> CGRect in
            let box = face.boundingBox
            let rect = CGRect(x: box.minX * Double(image.width), y: box.minY * Double(image.height),
                              width: box.width * Double(image.width), height: box.height * Double(image.height))
            // A little more than the face: hair, ears and chin too.
            return rect.insetBy(dx: -rect.width * 0.2, dy: -rect.height * 0.25).integral
                .intersection(CGRect(x: 0, y: 0, width: image.width, height: image.height))
        }
        guard !faces.isEmpty else { throw FileToolError.noFaces }
        let space = rgbSpace(of: image)
        guard let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { throw FileToolError.cantWrite(output.lastPathComponent) }
        let whole = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        context.draw(image, in: whole)
        for face in faces where face.width >= 2 && face.height >= 2 {
            // Cropping counts rows from the top; Vision and drawing from the bottom.
            let top = CGRect(x: face.minX, y: Double(image.height) - face.maxY, width: face.width, height: face.height)
            guard let part = image.cropping(to: top) else { continue }
            let blocks = 9.0
            let block = max(4, face.width / blocks)
            let tinyWidth = max(1, Int((face.width / block).rounded())), tinyHeight = max(1, Int((face.height / block).rounded()))
            guard let tiny = CGContext(data: nil, width: tinyWidth, height: tinyHeight, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                       bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { continue }
            tiny.interpolationQuality = .medium
            tiny.draw(part, in: CGRect(x: 0, y: 0, width: tinyWidth, height: tinyHeight))
            guard let small = tiny.makeImage() else { continue }
            context.saveGState()
            context.interpolationQuality = .none
            context.draw(small, in: face)
            context.restoreGState()
        }
        guard let hidden = context.makeImage() else { throw FileToolError.cantWrite(output.lastPathComponent) }
        try save(hidden, like: input, to: output)
        return faces.count
    }

    /// `text` written faintly across the whole picture, again and again on a slant, so it can't simply be cut off.
    static func watermark(_ input: URL, text: String, output: URL) throws {
        let image = try load(input)
        let width = Double(image.width), height = Double(image.height)
        guard let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: rgbSpace(of: image), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            throw FileToolError.cantWrite(output.lastPathComponent)
        }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let size = max(14, min(width, height) / 16)
        let font = NSFont.systemFont(ofSize: size, weight: .semibold)
        let words = NSAttributedString(string: text, attributes: [
            .font: font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 1, alpha: 0.32),
            NSAttributedString.Key(kCTStrokeColorAttributeName as String): CGColor(gray: 0, alpha: 0.22),
            NSAttributedString.Key(kCTStrokeWidthAttributeName as String): -2.5,
        ])
        let line = CTLineCreateWithAttributedString(words)
        let length = CTLineGetTypographicBounds(line, nil, nil, nil)
        // Turned a little, then rows of it over an area big enough to cover every corner.
        context.translateBy(x: width / 2, y: height / 2)
        context.rotate(by: .pi / 7)
        let reach = (width * width + height * height).squareRoot() / 2 + length
        let across = length + size * 2.5, down = size * 3.6
        var row = 0
        var y = -reach
        while y < reach {
            var x = -reach + (row.isMultiple(of: 2) ? 0 : across / 2)
            while x < reach {
                context.textPosition = CGPoint(x: x, y: y)
                CTLineDraw(line, context)
                x += across
            }
            y += down
            row += 1
        }
        guard let marked = context.makeImage() else { throw FileToolError.cantWrite(output.lastPathComponent) }
        try save(marked, like: input, to: output)
    }
}
