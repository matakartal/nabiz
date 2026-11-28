// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import ApplicationServices

/// Moves the front window: halves, quarters, thirds, maximize, center, another display; or arranges several windows
/// at once. Needs Accessibility permission.
enum WindowAction: String, CaseIterable, Identifiable {
    case leftHalf, rightHalf, topHalf, bottomHalf
    case topLeft, topRight, bottomLeft, bottomRight
    case leftThird, centerThird, rightThird, leftTwoThirds, rightTwoThirds
    case maximize, almostMaximize, center, larger, smaller, restore
    case nextDisplay, previousDisplay
    case tileTwo, tileThree, tileFour, tileAll

    var id: String { rawValue }

    var title: String {
        switch self {
        case .leftHalf: L("Sol yarı", "Left half")
        case .rightHalf: L("Sağ yarı", "Right half")
        case .topHalf: L("Üst yarı", "Top half")
        case .bottomHalf: L("Alt yarı", "Bottom half")
        case .topLeft: L("Sol üst çeyrek", "Top left quarter")
        case .topRight: L("Sağ üst çeyrek", "Top right quarter")
        case .bottomLeft: L("Sol alt çeyrek", "Bottom left quarter")
        case .bottomRight: L("Sağ alt çeyrek", "Bottom right quarter")
        case .leftThird: L("Sol üçte bir", "Left third")
        case .centerThird: L("Orta üçte bir", "Center third")
        case .rightThird: L("Sağ üçte bir", "Right third")
        case .leftTwoThirds: L("Sol üçte iki", "Left two thirds")
        case .rightTwoThirds: L("Sağ üçte iki", "Right two thirds")
        case .maximize: L("Ekranı kapla", "Maximize")
        case .almostMaximize: L("Neredeyse kapla", "Almost maximize")
        case .center: L("Ortala", "Center")
        case .larger: L("Büyüt", "Larger")
        case .smaller: L("Küçült", "Smaller")
        case .restore: L("Eski yerine döndür", "Back to where it was")
        case .nextDisplay: L("Sonraki ekrana taşı", "Move to next display")
        case .previousDisplay: L("Önceki ekrana taşı", "Move to previous display")
        case .tileTwo: L("İki pencere yan yana", "Two windows side by side")
        case .tileThree: L("Üç pencereyi diz", "Arrange three windows")
        case .tileFour: L("Dört pencereyi dörde böl", "Four windows in quarters")
        case .tileAll: L("Bütün pencereleri diz", "Arrange all windows")
        }
    }

    var symbol: String {
        switch self {
        case .leftHalf: "rectangle.lefthalf.filled"
        case .rightHalf: "rectangle.righthalf.filled"
        case .topHalf: "rectangle.tophalf.filled"
        case .bottomHalf: "rectangle.bottomhalf.filled"
        case .topLeft: "rectangle.inset.topleft.filled"
        case .topRight: "rectangle.inset.topright.filled"
        case .bottomLeft: "rectangle.inset.bottomleft.filled"
        case .bottomRight: "rectangle.inset.bottomright.filled"
        case .maximize: "rectangle.fill"
        case .almostMaximize: "rectangle.inset.filled"
        case .center, .centerThird: "rectangle.center.inset.filled"
        case .leftThird: "rectangle.leftthird.inset.filled"
        case .rightThird: "rectangle.rightthird.inset.filled"
        case .leftTwoThirds: "rectangle.lefthalf.inset.filled"
        case .rightTwoThirds: "rectangle.righthalf.inset.filled"
        case .larger: "arrow.up.left.and.arrow.down.right"
        case .smaller: "arrow.down.right.and.arrow.up.left"
        case .restore: "arrow.uturn.backward"
        case .nextDisplay: "rectangle.righthalf.inset.filled.arrow.right"
        case .previousDisplay: "rectangle.lefthalf.inset.filled.arrow.left"
        case .tileTwo: "rectangle.split.2x1"
        case .tileThree: "rectangle.split.3x1"
        case .tileFour: "rectangle.split.2x2"
        case .tileAll: "rectangle.split.3x3"
        }
    }

