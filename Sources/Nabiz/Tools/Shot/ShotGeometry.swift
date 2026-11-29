// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit

/// The shape the area picker keeps while dragging: free, a ratio, or a fixed size in pixels.
enum ShotShape: Equatable, Sendable {
    case free
    case ratio(CGFloat, CGFloat)
    case pixels(Int, Int)

    var label: String {
        switch self {
        case .free: L("Serbest", "Free")
        case let .ratio(w, h): "\(Int(w)):\(Int(h))"
        case let .pixels(w, h): "\(w)×\(h)"
        }
    }

    /// The choices in the picker, with the size set in Settings last.
    static func presets(custom: String) -> [ShotShape] {
        var list: [ShotShape] = [.free, .ratio(1, 1), .ratio(4, 3), .ratio(16, 9), .ratio(9, 16),
                                 .pixels(1280, 720), .pixels(1920, 1080), .pixels(1080, 1080)]
        if let own = parse(custom), !list.contains(own) { list.append(own) }
        return list
    }

    /// "1600x900", "1600 × 900" or "1600*900" in pixels; nil for anything else.
    static func parse(_ text: String) -> ShotShape? {
        let parts = text.lowercased().split(whereSeparator: { "x×* ".contains($0) }).compactMap { Int($0) }
        guard parts.count == 2, (16...16_384).contains(parts[0]), (16...16_384).contains(parts[1]) else { return nil }
        return .pixels(parts[0], parts[1])
    }
}

/// A picked area to take again later: which display, and where on it (points, top-left).
struct ShotArea: Codable, Equatable {
    var display: UInt32
    var rect: CGRect

    private static let key = "shot.lastArea"

    @MainActor static var last: ShotArea? {
        get { UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(ShotArea.self, from: $0) } }
        set { UserDefaults.standard.set(newValue.flatMap { try? JSONEncoder().encode($0) }, forKey: key) }
    }

    @MainActor static func displayID(_ screen: NSScreen) -> UInt32? {
        screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
    }
}

/// The picker's geometry, free of any window so it can be tested: dragging, resizing and nudging a box.
enum ShotGeometry {
    /// The box a drag makes from `anchor` to the pointer in `shape`; `fromCentre` grows it around the anchor.
    /// A ratio shrinks to fit on the screen rather than being cut; a fixed size is slid back onto it.
    static func rect(anchor a: CGPoint, pointer p: CGPoint, shape: ShotShape, scale: CGFloat, fromCentre: Bool, in bounds: CGRect) -> CGRect {
        var dx = p.x - a.x, dy = p.y - a.y
        switch shape {
        case .free:
            break
        case let .ratio(w, h):
            let ratio = w / max(h, 1)
            let roomX = fromCentre ? min(a.x - bounds.minX, bounds.maxX - a.x) : (dx < 0 ? a.x - bounds.minX : bounds.maxX - a.x)
            let roomY = fromCentre ? min(a.y - bounds.minY, bounds.maxY - a.y) : (dy < 0 ? a.y - bounds.minY : bounds.maxY - a.y)
            var width = max(abs(dx), abs(dy) * ratio)
            var height = width / ratio
            if width > roomX { width = max(roomX, 0); height = width / ratio }
            if height > roomY { height = max(roomY, 0); width = height * ratio }
            dx = dx < 0 ? -width : width
            dy = dy < 0 ? -height : height
        case let .pixels(w, h):
            let size = CGSize(width: min(CGFloat(w) / max(scale, 1), bounds.width), height: min(CGFloat(h) / max(scale, 1), bounds.height))
            var origin = fromCentre ? CGPoint(x: a.x - size.width / 2, y: a.y - size.height / 2)
                : CGPoint(x: dx < 0 ? a.x - size.width : a.x, y: dy < 0 ? a.y - size.height : a.y)
            origin.x = min(max(origin.x, bounds.minX), bounds.maxX - size.width)
            origin.y = min(max(origin.y, bounds.minY), bounds.maxY - size.height)
            return CGRect(origin: origin, size: size)
        }
        let end = CGPoint(x: a.x + dx, y: a.y + dy)
        let start = fromCentre ? CGPoint(x: a.x - dx, y: a.y - dy) : a
        return CGRect(from: start, to: end).intersection(bounds)
    }

