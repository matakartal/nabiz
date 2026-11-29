// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import ScreenCaptureKit

/// Nabız's own area picker, like CleanShot's and Shottr's: the screen is frozen first, then you pick on the still
/// picture with a crosshair, a magnifier showing the pixels and colour under the pointer, the size as you drag, and
/// the window under the pointer lit up (a click takes that window, captured on its own). Esc cancels, ↩ takes the
/// whole screen, arrows nudge the pointer by a point (⇧ by ten), Space switches between areas and windows (while
/// dragging it moves the selection), ⇧ makes a square, ⌥ draws from the centre, C copies the colour under the pointer.
/// A dragged area stays adjustable (handles, arrows, a drag inside moves it) until ↩ or a double-click, unless
/// "Capture as soon as I let go" is on. R or the chips at the bottom keep a ratio or a fixed size; P brings back
/// the previous area.
@MainActor
final class ShotSelector {
    struct Result {
        let image: CGImage
        let scale: CGFloat
        /// The picked part, in points, top-left origin, on `screen`.
        let rect: CGRect
        let screen: NSScreen
        /// A password manager or an app kept out of the clipboard is in it: never kept in the history.
        var isPrivate = false
    }

    /// One screen's frozen picture.
    struct Frozen {
        let screen: NSScreen
        let image: CGImage
        let scale: CGFloat
    }

    private static var current: ShotSelector?
    /// Set while the screens are being frozen, before `current` exists.
    private static var starting = false

    /// Whether macOS lets Nabız read the screen; without it the system's picker is used instead.
    static var available: Bool { CGPreflightScreenCaptureAccess() }

    /// Freezes every screen and lets the user pick. `nil` when cancelled (or the screen couldn't be read).
    static func begin(windowMode: Bool = false, denied: @escaping () -> Void = {}, done: @escaping (Result?) -> Void) {
        // Pressing the shortcut again while picking cancels, like macOS's own.
        if let current { current.cancel(); return }
        // A second press while the screens are still being frozen must not open a second picker on top.
        guard !starting else { return }
        starting = true
        let previous = NSWorkspace.shared.frontmostApplication
        Task {
            let frozen = await freeze()
            starting = false
            ShotLog.write("froze \(frozen.count) of \(NSScreen.screens.count) screens")
            guard !frozen.isEmpty else { denied(); done(nil); return }
            let selector = ShotSelector(frozen: frozen, windowMode: windowMode, previous: previous, done: done)
            current = selector
            selector.show()
        }
    }

    /// Every screen at full resolution, through ScreenCaptureKit.
    static func freeze() async -> [Frozen] {
        let content: SCShareableContent
        do {
            content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        } catch {
            ShotLog.write("shareable content failed: \(error)")
            return []
        }
        // Nabız's own capture extras (thumbnails, pinned shots, the countdown) stay out; its other windows don't.
        let ownUI = Set(NSApp.windows.filter { $0.isVisible && isCaptureUI($0) }.compactMap { CGWindowID(exactly: $0.windowNumber) })
        var result: [Frozen] = []
        for screen in NSScreen.screens {
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID,
                  let display = content.displays.first(where: { $0.displayID == number }) else { continue }
            let scale = screen.backingScaleFactor
            let config = SCStreamConfiguration()
            config.width = Int(screen.frame.width * scale)
            config.height = Int(screen.frame.height * scale)
            config.showsCursor = false
            config.captureResolution = .best
            if let space = screen.colorSpace?.cgColorSpace?.name { config.colorSpaceName = space }
            let filter = SCContentFilter(display: display, excludingWindows: content.windows.filter { ownUI.contains($0.windowID) })
            do {
                let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
                result.append(Frozen(screen: screen, image: image, scale: scale))
            } catch {
                ShotLog.write("capture failed on display \(number): \(error)")
            }
        }
        return result
    }

    /// The thumbnail, a pinned shot, the picker itself, or a full-screen overlay like the countdown.
    private static func isCaptureUI(_ window: NSWindow) -> Bool {
        window is ShotThumbnailPanel || window is ShotPinPanel || window is ShotSelectorWindow || window.level >= .screenSaver
    }

    /// Room in points on every side of a window for macOS's shadow (about 56 to the sides, 38 above, 74 below).
    private static let shadowRoom: CGFloat = 128