    /// Its keys, when window shortcuts are on (HotKey registers these).
    var shortcut: String? {
        switch self {
        case .leftHalf: "⌃⌥←"
        case .rightHalf: "⌃⌥→"
        case .topHalf: "⌃⌥↑"
        case .bottomHalf: "⌃⌥↓"
        case .topLeft: "⌃⌥1"
        case .topRight: "⌃⌥2"
        case .bottomLeft: "⌃⌥3"
        case .bottomRight: "⌃⌥4"
        case .maximize: "⌃⌥↩"
        case .center: "⌃⌥C"
        case .restore: "⌃⌥⌫"
        case .nextDisplay: "⌃⌥⌘→"
        case .previousDisplay: "⌃⌥⌘←"
        case .tileAll: "⌃⌥G"
        default: nil
        }
    }

    /// Words it answers to in the launcher, in both languages.
    var keywords: String {
        let words = switch self {
        case .leftHalf: "sol left yarı half böl split snap"
        case .rightHalf: "sağ right yarı half böl split snap"
        case .topHalf: "üst top yarı half"
        case .bottomHalf: "alt bottom yarı half"
        case .topLeft, .topRight, .bottomLeft, .bottomRight: "çeyrek quarter köşe corner 4lü dörtlü"
        case .leftThird, .centerThird, .rightThird: "üçte bir third 3lü"
        case .leftTwoThirds, .rightTwoThirds: "üçte iki two thirds"
        case .maximize: "tam büyüt maximize full ekran"
        case .almostMaximize: "neredeyse almost maximize"
        case .center: "orta ortala center centre"
        case .larger: "büyüt larger bigger grow"
        case .smaller: "küçült smaller shrink"
        case .restore: "geri al eski önceki undo restore"
        case .nextDisplay, .previousDisplay: "ekran display monitör monitor taşı move"
        case .tileTwo: "iki 2 yan yana side by side böl split diz tile"
        case .tileThree: "üç 3 diz tile böl split"
        case .tileFour: "dört 4 4lü dörtlü çeyrek quarters böl split diz tile ızgara grid"
        case .tileAll: "bütün hepsi tümü all diz arrange tile ızgara grid böl split"
        }
        return words + " pencere window"
    }

    /// How many windows it arranges; nil for the ones that move only the window in front.
    var tiles: Int? {
        switch self {
        case .tileTwo: 2
        case .tileThree: 3
        case .tileFour: 4
        case .tileAll: Int.max
        default: nil
        }
    }