    /// The eight handles: corners top-left, top-right, bottom-left, bottom-right, then top, bottom, left, right.
    static func handles(_ r: CGRect) -> [CGPoint] {
        [CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.maxX, y: r.minY), CGPoint(x: r.minX, y: r.maxY), CGPoint(x: r.maxX, y: r.maxY),
         CGPoint(x: r.midX, y: r.minY), CGPoint(x: r.midX, y: r.maxY), CGPoint(x: r.minX, y: r.midY), CGPoint(x: r.maxX, y: r.midY)]
    }

    /// `rect` with handle `index` dragged to `p`. A ratio is kept (corners pull from the opposite corner, edges
    /// grow around the middle); a fixed size doesn't resize at all.
    static func resize(_ rect: CGRect, handle index: Int, to p: CGPoint, shape: ShotShape, scale: CGFloat, in bounds: CGRect) -> CGRect {
        let q = CGPoint(x: min(max(p.x, bounds.minX), bounds.maxX), y: min(max(p.y, bounds.minY), bounds.maxY))
        switch shape {
        case .pixels:
            return rect
        case let .ratio(w, h) where index < 4:
            let fixed = handles(rect)[3 - index]
            return self.rect(anchor: fixed, pointer: q, shape: .ratio(w, h), scale: scale, fromCentre: false, in: bounds)
        case let .ratio(w, h):
            let ratio = w / max(h, 1)
            var next = rect
            if index < 6 {
                let height = index == 4 ? rect.maxY - q.y : q.y - rect.minY
                next = CGRect(x: rect.midX - abs(height) * ratio / 2, y: index == 4 ? min(q.y, rect.maxY) : rect.minY,
                              width: abs(height) * ratio, height: abs(height))
            } else {
                let width = index == 6 ? rect.maxX - q.x : q.x - rect.minX
                next = CGRect(x: index == 6 ? min(q.x, rect.maxX) : rect.minX, y: rect.midY - abs(width) / ratio / 2,
                              width: abs(width), height: abs(width) / ratio)
            }
            return bounds.contains(next) ? next : rect
        case .free:
            var minX = rect.minX, minY = rect.minY, maxX = rect.maxX, maxY = rect.maxY
            switch index {
            case 0: minX = q.x; minY = q.y
            case 1: maxX = q.x; minY = q.y
            case 2: minX = q.x; maxY = q.y
            case 3: maxX = q.x; maxY = q.y
            case 4: minY = q.y
            case 5: maxY = q.y
            case 6: minX = q.x
            default: maxX = q.x
            }
            return CGRect(from: CGPoint(x: minX, y: minY), to: CGPoint(x: maxX, y: maxY))
        }
    }

    /// Moves the box by `delta` (arrow keys, a drag inside it), kept on the screen.
    static func move(_ rect: CGRect, by delta: CGVector, in bounds: CGRect) -> CGRect {
        var next = rect.offsetBy(dx: delta.dx, dy: delta.dy)
        next.origin.x = min(max(next.minX, bounds.minX), bounds.maxX - next.width)
        next.origin.y = min(max(next.minY, bounds.minY), bounds.maxY - next.height)
        return next
    }

    /// ⌥-arrows: grows or shrinks the right and bottom edges, never below a pixel or past the screen.
    static func grow(_ rect: CGRect, by delta: CGVector, pixel: CGFloat, in bounds: CGRect) -> CGRect {
        let width = min(max(rect.width + delta.dx, pixel), bounds.maxX - rect.minX)
        let height = min(max(rect.height + delta.dy, pixel), bounds.maxY - rect.minY)
        return CGRect(x: rect.minX, y: rect.minY, width: width, height: height)
    }

    /// The same box in another shape, kept where it starts (a chip picked while adjusting).
    static func reshape(_ rect: CGRect, to shape: ShotShape, scale: CGFloat, in bounds: CGRect) -> CGRect {
        guard shape != .free else { return rect }
        return self.rect(anchor: rect.origin, pointer: CGPoint(x: rect.maxX, y: rect.maxY), shape: shape, scale: scale, fromCentre: false, in: bounds)
    }

    /// How opaque a pixel must be to count as the window rather than its shadow (which stays well under it).
    private nonisolated static let solid: UInt8 = 240

    /// A window shot taken with room around it, cut to the window and every bit of its shadow, with the window in
    /// the middle: macOS drops the shadow lower than it rises, so empty room is added above (and on a thinner side)
    /// until each side has the same space as the one opposite. Nil when there is nothing to change or to see.
    nonisolated static func trimmed(_ image: CGImage) -> CGImage? {
        let width = image.width, height = image.height
        // Only the alpha (each pixel's fourth byte) is read; the first row in memory is the picture's top row.
        guard width > 0, height > 0, let space = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let base = ctx.data else { return nil }
        let bytes = base.bindMemory(to: UInt8.self, capacity: ctx.bytesPerRow * height)
        var seen = PixelBox(), window = PixelBox()
        for y in 0..<height {
            let row = bytes + y * ctx.bytesPerRow + 3
            guard let first = (0..<width).first(where: { row[$0 * 4] != 0 }) else { continue }
            let last = (first..<width).last(where: { row[$0 * 4] != 0 }) ?? first
            seen.add(first, last, y)
            if let start = (first...last).first(where: { row[$0 * 4] >= solid }) {
                window.add(start, (start...last).last(where: { row[$0 * 4] >= solid }) ?? start, y)
            }
        }
        guard let visible = seen.rect, let cut = image.cropping(to: visible) else { return nil }
        let full = visible.size == CGSize(width: width, height: height)
        guard let inner = window.rect else { return full ? nil : cut }
        let layout = centred(visible: visible, window: inner)
        guard layout.size != visible.size else { return full ? nil : cut }
        // The cut drawn onto the larger canvas, in the picture's own colours; flipped, as drawing starts at the bottom.
        let canvasSpace = cut.colorSpace ?? space
        guard let canvas = CGContext(data: nil, width: Int(layout.size.width), height: Int(layout.size.height), bitsPerComponent: 8,
                                     bytesPerRow: 0, space: canvasSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
                ?? CGContext(data: nil, width: Int(layout.size.width), height: Int(layout.size.height), bitsPerComponent: 8,
                             bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return cut }
        canvas.draw(cut, in: CGRect(x: layout.origin.x, y: layout.size.height - layout.origin.y - visible.height,
                                    width: visible.width, height: visible.height))
        return canvas.makeImage() ?? cut
    }

    /// The evened-out canvas for a cut (`visible`) holding a window (`window`), both in pixels from the top left: each
    /// side gets the larger of its own and the opposite margin. `origin` is where the cut's top left goes.
    nonisolated static func centred(visible: CGRect, window: CGRect) -> (size: CGSize, origin: CGPoint) {
        let left = window.minX - visible.minX, right = visible.maxX - window.maxX
        let top = window.minY - visible.minY, bottom = visible.maxY - window.maxY
        let across = max(left, right), down = max(top, bottom)
        return (CGSize(width: window.width + 2 * across, height: window.height + 2 * down),
                CGPoint(x: across - left, y: down - top))
    }
}

/// The smallest box around the pixels added to it, row by row.
private struct PixelBox {
    private var minX = Int.max, minY = Int.max, maxX = -1, maxY = -1

    mutating func add(_ first: Int, _ last: Int, _ y: Int) {
        minX = min(minX, first)
        maxX = max(maxX, last)
        minY = min(minY, y)
        maxY = max(maxY, y)
    }

    var rect: CGRect? {
        maxX >= minX && maxY >= minY ? CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1) : nil
    }
}
