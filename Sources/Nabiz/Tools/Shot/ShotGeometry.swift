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

    /// The picture without its fully see-through edges: a window shot with room around it for the shadow keeps the
    /// window and every bit of shadow, and nothing else. Nil when there is nothing to cut or nothing visible.
    nonisolated static func trimmed(_ image: CGImage) -> CGImage? {
        let width = image.width, height = image.height
        // Only the alpha (each pixel's fourth byte) is read; the first row in memory is the picture's top row.
        guard width > 0, height > 0, let space = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let base = ctx.data else { return nil }
        let bytes = base.bindMemory(to: UInt8.self, capacity: ctx.bytesPerRow * height)
        var minX = width, minY = height, maxX = -1, maxY = -1
        for y in 0..<height {
            let row = bytes + y * ctx.bytesPerRow + 3
            guard let first = (0..<width).first(where: { row[$0 * 4] != 0 }) else { continue }
            let last = (first..<width).last(where: { row[$0 * 4] != 0 }) ?? first
            minX = min(minX, first)
            maxX = max(maxX, last)
            if minY == height { minY = y }
            maxY = y
        }
        guard maxX >= minX, maxY >= minY else { return nil }
        let box = CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
        guard box.size != CGSize(width: width, height: height) else { return nil }
        return image.cropping(to: box)
    }
}