    /// Where it puts the window, as shares of the usable screen from the top left; nil when that depends on the window.
    var unit: CGRect? {
        let third: CGFloat = 1 / 3
        return switch self {
        case .leftHalf: CGRect(x: 0, y: 0, width: 0.5, height: 1)
        case .rightHalf: CGRect(x: 0.5, y: 0, width: 0.5, height: 1)
        case .topHalf: CGRect(x: 0, y: 0, width: 1, height: 0.5)
        case .bottomHalf: CGRect(x: 0, y: 0.5, width: 1, height: 0.5)
        case .topLeft: CGRect(x: 0, y: 0, width: 0.5, height: 0.5)
        case .topRight: CGRect(x: 0.5, y: 0, width: 0.5, height: 0.5)
        case .bottomLeft: CGRect(x: 0, y: 0.5, width: 0.5, height: 0.5)
        case .bottomRight: CGRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5)
        case .leftThird: CGRect(x: 0, y: 0, width: third, height: 1)
        case .centerThird: CGRect(x: third, y: 0, width: third, height: 1)
        case .rightThird: CGRect(x: 1 - third, y: 0, width: third, height: 1)
        case .leftTwoThirds: CGRect(x: 0, y: 0, width: 1 - third, height: 1)
        case .rightTwoThirds: CGRect(x: third, y: 0, width: 1 - third, height: 1)
        case .maximize: CGRect(x: 0, y: 0, width: 1, height: 1)
        case .almostMaximize: CGRect(x: 0.05, y: 0.05, width: 0.9, height: 0.9)
        default: nil
        }
    }

    /// Runs it on the window in front. From its shortcut (`byKey`) it goes on from where the window already is: an
    /// arrow across a half makes a quarter, the same arrow again changes the width, ⌃⌥↩ again undoes full screen.
    @MainActor
    func run(byKey: Bool = false) {
        guard Paster.isTrusted else {
            Paster.requestTrust()
            return
        }
        if let tiles {
            WindowMover.tile(upTo: tiles)
            return
        }
        guard let window = WindowMover.frontWindow(), let current = WindowMover.frame(of: window),
              let screen = WindowMover.screen(of: current) else {
            NSSound.beep()
            return
        }
        let gap = WindowMover.gap, visible = screen.visibleFrame, frame = WindowMover.flip(current)
        let known = WindowMover.unit(of: window, at: current, in: visible)
        switch self {
        case .restore:
            if !WindowMover.restore(window) { NSSound.beep() }
        case .maximize where byKey && known == Self.maximize.unit:
            if !WindowMover.restore(window) { NSSound.beep() }
        case .nextDisplay, .previousDisplay:
            let screens = NSScreen.screens.sorted { ($0.frame.minX, $0.frame.minY) < ($1.frame.minX, $1.frame.minY) }
            guard screens.count > 1, let index = screens.firstIndex(of: screen) else {
                NSSound.beep()
                return
            }
            let other = screens[(index + (self == .nextDisplay ? 1 : screens.count - 1)) % screens.count].visibleFrame
            // A window in a layout keeps it on the other screen; any other keeps its size, centred.
            let target = known.map { Self.frame($0, in: other, gap: gap) } ?? self.target(for: frame.size, in: other)
            WindowMover.move(window, from: current, to: target, unit: known)
        case .larger, .smaller:
            let target = Self.resized(frame, in: visible, by: self == .larger ? 0.05 : -0.05, slack: gap + 8)
            WindowMover.move(window, from: current, to: target, unit: nil)
        default:
            let unit = byKey ? Self.step(self, from: known) : self.unit
            let target = unit.map { Self.frame($0, in: visible, gap: gap) } ?? self.target(for: frame.size, in: visible)
            WindowMover.move(window, from: current, to: target, unit: unit)
        }
    }

    /// Where the window goes on a screen whose usable area (AppKit coordinates) is `v`. The ones that depend on the
    /// window keep its size, centred and no bigger than the screen.
    func target(for size: CGSize, in v: CGRect, gap: CGFloat = 0) -> CGRect {
        if let unit { return Self.frame(unit, in: v, gap: gap) }
        let width = min(size.width, v.width), height = min(size.height, v.height)
        return CGRect(x: (v.midX - width / 2).rounded(), y: (v.midY - height / 2).rounded(), width: width, height: height)
    }

    // MARK: Geometry: shares of the screen from its top left, frames in AppKit coordinates

    /// A share of the usable area `v` as a frame on whole points, `gap` points in from the screen's edges and half
    /// that from a neighbour, so two windows side by side are `gap` apart.
    static func frame(_ u: CGRect, in v: CGRect, gap: CGFloat = 0) -> CGRect {
        func inset(_ edge: CGFloat, outer: CGFloat) -> CGFloat { abs(edge - outer) < 0.001 ? gap : gap / 2 }
        let left = (v.minX + v.width * u.minX + inset(u.minX, outer: 0)).rounded()
        let right = (v.minX + v.width * u.maxX - inset(u.maxX, outer: 1)).rounded()
        let top = (v.maxY - v.height * u.minY - inset(u.minY, outer: 0)).rounded()
        let bottom = (v.maxY - v.height * u.maxY + inset(u.maxY, outer: 1)).rounded()
        return CGRect(x: left, y: bottom, width: max(right - left, 1), height: max(top - bottom, 1))
    }

    /// Where a frame sits as a share of the usable area `v`. An edge within `slack` points of a sixth of the screen,
    /// where every half, quarter and third has its edges, is put on it: apps that size in steps (Terminal) land short.
    static func unit(of frame: CGRect, in v: CGRect, slack: CGFloat) -> CGRect {
        func onSixth(_ share: CGFloat, _ length: CGFloat) -> CGFloat {
            let sixth = (share * 6).rounded() / 6
            return abs(sixth - share) * length <= slack ? sixth : share
        }
        let left = onSixth((frame.minX - v.minX) / v.width, v.width), right = onSixth((frame.maxX - v.minX) / v.width, v.width)
        let top = onSixth((v.maxY - frame.maxY) / v.height, v.height), bottom = onSixth((v.maxY - frame.minY) / v.height, v.height)
        return CGRect(x: left, y: top, width: right - left, height: bottom - top)
    }

    /// True when every edge is on a sixth of the screen, as with a half, a quarter or a third.
    static func onGrid(_ u: CGRect) -> Bool {
        u.width > 0 && u.height > 0 && [u.minX, u.minY, u.maxX, u.maxY].allSatisfy { abs(($0 * 6).rounded() - $0 * 6) < 0.001 }
    }

    /// What an arrow shortcut does to a window already at `current` (nil: in no layout). The arrow across a half takes
    /// the quarter on that side (left half, then ↑: top left); a quarter steps to the one beside it, or becomes the
    /// half on that side when it is already there; and the side the window already fills goes ½ → ⅔ → ⅓.
    static func step(_ action: WindowAction, from current: CGRect?) -> CGRect? {
        guard let plain = action.unit else { return nil }
        guard let u = current, [.leftHalf, .rightHalf, .topHalf, .bottomHalf].contains(action) else { return plain }
        let near = { (a: CGFloat, b: CGFloat) in abs(a - b) < 0.02 }
        let sizes: [CGFloat] = [1 / 2, 2 / 3, 1 / 3]
        let isSize = { (size: CGFloat) in sizes.contains { near($0, size) } }
        let next = { (size: CGFloat) -> CGFloat in
            guard let index = sizes.firstIndex(where: { near($0, size) }) else { return sizes[0] }
            return sizes[(index + 1) % sizes.count]
        }
        let left = near(u.minX, 0), right = near(u.maxX, 1), top = near(u.minY, 0), bottom = near(u.maxY, 1)
        let fullWidth = left && right, fullHeight = top && bottom
        switch action {
        case .leftHalf, .rightHalf:
            let toLeft = action == .leftHalf, atSide = toLeft ? left : right
            if fullHeight && atSide && !fullWidth {
                let width = next(u.width)
                return CGRect(x: toLeft ? 0 : 1 - width, y: 0, width: width, height: 1)
            }
            // A top or bottom piece: the part of its row on this side, or the whole side once it is there.
            if !fullHeight && (top || bottom) && isSize(u.height) {
                if atSide && !fullWidth { return CGRect(x: u.minX, y: 0, width: u.width, height: 1) }
                let width = !fullWidth && isSize(u.width) ? u.width : 0.5
                return CGRect(x: toLeft ? 0 : 1 - width, y: u.minY, width: width, height: u.height)
            }
            return plain
        default:
            let toTop = action == .topHalf, atSide = toTop ? top : bottom
            if fullWidth && atSide && !fullHeight {
                let height = next(u.height)
                return CGRect(x: 0, y: toTop ? 0 : 1 - height, width: 1, height: height)
            }
            // A left or right piece: the part of its column on this side, or the whole side once it is there.
            if !fullWidth && (left || right) && isSize(u.width) {
                if atSide && !fullHeight { return CGRect(x: 0, y: u.minY, width: 1, height: u.height) }
                let height = !fullHeight && isSize(u.height) ? u.height : 0.5
                return CGRect(x: u.minX, y: toTop ? 0 : 1 - height, width: u.width, height: height)
            }
            return plain
        }
    }

    /// The frame grown (or shrunk, with a negative `step`) by that share of the screen on each side. A side against
    /// the screen's edge stays there, unless both opposite sides are and it shrinks; never off the screen or under a
    /// fifth of it.
    static func resized(_ f: CGRect, in v: CGRect, by step: CGFloat, slack: CGFloat) -> CGRect {
        let shrinking = step < 0
        func edges(_ low: CGFloat, _ high: CGFloat, _ lowLimit: CGFloat, _ highLimit: CGFloat, _ delta: CGFloat) -> (CGFloat, CGFloat) {
            let atLow = low - lowLimit <= slack, atHigh = highLimit - high <= slack
            let both = atLow && atHigh && shrinking
            let newLow = max(lowLimit, !atLow || both ? low - delta : low)
            let newHigh = min(highLimit, !atHigh || both ? high + delta : high)
            return newHigh - newLow < (highLimit - lowLimit) / 5 ? (low, high) : (newLow, newHigh)
        }
        let x = edges(f.minX, f.maxX, v.minX, v.maxX, v.width * step)
        let y = edges(f.minY, f.maxY, v.minY, v.maxY, v.height * step)
        return CGRect(x: x.0.rounded(), y: y.0.rounded(), width: (x.1 - x.0).rounded(), height: (y.1 - y.0).rounded())
    }

    /// The spots for `count` windows on a screen `aspect` times as wide as it is high, front window first: two side
    /// by side, three as one big and two stacked, four in quarters, more in even rows. A very wide screen puts up to
    /// four in columns, a tall one stacks them.
    static func tiles(_ count: Int, aspect: CGFloat) -> [CGRect] {
        guard count > 0 else { return [] }
        if count == 3 && aspect >= 1 && aspect < 2 {
            return [CGRect(x: 0, y: 0, width: 0.5, height: 1), CGRect(x: 0.5, y: 0, width: 0.5, height: 0.5),
                    CGRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5)]
        }
        var columns: Int
        if aspect >= 2 && count <= 4 {
            columns = count
        } else if aspect < 1 && count <= 3 {
            columns = 1
        } else {
            columns = count == 2 ? 2 : Int(Double(count).squareRoot().rounded(.up))
            if aspect >= 2 { columns = min(count, columns + 1) } else if aspect < 1 { columns = max(1, columns - 1) }
        }
        let rows = (count + columns - 1) / columns
        var spots: [CGRect] = []
        for row in 0..<rows {
            // The last row may be short; its windows share the whole width.
            let inRow = min(columns, count - row * columns)
            for column in 0..<inRow {
                spots.append(CGRect(x: CGFloat(column) / CGFloat(inRow), y: CGFloat(row) / CGFloat(rows),
                                    width: 1 / CGFloat(inRow), height: 1 / CGFloat(rows)))
            }
        }
        return spots
    }
}

