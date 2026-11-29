// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import CoreGraphics

/// A frame shrunk sideways to a few dozen columns of grey, full height, for finding how far a page scrolled.
struct GrayFrame: Sendable, Equatable {
    let width: Int
    let height: Int
    /// Row by row from the top, one byte per pixel.
    let pixels: [UInt8]

    /// `image` squeezed to `columns` wide (rows stay one per pixel, so the offset found is exact).
    init?(_ image: CGImage, columns: Int = 96) {
        let width = max(min(columns, image.width), 1), height = image.height
        var data = [UInt8](repeating: 0, count: width * height)
        let drawn = data.withUnsafeMutableBytes { buffer -> Bool in
            guard let ctx = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            ctx.interpolationQuality = .medium
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return nil }
        self.init(width: width, height: height, pixels: data)
    }

    init(width: Int, height: Int, pixels: [UInt8]) {
        self.width = width
        self.height = height
        self.pixels = pixels
    }
}

/// Joins the frames of a scrolling capture: finds how far the page moved between two frames by sliding one over
/// the other and comparing rows, so only the new part of each frame is added.
enum ShotStitch {
    /// How many rows `next` moved up compared with `previous`: 0 when nothing moved, nil when the two don't overlap
    /// (scrolled too far, or the content changed). At least `minOverlap` of the frame must match.
    static func offset(_ previous: GrayFrame, _ next: GrayFrame, minOverlap: Double = 0.15, tolerance: Double = 8) -> Int? {
        guard previous.width == next.width, previous.height == next.height, next.height > 8 else { return nil }
        let w = next.width, h = next.height
        // Only rows with something on them decide; blank rows match anywhere and would pick a wrong offset.
        var rows: [Int] = []
        for y in 0..<h {
            let line = next.pixels[(y * w)..<((y + 1) * w)]
            guard let low = line.min(), let high = line.max() else { continue }
            if Int(high) - Int(low) > 24 { rows.append(y) }
        }
        if rows.count < 4 { rows = Array(0..<h) }
        let step = max(1, rows.count / 240)
        let sample = stride(from: 0, to: rows.count, by: step).map { rows[$0] }

        func difference(_ d: Int, limit: Double) -> Double {
            var total = 0, count = 0
            let cap = Int(limit * Double(sample.count * w))
            for y in sample where y + d < h {
                let a = (y + d) * w, b = y * w
                for x in 0..<w { total += abs(Int(previous.pixels[a + x]) - Int(next.pixels[b + x])) }
                count += w
                if total > cap { return .infinity }
            }
            return count == 0 ? .infinity : Double(total) / Double(count)
        }

        if difference(0, limit: 255) < tolerance / 4 { return 0 }
        let most = h - max(Int(Double(h) * minOverlap), 4)
        var best: (d: Int, score: Double)?
        for d in 1...max(most, 1) {
            let score = difference(d, limit: best?.score ?? tolerance)
            if score < (best?.score ?? tolerance) { best = (d, score) }
        }
        return best?.d
    }

    /// The pieces one under the other, all as wide as the first.
    static func join(_ pieces: [CGImage]) -> CGImage? {
        guard let first = pieces.first else { return nil }
        let width = first.width, height = pieces.reduce(0) { $0 + $1.height }
        guard let space = first.colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        var top = 0
        for piece in pieces {
            ctx.draw(piece, in: CGRect(x: 0, y: height - top - piece.height, width: piece.width, height: piece.height))
            top += piece.height
        }
        return ctx.makeImage()
    }
}