    /// One window on its own, through ScreenCaptureKit: nothing in front of it, not cut at a screen's edge, with
    /// macOS's shadow unless that is turned off in Settings. Nil when it can't be taken (then the frozen crop is used).
    static func captureWindow(_ id: CGWindowID) async -> (image: CGImage, scale: CGFloat)? {
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            guard let window = content.windows.first(where: { $0.windowID == id }) else { return nil }
            let filter = SCContentFilter(desktopIndependentWindow: window)
            let shadow = Prefs.bool(Prefs.shotWindowShadow)
            let scale = max(CGFloat(filter.pointPixelScale), 1)
            // The filter's size leaves the shadow out, so a picture that size squeezed the window and its shadow in,
            // smaller, with an empty strip on the right. With room to spare and no scaling up the window keeps its
            // real size, and the empty edges are cut off afterwards.
            let room = shadow ? shadowRoom * 2 : 0
            let size = CGSize(width: window.frame.width + room, height: window.frame.height + room)
            let config = SCStreamConfiguration()
            config.width = max(Int((size.width * scale).rounded()), 1)
            config.height = max(Int((size.height * scale).rounded()), 1)
            config.scalesToFit = false
            config.showsCursor = false
            config.captureResolution = .best
            config.ignoreShadowsSingleWindow = !shadow
            let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
            guard shadow else { return (image, scale) }
            let trimmed = await Task.detached(priority: .userInitiated) { ShotGeometry.trimmed(image) }.value
            return (trimmed ?? image, scale)
        } catch {
            ShotLog.write("window capture failed: \(error)")
            return nil
        }
    }

    /// The box a drag makes from where it began (`anchor`) to the pointer: ⇧ keeps it square, ⌥ grows it from the
    /// anchor as its centre. A square is shrunk to fit on the screen rather than cut by its edge.
    nonisolated static func dragRect(anchor a: CGPoint, pointer p: CGPoint, square: Bool, fromCentre: Bool, in bounds: CGRect) -> CGRect {
        ShotGeometry.rect(anchor: a, pointer: p, shape: square ? .ratio(1, 1) : .free, scale: 1, fromCentre: fromCentre, in: bounds)
    }

    // MARK: State

    struct Target {
        let id: CGWindowID
        let rect: CGRect
        var isPrivate = false
    }

    /// What a press in the picker is doing.
    enum Grab {
        case none
        /// Drawing a new box; `afterAdjusting` when it began outside a box being adjusted (a click then only clears it).
        case new(afterAdjusting: Bool)
        case move(last: CGPoint)
        case handle(Int, start: CGRect)
    }

    let frozen: [Frozen]
    /// Clicks take windows only; Space switches to areas and back, like macOS's own.
    var windowMode: Bool
    private let previous: NSRunningApplication?
    private let done: (Result?) -> Void
    private var windows: [ShotSelectorWindow] = []
    /// The windows a click can take, front to back, in global top-left coordinates.
    private let windowRects: [Target]

    /// The pointer, in global (bottom-left) screen coordinates.
    var mouse = NSEvent.mouseLocation
    /// The drag, in the active screen's view coordinates (top-left).
    var dragStart: CGPoint?
    var dragEnd: CGPoint?
    /// Where the drag began (moved along with Space), and the pointer at the last drag step.
    var dragAnchor: CGPoint?
    private var lastDrag: CGPoint?
    var dragScreen: NSScreen?
    var moving = false
    /// A short note in place of the key hint ("#FF0000 copied").
    private(set) var note: String?
    private var noteTask: Task<Void, Never>?
    private var finished = false
    /// The box is drawn and waits for ↩ or a double-click, with handles to fix its edges.
    var adjusting = false
    var grab = Grab.none
    /// The ratio or fixed size the box keeps.
    var shape = ShotShape.free
    let shapes = ShotShape.presets(custom: Prefs.string(Prefs.shotCustomSize))
    private let instant = Prefs.bool(Prefs.shotInstant)

    private init(frozen: [Frozen], windowMode: Bool, previous: NSRunningApplication?, windows: [Target]? = nil,
                 done: @escaping (Result?) -> Void) {
        self.frozen = frozen
        self.windowMode = windowMode
        self.previous = previous
        self.done = done
        windowRects = windows ?? Self.windowList()
    }

    /// For `--snapshot … --selector image.png [--drag]`: the picker drawn over a picture, pointer in the middle.
    static func preview(_ image: CGImage, drag: Bool) -> NSImage? {
        guard let screen = NSScreen.main else { return nil }
        let size = screen.frame.size
        let frozen = Frozen(screen: screen, image: image, scale: CGFloat(image.width) / size.width)
        let window = CGRect(x: size.width * 0.55, y: size.height * 0.2, width: size.width * 0.35, height: size.height * 0.45)
        let selector = ShotSelector(frozen: [frozen], windowMode: false, previous: nil, windows: drag ? [] : [
            Target(id: 0, rect: window.offsetBy(dx: Self.cgFrame(screen).minX, dy: Self.cgFrame(screen).minY))]) { _ in }
        selector.adjusting = drag
        selector.mouse = NSPoint(x: screen.frame.minX + size.width * 0.62, y: screen.frame.maxY - size.height * 0.4)
        if drag {
            selector.dragScreen = screen
            selector.dragStart = CGPoint(x: size.width * 0.2, y: size.height * 0.2)
            selector.dragEnd = CGPoint(x: size.width * 0.62, y: size.height * 0.4)
        }
        let overlay = ShotSelectorOverlay(shot: frozen, selector: selector)
        overlay.frame = CGRect(origin: .zero, size: size)
        return NSImage(size: size, flipped: true) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ctx.saveGState()
            ctx.translateBy(x: 0, y: size.height)
            ctx.scaleBy(x: 1, y: -1)
            ctx.draw(image, in: rect)
            ctx.restoreGState()
            withExtendedLifetime(selector) { overlay.draw(rect) }
            return true
        }
    }

    private static func windowList() -> [Target] {
        let own = ProcessInfo.processInfo.processIdentifier
        // Nabız's own windows (Settings, the AI chat, the reading window…) can be taken too, not its capture extras;
        // otherwise a click on one takes the window behind it.
        let ownWindows = Set(NSApp.windows.filter { $0.isVisible && !isCaptureUI($0) }.compactMap { CGWindowID(exactly: $0.windowNumber) })
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return [] }
        return list.compactMap { info in
            guard (info[kCGWindowLayer as String] as? Int) == 0,
                  ((info[kCGWindowAlpha as String] as? Double) ?? 1) > 0.01,
                  let number = info[kCGWindowNumber as String] as? CGWindowID,
                  (info[kCGWindowOwnerPID as String] as? Int32) != own || ownWindows.contains(number),
                  let bounds = info[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds), rect.width > 40, rect.height > 30 else { return nil }
            let pid = info[kCGWindowOwnerPID as String] as? Int32
            let bundle = pid.flatMap { NSRunningApplication(processIdentifier: $0)?.bundleIdentifier }
            return Target(id: number, rect: rect, isPrivate: ScreenPrivacy.isPrivate(bundle: bundle))
        }
    }

    /// Whether a private app's window shows anywhere on `screen` (whole-screen captures).
    static func privateVisible(on screen: NSScreen) -> Bool {
        let frame = cgFrame(screen)
        return windowList().contains { $0.isPrivate && $0.rect.intersects(frame) }
    }

    private func show() {
        for shot in frozen {
            let window = ShotSelectorWindow(shot: shot, selector: self)
            windows.append(window)
            window.orderFrontRegardless()
        }
        let underMouse = windows.first { $0.frame.contains(NSEvent.mouseLocation) } ?? windows.first
        underMouse?.makeKeyAndOrderFront(nil)
        NSCursor.crosshair.set()
        refresh()
        announce(windowMode ? L("Pencere seçimi. Bir pencereye tıkla; Boşluk alana geçer.", "Pick a window. Click one; Space switches to an area.")
                            : L("Alan seçimi. Sürükle; ↩ tüm ekranı alır, ⎋ vazgeçer.", "Pick an area. Drag; Return takes the whole screen, Escape cancels."))
    }

    /// Spoken by VoiceOver: the mode, and the size once a box is drawn.
    func announce(_ text: String) {
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                             userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }

    func refresh() {
        for window in windows { window.overlay.needsDisplay = true }
    }

    // MARK: Geometry

    /// Global top-left (CoreGraphics) coordinates of a screen's frame.
    static func cgFrame(_ screen: NSScreen) -> CGRect {
        let mainHeight = NSScreen.screens.first?.frame.height ?? screen.frame.height
        return CGRect(x: screen.frame.minX, y: mainHeight - screen.frame.maxY, width: screen.frame.width, height: screen.frame.height)
    }

    /// The pointer in a screen's view coordinates (top-left), or nil when it is on another screen.
    func mouse(in screen: NSScreen) -> CGPoint? {
        guard screen.frame.insetBy(dx: -0.5, dy: -0.5).contains(mouse) else { return nil }
        return CGPoint(x: mouse.x - screen.frame.minX, y: screen.frame.maxY - mouse.y)
    }

    /// The front window under the pointer, in that screen's view coordinates.
    func hoveredWindow(in screen: NSScreen) -> CGRect? { hoveredTarget(in: screen)?.rect }

    /// The same, with its window number for capturing it on its own.
    func hoveredTarget(in screen: NSScreen) -> Target? {
        guard dragStart == nil, let local = mouse(in: screen) else { return nil }
        let frame = Self.cgFrame(screen)
        let global = CGPoint(x: local.x + frame.minX, y: local.y + frame.minY)
        guard let target = windowRects.first(where: { $0.rect.contains(global) }) else { return nil }
        let rect = target.rect.offsetBy(dx: -frame.minX, dy: -frame.minY).intersection(CGRect(origin: .zero, size: screen.frame.size))
        return Target(id: target.id, rect: rect)
    }

    /// The selection being dragged on this screen.
    func selection(in screen: NSScreen) -> CGRect? {
        guard dragScreen == screen, let start = dragStart, let end = dragEnd else { return nil }
        return CGRect(from: start, to: end)
    }

    /// Moves the drag to `p` (view coordinates of the drag's screen): Space held slides the whole selection.
    func drag(to p: CGPoint, square: Bool, fromCentre: Bool, in bounds: CGRect) {
        guard let anchor = dragAnchor else { return }
        if moving, let last = lastDrag {
            let delta = CGVector(dx: p.x - last.x, dy: p.y - last.y)
            dragAnchor = anchor.moved(delta)
            dragStart = dragStart?.moved(delta)
            dragEnd = dragEnd?.moved(delta)
        } else {
            let effective: ShotShape = shape == .free && square ? .ratio(1, 1) : shape
            let rect = ShotGeometry.rect(anchor: anchor, pointer: p, shape: effective, scale: scale(of: dragScreen), fromCentre: fromCentre, in: bounds)
            if !rect.isNull {
                dragStart = rect.origin
                dragEnd = CGPoint(x: rect.maxX, y: rect.maxY)
            }
        }
        lastDrag = p
    }

    func beginDrag(at p: CGPoint, on screen: NSScreen) {
        dragScreen = screen
        dragAnchor = p
        dragStart = p
        dragEnd = p
        lastDrag = p
    }

    func clearDrag() {
        dragStart = nil
        dragEnd = nil
        dragAnchor = nil
        lastDrag = nil
        adjusting = false
        grab = .none
    }

    /// Pixels per point on a screen.
    func scale(of screen: NSScreen?) -> CGFloat {
        frozen.first { $0.screen == screen }?.scale ?? screen?.backingScaleFactor ?? 2
    }

    /// The box on the screen it was drawn on.
    var selectionRect: CGRect? {
        guard let start = dragStart, let end = dragEnd else { return nil }
        return CGRect(from: start, to: end)
    }

    func setSelection(_ rect: CGRect, on screen: NSScreen) {
        dragScreen = screen
        dragStart = rect.origin
        dragEnd = CGPoint(x: rect.maxX, y: rect.maxY)
        dragAnchor = rect.origin
        lastDrag = nil
    }

    /// "1280 × 720", in pixels.
    func pixelSize(_ rect: CGRect, on screen: NSScreen?) -> String {
        let scale = scale(of: screen)
        return "\(Int((rect.width * scale).rounded())) × \(Int((rect.height * scale).rounded()))"
    }

    /// The box is drawn: wait for ↩, unless it should be taken straight away.
    func endDrawing(_ rect: CGRect, on screen: NSScreen) {
        if instant { finish(rect, on: screen, remember: true); return }
        setSelection(rect, on: screen)
        adjusting = true
        announce(L("Seçildi: \(pixelSize(rect, on: screen)). ↩ çeker.", "Selected \(pixelSize(rect, on: screen)). Return takes it."))
        refresh()
    }

    /// Picks the next shape (R), or a given one (a chip); a box being adjusted takes it on.
    func setShape(_ next: ShotShape) {
        shape = next
        if adjusting, let screen = dragScreen, let rect = selectionRect {
            let bounds = CGRect(origin: .zero, size: screen.frame.size)
            setSelection(ShotGeometry.reshape(rect, to: next, scale: scale(of: screen), in: bounds), on: screen)
        }
        show(note: L("Biçim: \(next.label)", "Shape: \(next.label)"))
    }

    /// The previous area (P), ready to adjust or taken at once.
    func recallPrevious() {
        guard let area = ShotArea.last, let shot = frozen.first(where: { ShotArea.displayID($0.screen) == area.display }) else {
            show(note: L("Henüz önceki alan yok", "No previous area yet"))
            return
        }
        let bounds = CGRect(origin: .zero, size: shot.screen.frame.size)
        let rect = area.rect.intersection(bounds)
        guard !rect.isNull, rect.width >= 1, rect.height >= 1 else { return }
        windowMode = false
        endDrawing(rect, on: shot.screen)
    }

    func show(note text: String) {
        note = text
        refresh()
        noteTask?.cancel()
        noteTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled, let self else { return }
            self.note = nil
            self.refresh()
        }
    }

    // MARK: Ending

    private func crop(_ rect: CGRect, on screen: NSScreen) -> Result? {
        guard let shot = frozen.first(where: { $0.screen == screen }) else { return nil }
        let pixels = CGRect(x: rect.minX * shot.scale, y: rect.minY * shot.scale, width: rect.width * shot.scale, height: rect.height * shot.scale)
            .integral.intersection(CGRect(x: 0, y: 0, width: shot.image.width, height: shot.image.height))
        guard pixels.width >= 1, pixels.height >= 1, let cropped = shot.image.cropping(to: pixels) else { return nil }
        return Result(image: cropped, scale: shot.scale, rect: rect, screen: screen)
    }

    func finish(_ rect: CGRect, on screen: NSScreen, remember: Bool = false) {
        guard !finished, var result = crop(rect, on: screen) else { cancel(); return }
        if remember, let display = ShotArea.displayID(screen) { ShotArea.last = ShotArea(display: display, rect: rect) }
        let frame = Self.cgFrame(screen)
        result.isPrivate = windowRects.contains { $0.isPrivate && $0.rect.intersects(rect.offsetBy(dx: frame.minX, dy: frame.minY)) }
        close()
        ShotLog.write("picked \(result.image.width)×\(result.image.height)")
        done(result)
    }

    /// Takes the window itself, live; the frozen crop when ScreenCaptureKit can't.
    func finish(window target: Target, on screen: NSScreen) {
        guard !finished else { return }
        let fallback = crop(target.rect, on: screen)
        close()
        Task {
            if let shot = await Self.captureWindow(target.id) {
                ShotLog.write("picked window \(shot.image.width)×\(shot.image.height)")
                done(Result(image: shot.image, scale: shot.scale, rect: target.rect, screen: screen, isPrivate: target.isPrivate))
            } else {
                var fallback = fallback
                fallback?.isPrivate = target.isPrivate
                done(fallback)
            }
        }
    }

    func cancel() {
        guard !finished else { return }
        ShotLog.write("picker cancelled")
        close()
        done(nil)
    }

    private func close() {
        finished = true
        noteTask?.cancel()
        for window in windows { window.orderOut(nil); window.contentView = nil }
        windows = []
        Self.current = nil
        NSCursor.arrow.set()
        if NSApp.isActive, let previous, previous != NSRunningApplication.current { previous.activate() }
    }

    /// The colour of the pixel under the pointer, as "#RRGGBB".
    func colourHex() -> String? {
        guard let shot = frozen.first(where: { mouse(in: $0.screen) != nil }), let p = mouse(in: shot.screen) else { return nil }
        let x = Int(p.x * shot.scale), y = Int(p.y * shot.scale)
        guard let pixel = shot.image.cropping(to: CGRect(x: x, y: y, width: 1, height: 1)) else { return nil }
        var data = [UInt8](repeating: 0, count: 4)
        guard let ctx = CGContext(data: &data, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.draw(pixel, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return String(format: "#%02X%02X%02X", data[0], data[1], data[2])
    }
}

// MARK: - The window over each screen

/// A non-activating panel: it takes the keyboard and the first click at once, without waiting for macOS to bring
/// Nabız (a menu bar app) to the front, which it may refuse to do straight away.
final class ShotSelectorWindow: NSPanel {
    let overlay: ShotSelectorOverlay

    init(shot: ShotSelector.Frozen, selector: ShotSelector) {
        overlay = ShotSelectorOverlay(shot: shot, selector: selector)
        super.init(contentRect: shot.screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isFloatingPanel = true
        becomesKeyOnlyIfNeeded = false
        hidesOnDeactivate = false
        setFrame(shot.screen.frame, display: false)
        level = .screenSaver
        isOpaque = true
        backgroundColor = .black
        hasShadow = false
        acceptsMouseMovedEvents = true
        animationBehavior = .none
        isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        // The frozen picture sits in a layer (drawn by the GPU once); only the marks on top redraw as the pointer moves.
        let root = NSView(frame: NSRect(origin: .zero, size: shot.screen.frame.size))
        root.wantsLayer = true
        root.layer?.contents = shot.image
        root.layer?.contentsGravity = .resize
        overlay.frame = root.bounds
        overlay.autoresizingMask = [.width, .height]
        root.addSubview(overlay)
        contentView = root
        makeFirstResponder(overlay)
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

final class ShotSelectorOverlay: NSView {
    let shot: ShotSelector.Frozen
    unowned let selector: ShotSelector

    init(shot: ShotSelector.Frozen, selector: ShotSelector) {
        self.shot = shot
        self.selector = selector
        super.init(frame: .zero)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .activeAlways, .inVisibleRect, .cursorUpdate], owner: self))
        setAccessibilityElement(true)
        setAccessibilityRole(.layoutArea)
        setAccessibilityLabel(L("Ekran görüntüsü seçici", "Screenshot picker"))
    }

    /// The shape chips at the bottom, where they were last drawn.
    private var chips: [(rect: CGRect, shape: ShotShape)] = []

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func cursorUpdate(with event: NSEvent) { NSCursor.crosshair.set() }

    private var screen: NSScreen { shot.screen }
    private var accent: NSColor { NSColor(Theme.accent) }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let selection = selector.selection(in: screen)
        let window = selector.hoveredWindow(in: screen)
        let mouse = selector.mouse(in: screen)
        // Dim everything but the selection, or the window that a click would take.
        let clear = selection ?? window
        let dim = CGMutablePath()
        dim.addRect(bounds)
        if let clear { dim.addRect(clear) }
        ctx.addPath(dim)
        ctx.setFillColor(CGColor(gray: 0, alpha: selection != nil ? 0.42 : (clear != nil ? 0.32 : 0.18)))
        ctx.fillPath(using: .evenOdd)

        if let selection {
            ctx.setStrokeColor(CGColor(gray: 1, alpha: 0.95))
            ctx.setLineWidth(1)
            ctx.stroke(selection.insetBy(dx: -0.5, dy: -0.5))
            if selector.adjusting { drawHandles(ctx, selection) }
            drawSizeBadge(selection)
        } else if let window {
            ctx.setStrokeColor(accent.cgColor)
            ctx.setLineWidth(3)
            ctx.stroke(window.insetBy(dx: 1.5, dy: 1.5))
            drawSizeBadge(window)
        }
        // The chips sit on the screen being worked on: the one with the box, else the one with the pointer.
        let active = selector.adjusting ? selector.dragScreen == screen : mouse != nil
        chips = []
        if active && !selector.windowMode && !isDragging { drawChips() }
        if active, let note = selector.note {
            drawPill(note)
        } else if active && selector.adjusting {
            drawPill(L("↩ ya da çift tık: çek · İçeriden sürükle: taşı · Tutamaçlar: boyutlandır · Oklar: kaydır (⌥ boyut, ⇧ ×10) · ⎋ vazgeç",
                       "↩ or double-click: capture · Drag inside: move · Handles: resize · Arrows: move (⌥ resize, ⇧ ×10) · ⎋ cancel"))
        } else if mouse != nil && selector.windowMode {
            drawPill(L("Tıkla: pencere · Boşluk: alan seç · ⎋ vazgeç", "Click: window · Space: pick an area · ⎋ cancel"))
        } else if mouse != nil && selection == nil && window == nil {
            drawPill(L("Sürükle: alan · Tıkla: pencere · ↩ tüm ekran · Boşluk: pencere / taşı · ⇧ kare · ⌥ ortadan · ←→↑↓ kaydır (⇧ ×10) · P önceki alan · R biçim · C renk · ⎋ vazgeç",
                       "Drag: area · Click: window · ↩ whole screen · Space: window / move · ⇧ square · ⌥ from centre · ←→↑↓ nudge (⇧ ×10) · P previous area · R shape · C colour · ⎋ cancel"))
        }
        guard let mouse, !(selector.adjusting && selection?.contains(mouse) == true && !isDragging) else { return }
        if selection == nil && !selector.windowMode { drawCrosshair(ctx, at: mouse) }
        drawLoupe(ctx, at: mouse)
    }

    private var isDragging: Bool {
        if case .none = selector.grab { return false }
        return true
    }

    /// The eight round handles of a box being adjusted.
    private func drawHandles(_ ctx: CGContext, _ rect: CGRect) {
        for point in ShotGeometry.handles(rect) {
            let box = CGRect(x: point.x - 4.5, y: point.y - 4.5, width: 9, height: 9)
            ctx.setFillColor(.white)
            ctx.fillEllipse(in: box)
            ctx.setStrokeColor(accent.cgColor)
            ctx.setLineWidth(1.5)
            ctx.strokeEllipse(in: box.insetBy(dx: 0.75, dy: 0.75))
        }
    }

    /// Free, the ratios and the fixed sizes, along the bottom; the one in use lit.
    private func drawChips() {
        let font = NSFont.systemFont(ofSize: 11, weight: .semibold)
        let labels = selector.shapes.map { NSAttributedString(string: $0.label, attributes: [.font: font, .foregroundColor: NSColor.white]) }
        let widths = labels.map { $0.size().width + 16 }
        let height: CGFloat = 22, gap: CGFloat = 4
        let total = widths.reduce(0, +) + gap * CGFloat(max(widths.count - 1, 0))
        var x = (bounds.width - total) / 2
        let y = bounds.height - (screen.visibleFrame.minY - screen.frame.minY) - height - 16
        let back = CGRect(x: x - 6, y: y - 4, width: total + 12, height: height + 8)
        NSColor(white: 0.08, alpha: 0.8).setFill()
        NSBezierPath(roundedRect: back, xRadius: back.height / 2, yRadius: back.height / 2).fill()
        for (index, label) in labels.enumerated() {
            let rect = CGRect(x: x, y: y, width: widths[index], height: height)
            if selector.shapes[index] == selector.shape {
                accent.setFill()
                NSBezierPath(roundedRect: rect, xRadius: height / 2, yRadius: height / 2).fill()
            }
            label.draw(at: CGPoint(x: rect.minX + 8, y: rect.minY + (height - label.size().height) / 2))
            chips.append((rect, selector.shapes[index]))
            x += widths[index] + gap
        }
    }

    /// Full-length guide lines through the pointer, light with a dark edge so they show on anything.
    private func drawCrosshair(_ ctx: CGContext, at p: CGPoint) {
        let x = p.x.rounded() + 0.5, y = p.y.rounded() + 0.5
        ctx.saveGState()
        ctx.setLineWidth(1)
        ctx.setStrokeColor(CGColor(gray: 0, alpha: 0.35))
        ctx.strokeLineSegments(between: [CGPoint(x: x + 1, y: 0), CGPoint(x: x + 1, y: bounds.height),
                                         CGPoint(x: 0, y: y + 1), CGPoint(x: bounds.width, y: y + 1)])
        ctx.setStrokeColor(CGColor(gray: 1, alpha: 0.7))
        ctx.strokeLineSegments(between: [CGPoint(x: x, y: 0), CGPoint(x: x, y: bounds.height),
                                         CGPoint(x: 0, y: y), CGPoint(x: bounds.width, y: y)])
        ctx.restoreGState()
    }

    /// The magnifier: 17 × 17 screen pixels blown up with a grid, the centre pixel framed, its colour and position below.
    private func drawLoupe(_ ctx: CGContext, at p: CGPoint) {
        let cells = 17, cell: CGFloat = 9
        let side = CGFloat(cells) * cell
        let px = Int(p.x * shot.scale), py = Int(p.y * shot.scale)
        let source = CGRect(x: px - cells / 2, y: py - cells / 2, width: cells, height: cells)
        let infoHeight: CGFloat = 36
        // Below-right of the pointer, flipped to the other side near the screen's edges.
        var origin = CGPoint(x: p.x + 26, y: p.y + 26)
        if origin.x + side > bounds.width - 8 { origin.x = p.x - 26 - side }
        if origin.y + side + infoHeight > bounds.height - 8 { origin.y = p.y - 26 - side - infoHeight }
        let box = CGRect(origin: origin, size: CGSize(width: side, height: side))
        let card = CGRect(x: box.minX, y: box.minY, width: side, height: side + infoHeight)

        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -6), blur: 20, color: CGColor(gray: 0, alpha: 0.45))
        ctx.addPath(CGPath(roundedRect: card, cornerWidth: 12, cornerHeight: 12, transform: nil))
        ctx.setFillColor(CGColor(gray: 0.1, alpha: 0.92))
        ctx.fillPath()
        ctx.restoreGState()

        ctx.saveGState()
        let top = CGMutablePath()
        top.addRoundedRect(in: CGRect(x: box.minX, y: box.minY, width: side, height: side + 12), cornerWidth: 12, cornerHeight: 12)
        ctx.addPath(top)
        ctx.clip()
        ctx.clip(to: box)
        ctx.setFillColor(CGColor(gray: 0, alpha: 1))
        ctx.fill(box)
        let clamped = source.intersection(CGRect(x: 0, y: 0, width: shot.image.width, height: shot.image.height))
        if !clamped.isNull, let crop = shot.image.cropping(to: clamped) {
            let target = CGRect(x: box.minX + (clamped.minX - source.minX) * cell, y: box.minY + (clamped.minY - source.minY) * cell,
                                width: clamped.width * cell, height: clamped.height * cell)
            ctx.interpolationQuality = .none
            ctx.saveGState()
            ctx.translateBy(x: 0, y: target.maxY + target.minY)
            ctx.scaleBy(x: 1, y: -1)
            ctx.draw(crop, in: target)
            ctx.restoreGState()
        }
        ctx.setStrokeColor(CGColor(gray: 0, alpha: 0.14))
        ctx.setLineWidth(0.5)
        for i in 1..<cells {
            let o = CGFloat(i) * cell
            ctx.strokeLineSegments(between: [CGPoint(x: box.minX + o, y: box.minY), CGPoint(x: box.minX + o, y: box.maxY),
                                             CGPoint(x: box.minX, y: box.minY + o), CGPoint(x: box.maxX, y: box.minY + o)])
        }
        let centre = CGRect(x: box.minX + CGFloat(cells / 2) * cell, y: box.minY + CGFloat(cells / 2) * cell, width: cell, height: cell)
        ctx.setStrokeColor(CGColor(gray: 0, alpha: 0.8))
        ctx.setLineWidth(2)
        ctx.stroke(centre.insetBy(dx: -1, dy: -1))
        ctx.setStrokeColor(CGColor(gray: 1, alpha: 1))
        ctx.setLineWidth(1)
        ctx.stroke(centre.insetBy(dx: -0.5, dy: -0.5))
        ctx.restoreGState()

        let hex = selector.colourHex() ?? ""
        let swatch = CGRect(x: card.minX + 10, y: box.maxY + 10, width: 14, height: 14)
        if let colour = NSColor(hexString: hex) {
            colour.setFill()
            NSBezierPath(roundedRect: swatch, xRadius: 4, yRadius: 4).fill()
            NSColor(white: 1, alpha: 0.3).setStroke()
            NSBezierPath(roundedRect: swatch.insetBy(dx: 0.5, dy: 0.5), xRadius: 4, yRadius: 4).stroke()
        }
        let mono = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .semibold)
        NSAttributedString(string: hex, attributes: [.font: mono, .foregroundColor: NSColor.white])
            .draw(at: CGPoint(x: swatch.maxX + 6, y: swatch.minY))
        let position = NSAttributedString(string: "\(Int(p.x)), \(Int(p.y))",
                                          attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .regular),
                                                       .foregroundColor: NSColor(white: 1, alpha: 0.55)])
        position.draw(at: CGPoint(x: card.maxX - position.size().width - 10, y: swatch.minY + 1))
    }

    /// "1280 × 720" in pixels just under the selection (or inside it at the screen's bottom edge).
    private func drawSizeBadge(_ rect: CGRect) {
        let text = selector.pixelSize(rect, on: screen)
        let string = NSAttributedString(string: text, attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold),
                                                                   .foregroundColor: NSColor.white])
        let size = string.size()
        var box = CGRect(x: rect.minX, y: rect.maxY + 8, width: size.width + 16, height: size.height + 8)
        if box.maxY > bounds.height - 4 { box.origin.y = rect.maxY - box.height - 8; box.origin.x = rect.minX + 8 }
        box.origin.x = min(max(box.minX, 4), bounds.width - box.width - 4)
        NSColor(white: 0.08, alpha: 0.85).setFill()
        NSBezierPath(roundedRect: box, xRadius: box.height / 2, yRadius: box.height / 2).fill()
        string.draw(at: CGPoint(x: box.minX + 8, y: box.minY + 4))
    }

    /// A one-line reminder of the keys (or a short note), at the top of the screen with the pointer.
    private func drawPill(_ text: String) {
        let string = NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: 12, weight: .medium),
                                                                   .foregroundColor: NSColor(white: 1, alpha: 0.9)])
        let size = string.size()
        let top = (screen.frame.maxY - screen.visibleFrame.maxY) + 14
        let box = CGRect(x: (bounds.width - size.width) / 2 - 14, y: top, width: size.width + 28, height: size.height + 12)
        NSColor(white: 0.08, alpha: 0.8).setFill()
        NSBezierPath(roundedRect: box, xRadius: box.height / 2, yRadius: box.height / 2).fill()
        string.draw(at: CGPoint(x: box.minX + 14, y: box.minY + 6))
    }

    // MARK: Mouse

    private func local(_ event: NSEvent) -> CGPoint {
        let p = convert(event.locationInWindow, from: nil)
        return CGPoint(x: min(max(p.x, 0), bounds.width), y: min(max(p.y, 0), bounds.height))
    }

    override func mouseMoved(with event: NSEvent) {
        selector.mouse = NSEvent.mouseLocation
        selector.refresh()
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeKey()
        selector.mouse = NSEvent.mouseLocation
        // Window mode only takes windows: a drag there never turns into an area.
        guard !selector.windowMode else { selector.refresh(); return }
        let p = local(event)
        if let chip = chips.first(where: { $0.rect.contains(p) }) {
            selector.setShape(chip.shape)
            return
        }
        if selector.adjusting, selector.dragScreen == screen, let rect = selector.selectionRect {
            if event.clickCount == 2 && rect.contains(p) {
                selector.finish(rect, on: screen, remember: true)
                return
            }
            if let index = ShotGeometry.handles(rect).firstIndex(where: { $0.distance(to: p) <= 8 }) {
                selector.grab = .handle(index, start: rect)
            } else if rect.contains(p) {
                selector.grab = .move(last: p)
            } else {
                // Outside the box: start over with a new one.
                selector.clearDrag()
                selector.beginDrag(at: p, on: screen)
                selector.grab = .new(afterAdjusting: true)
            }
        } else {
            selector.clearDrag()
            selector.beginDrag(at: p, on: screen)
            selector.grab = .new(afterAdjusting: false)
        }
        selector.refresh()
    }

    override func mouseDragged(with event: NSEvent) {
        selector.mouse = NSEvent.mouseLocation
        guard !selector.windowMode, selector.dragScreen == screen else { return }
        let p = local(event)
        switch selector.grab {
        case .none:
            return
        case .new:
            selector.drag(to: p, square: event.modifierFlags.contains(.shift), fromCentre: event.modifierFlags.contains(.option), in: bounds)
        case let .move(last):
            guard let rect = selector.selectionRect else { return }
            selector.setSelection(ShotGeometry.move(rect, by: CGVector(dx: p.x - last.x, dy: p.y - last.y), in: bounds), on: screen)
            selector.grab = .move(last: p)
        case let .handle(index, start):
            let next = ShotGeometry.resize(start, handle: index, to: p, shape: selector.shape, scale: shot.scale, in: bounds)
            if next.width >= 1, next.height >= 1 { selector.setSelection(next, on: screen) }
        }
        selector.refresh()
    }

    override func mouseUp(with event: NSEvent) {
        if selector.windowMode {
            if let target = selector.hoveredTarget(in: screen) { selector.finish(window: target, on: screen) }
            return
        }
        let grab = selector.grab
        selector.grab = .none
        guard selector.dragScreen == screen, let selection = selector.selectionRect else { selector.refresh(); return }
        guard case let .new(afterAdjusting) = grab else {
            // A move or a resize: the box stays up for more.
            selector.announce(selector.pixelSize(selection, on: screen))
            selector.refresh()
            return
        }
        let rect = selection.intersection(bounds)
        if rect.width < 4 && rect.height < 4 {
            selector.clearDrag()
            // A click outside a box only clears it; otherwise it takes the window under the pointer, else the screen.
            if afterAdjusting {
                selector.refresh()
            } else if let target = selector.hoveredTarget(in: screen) {
                selector.finish(window: target, on: screen)
            } else {
                selector.finish(bounds, on: screen)
            }
        } else {
            selector.endDrawing(rect, on: screen)
        }
    }

    // MARK: Keys

    override func keyDown(with event: NSEvent) {
        let keyCode = Int(event.keyCode)
        if selector.adjusting, let screen = selector.dragScreen, let rect = selector.selectionRect {
            let bounds = CGRect(origin: .zero, size: screen.frame.size)
            let pixel = 1 / selector.scale(of: screen)
            let step = (event.modifierFlags.contains(.shift) ? 10 : 1) * pixel
            switch keyCode {
            case 36, 76:
                selector.finish(rect, on: screen, remember: true)
                return
            case 123, 124, 125, 126:
                let delta: CGVector = switch keyCode {
                case 123: CGVector(dx: -step, dy: 0)
                case 124: CGVector(dx: step, dy: 0)
                case 125: CGVector(dx: 0, dy: step)
                default: CGVector(dx: 0, dy: -step)
                }
                // ⌥ changes the size (a fixed size stays as it is), otherwise the box moves.
                let next = event.modifierFlags.contains(.option)
                    ? (selector.shape == .free ? ShotGeometry.grow(rect, by: delta, pixel: pixel, in: bounds) : rect)
                    : ShotGeometry.move(rect, by: delta, in: bounds)
                selector.setSelection(next, on: screen)
                selector.refresh()
                return
            case 49:
                selector.clearDrag()
                selector.windowMode = true
                selector.refresh()
                return
            default:
                break
            }
        }
        switch keyCode {
        case 53:
            selector.cancel()
        case 36, 76:
            let target = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? screen
            selector.finish(CGRect(origin: .zero, size: target.frame.size), on: target)
        case 49:
            if selector.dragStart != nil {
                selector.moving = true
            } else if !event.isARepeat {
                selector.windowMode.toggle()
                selector.announce(selector.windowMode ? L("Pencere seçimi", "Pick a window") : L("Alan seçimi", "Pick an area"))
                selector.refresh()
            }
        case 123, 124, 125, 126:
            // Nudge the pointer for pixel-exact edges.
            let step: CGFloat = event.modifierFlags.contains(.shift) ? 10 : 1
            var p = NSEvent.mouseLocation
            switch keyCode {
            case 123: p.x -= step
            case 124: p.x += step
            case 125: p.y -= step
            default: p.y += step
            }
            let main = NSScreen.screens.first?.frame.height ?? 0
            CGWarpMouseCursorPosition(CGPoint(x: p.x, y: main - p.y))
            selector.mouse = p
            if selector.dragStart != nil, selector.dragScreen == screen, let screenLocal = selector.mouse(in: screen) {
                selector.drag(to: screenLocal, square: false, fromCentre: event.modifierFlags.contains(.option), in: bounds)
            }
            selector.refresh()
        default:
            switch event.charactersIgnoringModifiers?.lowercased() {
            case "c":
                guard let hex = selector.colourHex() else { return }
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(hex, forType: .string)
                // The picker stays open, so more colours can be picked or an area taken after.
                selector.show(note: L("\(hex) kopyalandı", "\(hex) copied"))
            case "p":
                selector.recallPrevious()
            case "r":
                let shapes = selector.shapes
                let index = shapes.firstIndex(of: selector.shape) ?? 0
                selector.setShape(shapes[(index + 1) % shapes.count])
            default:
                break
            }
        }
    }

    override func keyUp(with event: NSEvent) {
        if event.keyCode == 49 { selector.moving = false }
    }
}