/// Reads and moves other apps' windows over Accessibility. Remembers where it moved each one from, so it can go back,
/// and where to, so a shortcut pressed again knows what it did last.
@MainActor
enum WindowMover {
    private struct Placement {
        let window: AXUIElement
        /// Where it was before Nabız first moved it (Accessibility coordinates).
        let original: CGRect
        /// Where Nabız sent it, and where it really went: apps with a minimum size or size steps stop short.
        let target: CGRect
        let landed: CGRect
        /// The share of the screen it was given, when it was one.
        let unit: CGRect?
    }

    private static var placements: [Placement] = []
    /// How far a window may be from where Nabız sent it, in points, and still count as there.
    private static let slack: CGFloat = 24

    /// Points around and between windows (Settings → Windows).
    static var gap: CGFloat { CGFloat(min(max(Prefs.int(Prefs.windowGap), 0), 40)) }

    /// Between Accessibility's coordinates (from the top left of the main screen) and AppKit's (from its bottom left).
    static func flip(_ rect: CGRect) -> CGRect {
        let height = NSScreen.screens.first?.frame.height ?? 0
        return CGRect(x: rect.minX, y: height - rect.maxY, width: rect.width, height: rect.height)
    }

    static func frontWindow() -> AXUIElement? {
        guard let app = NSWorkspace.shared.frontmostApplication else { return nil }
        return focusedWindow(of: app.processIdentifier)
    }

    /// The app's focused window, or its first one.
    static func focusedWindow(of pid: pid_t) -> AXUIElement? {
        let element = AXUIElementCreateApplication(pid)
        // A hung app would otherwise hold Nabız for the default six seconds.
        AXUIElementSetMessagingTimeout(element, 0.5)
        var value: CFTypeRef?
        if AXUIElementCopyAttributeValue(element, kAXFocusedWindowAttribute as CFString, &value) == .success,
           let value, CFGetTypeID(value) == AXUIElementGetTypeID() { return (value as! AXUIElement) }
        var list: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXWindowsAttribute as CFString, &list) == .success,
              let windows = list as? [AXUIElement] else { return nil }
        return windows.first
    }

    /// A window's frame in Accessibility coordinates.
    static func frame(of window: AXUIElement) -> CGRect? {
        var positionValue: CFTypeRef?, sizeValue: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, kAXPositionAttribute as CFString, &positionValue) == .success,
              AXUIElementCopyAttributeValue(window, kAXSizeAttribute as CFString, &sizeValue) == .success,
              let positionValue, let sizeValue,
              CFGetTypeID(positionValue) == AXValueGetTypeID(), CFGetTypeID(sizeValue) == AXValueGetTypeID() else { return nil }
        var position = CGPoint.zero, size = CGSize.zero
        AXValueGetValue(positionValue as! AXValue, .cgPoint, &position)
        AXValueGetValue(sizeValue as! AXValue, .cgSize, &size)
        return CGRect(origin: position, size: size)
    }

    /// The screen holding most of a frame given in Accessibility coordinates.
    static func screen(of frame: CGRect) -> NSScreen? {
        let appKit = flip(frame)
        let area = { (screen: NSScreen) -> CGFloat in
            let overlap = screen.frame.intersection(appKit)
            return overlap.isNull ? 0 : overlap.width * overlap.height
        }
        return NSScreen.screens.max { area($0) < area($1) } ?? NSScreen.main
    }

    /// Moves a window from `current` (Accessibility coordinates) to `target` (AppKit coordinates) and remembers it.
    static func move(_ window: AXUIElement, from current: CGRect, to target: CGRect, unit: CGRect?) {
        let sent = flip(target)
        set(window, sent)
        // While the window stays where Nabız put it, the spot to go back to is still the one before the first move.
        let earlier = placements.first { CFEqual($0.window, window) }
        let original = earlier.flatMap { holds($0, current) ? $0.original : nil } ?? current
        placements.removeAll { CFEqual($0.window, window) }
        placements.append(Placement(window: window, original: original, target: sent, landed: frame(of: window) ?? sent, unit: unit))
        if placements.count > 50 { placements.removeFirst() }
    }

    /// Back to where the window was before Nabız moved it; false when Nabız hasn't moved it.
    static func restore(_ window: AXUIElement) -> Bool {
        guard let index = placements.firstIndex(where: { CFEqual($0.window, window) }) else { return false }
        set(window, placements[index].original)
        placements.remove(at: index)
        return true
    }

    /// The share of the screen a window is in: the one Nabız gave it while it is still there, or else the one its
    /// edges sit on; nil when it is in no layout.
    static func unit(of window: AXUIElement, at current: CGRect, in visible: CGRect) -> CGRect? {
        if let placed = placements.first(where: { CFEqual($0.window, window) }), holds(placed, current), let unit = placed.unit {
            return unit
        }
        let unit = WindowAction.unit(of: flip(current), in: visible, slack: slack + gap * 2)
        return WindowAction.onGrid(unit) ? unit : nil
    }

    /// Arranges up to `limit` windows of the screen the front window is on, front to back.
    static func tile(upTo limit: Int) {
        guard let screen = frontWindow().flatMap({ frame(of: $0) }).flatMap({ screen(of: $0) }) ?? NSScreen.main else { return }
        let windows = Array(standardWindows(on: screen).prefix(limit))
        guard !windows.isEmpty else {
            NSSound.beep()
            return
        }
        let visible = screen.visibleFrame
        for (window, unit) in zip(windows, WindowAction.tiles(windows.count, aspect: visible.width / max(visible.height, 1))) {
            move(window.element, from: window.frame, to: WindowAction.frame(unit, in: visible, gap: gap), unit: unit)
        }
        Monitor.panelActions.flash(L("\(windows.count) pencere dizildi", "\(windows.count) windows arranged"))
    }

    // MARK: Private

    private static func set(_ window: AXUIElement, _ frame: CGRect) {
        var origin = frame.origin, size = frame.size
        guard let position = AXValueCreate(.cgPoint, &origin), let dimensions = AXValueCreate(.cgSize, &size) else { return }
        // Size, then position, then size again: some apps clamp size to the screen the window is still on.
        AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, dimensions)
        AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, position)
        AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, dimensions)
    }

    private static func holds(_ placement: Placement, _ frame: CGRect) -> Bool {
        close(frame, placement.landed, 2) || close(frame, placement.target, slack)
    }

    private static func close(_ a: CGRect, _ b: CGRect, _ tolerance: CGFloat) -> Bool {
        abs(a.minX - b.minX) <= tolerance && abs(a.minY - b.minY) <= tolerance
            && abs(a.width - b.width) <= tolerance && abs(a.height - b.height) <= tolerance
    }

    /// Other apps' ordinary windows on a screen, front to back as the window server stacks them. Minimized, hidden
    /// and other Spaces' windows aren't on screen, so they stay where they are.
    private static func standardWindows(on screen: NSScreen) -> [(element: AXUIElement, frame: CGRect)] {
        let own = ProcessInfo.processInfo.processIdentifier
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        var byApp: [pid_t: [(element: AXUIElement, frame: CGRect)]] = [:]
        var found: [(element: AXUIElement, frame: CGRect)] = []
        for info in list where (info[kCGWindowLayer as String] as? Int) == 0 {
            guard let pid = (info[kCGWindowOwnerPID as String] as? Int).map(pid_t.init), pid != own,
                  let boundsInfo = info[kCGWindowBounds as String] as? [String: Any],
                  let bounds = CGRect(dictionaryRepresentation: boundsInfo as CFDictionary),
                  bounds.width >= 100, bounds.height >= 60,
                  screen.frame.contains(CGPoint(x: flip(bounds).midX, y: flip(bounds).midY)),
                  NSRunningApplication(processIdentifier: pid)?.activationPolicy == .regular else { continue }
            if byApp[pid] == nil { byApp[pid] = standardWindows(of: pid) }
            // The window server and Accessibility give the same window the same frame.
            guard let index = byApp[pid]?.firstIndex(where: { close($0.frame, bounds, 2) }),
                  let window = byApp[pid]?.remove(at: index) else { continue }
            found.append(window)
        }
        return found
    }

    private static func standardWindows(of pid: pid_t) -> [(element: AXUIElement, frame: CGRect)] {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.25)
        var list: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &list) == .success,
              let windows = list as? [AXUIElement] else { return [] }
        return windows.compactMap { window in
            var subrole: CFTypeRef?
            AXUIElementCopyAttributeValue(window, kAXSubroleAttribute as CFString, &subrole)
            guard subrole as? String == kAXStandardWindowSubrole as String, let frame = frame(of: window) else { return nil }
            return (window, frame)
        }
    }
}