extension NSColor {
    /// "#RRGGBB" in sRGB.
    convenience init?(hexString: String) {
        let digits = hexString.hasPrefix("#") ? String(hexString.dropFirst()) : hexString
        guard digits.count == 6, let value = UInt32(digits, radix: 16) else { return nil }
        self.init(srgbRed: CGFloat((value >> 16) & 0xFF) / 255, green: CGFloat((value >> 8) & 0xFF) / 255,
                  blue: CGFloat(value & 0xFF) / 255, alpha: 1)
    }
}

/// A short trail in ~/Library/Logs/Nabiz/screenshots.log, for when a capture doesn't start.
enum ShotLog {
    nonisolated static func write(_ line: String) {
        let folder = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0].appendingPathComponent("Logs/Nabiz", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("screenshots.log")
        let entry = "\(Date().formatted(.iso8601)) \(line)\n"
        trim(url)
        if let handle = try? FileHandle(forWritingTo: url) {
            handle.seekToEndOfFile()
            handle.write(Data(entry.utf8))
            try? handle.close()
        } else {
            try? Data(entry.utf8).write(to: url)
        }
    }

    /// Past 400 KB the log keeps only its newest 200 KB, from a line's start, so it never grows without end.
    nonisolated static func trim(_ url: URL, limit: Int = 400_000, keep: Int = 200_000) {
        guard let size = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? Int, size > limit,
              let data = try? Data(contentsOf: url) else { return }
        var tail = data.suffix(keep)
        if let newline = tail.firstIndex(of: 0x0A) { tail = tail[tail.index(after: newline)...] }
        try? Data(tail).write(to: url, options: .atomic)
    }
}
