// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import ScreenCaptureKit
import SwiftUI

/// A scrolling capture: the picked area is taken again and again while the page under it scrolls (Nabız scrolls
/// it in small steps when it may control the Mac, else the user does), and the frames are joined where they
/// overlap. ↩ or Done finishes, ⎋ cancels; it also stops at the page's end, after 30 screens or 20,000 pixels,
/// and when two frames don't overlap, keeping what was joined so far.
@MainActor
final class ShotScroller {
    private static var current: ShotScroller?

    static let maxFrames = 30
    static let maxHeight = 20_000

    @Observable
    final class State {
        var screens = 1
        var automatic = true
        var message: String?
    }

    private let rect: CGRect
    private let screen: NSScreen
    private let scale: CGFloat
    private let done: (CGImage, CGFloat) -> Void
    private let state = State()
    private var pieces: [CGImage] = []
    private var last: GrayFrame?
    private var task: Task<Void, Never>?
    private var outline: NSPanel?
    private var controls: NSPanel?
    private var filter: SCContentFilter?
    private var finished = false

    /// `rect` is in points from `screen`'s top-left.
    static func start(rect: CGRect, screen: NSScreen, done: @escaping (CGImage, CGFloat) -> Void) {
        current?.stop(keep: false)
        let scroller = ShotScroller(rect: rect, screen: screen, done: done)
        current = scroller
        scroller.run()
    }

    private init(rect: CGRect, screen: NSScreen, done: @escaping (CGImage, CGFloat) -> Void) {
        self.rect = rect
        self.screen = screen
        scale = screen.backingScaleFactor
        self.done = done
        state.automatic = Paster.isTrusted
    }

    /// The area in global AppKit coordinates.
    private var globalRect: NSRect {
        NSRect(x: screen.frame.minX + rect.minX, y: screen.frame.maxY - rect.maxY, width: rect.width, height: rect.height)
    }

    private func run() {
        showOutline()
        showControls()
        task = Task { [weak self] in await self?.loop() }
    }

    private func loop() async {
        filter = await makeFilter()
        if state.automatic {
            // Scroll events go to the window under the pointer.
            let main = NSScreen.screens.first?.frame.height ?? 0
            CGWarpMouseCursorPosition(CGPoint(x: globalRect.midX, y: main - globalRect.midY))
        }
        guard let first = await capture(), let gray = GrayFrame(first) else {
            stop(keep: false)
            Monitor.panelActions.flash(L("Ekran okunamadı", "Couldn't read the screen"))
            return
        }
        pieces = [first]
        last = gray
        var height = first.height, still = 0, direction: Int32 = -1, flipped = false
        while !Task.isCancelled && pieces.count < Self.maxFrames && height < Self.maxHeight {
            if state.automatic {
                await scroll(by: rect.height * 0.5, direction: direction)
                try? await Task.sleep(for: .milliseconds(320))
            } else {
                try? await Task.sleep(for: .milliseconds(280))
            }
            guard !Task.isCancelled, let image = await capture(), let next = GrayFrame(image), let previous = last else { break }
            let offset = await Task.detached(priority: .userInitiated) { ShotStitch.offset(previous, next) }.value
            guard let offset else {
                state.message = L("Sayfa çok hızlı kaydı; buraya kadarı alındı", "The page moved too far; kept what was captured")
                break
            }
            if offset == 0 {
                still += 1
                // Nothing moved: the page's end, or (right at the start) scrolling the other way round.
                if state.automatic && still >= 2 {
                    if pieces.count == 1 && !flipped { direction = -direction; flipped = true; still = 0; continue }
                    break
                }
                continue
            }
            still = 0
            let piece = CGRect(x: 0, y: image.height - offset, width: image.width, height: offset)
            guard let part = image.cropping(to: piece) else { break }
            pieces.append(part)
            last = next
            height += offset
            state.screens = pieces.count
        }
        if !Task.isCancelled { stop(keep: true) }
    }

    /// Small wheel steps add up to `points`, so pages that ease their scrolling keep up.
    private func scroll(by points: CGFloat, direction: Int32) async {
        let steps = 6
        let each = Int32((points / CGFloat(steps)).rounded())
        for _ in 0..<steps {
            CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: each * direction, wheel2: 0, wheel3: 0)?
                .post(tap: .cghidEventTap)
            try? await Task.sleep(for: .milliseconds(16))
        }
    }

    /// The display, without the outline and the controls.
    private func makeFilter() async -> SCContentFilter? {
        guard let content = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true),
              let number = ShotArea.displayID(screen),
              let display = content.displays.first(where: { $0.displayID == number }) else { return nil }
        let own = Set([outline, controls].compactMap { $0.flatMap { CGWindowID(exactly: $0.windowNumber) } })
        return SCContentFilter(display: display, excludingWindows: content.windows.filter { own.contains($0.windowID) })
    }

    private func capture() async -> CGImage? {
        guard let filter else { return nil }
        let config = SCStreamConfiguration()
        config.sourceRect = rect
        config.width = max(Int((rect.width * scale).rounded()), 1)
        config.height = max(Int((rect.height * scale).rounded()), 1)
        config.showsCursor = false
        config.captureResolution = .best
        do {
            return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
        } catch {
            ShotLog.write("scrolling capture failed: \(error)")
            return nil
        }
    }

    /// Ends it: the joined picture goes on (when kept), the outline and controls go away.
    func stop(keep: Bool) {
        guard !finished else { return }
        finished = true
        task?.cancel()
        outline?.orderOut(nil)
        controls?.orderOut(nil)
        outline = nil
        controls = nil
        if Self.current === self { Self.current = nil }
        if let message = state.message { Monitor.panelActions.flash(message) }
        guard keep, let joined = ShotStitch.join(pieces) else { return }
        ShotLog.write("scrolling capture \(pieces.count) frames, \(joined.height) px")
        done(joined, scale)
    }

    // MARK: Windows

    private func showOutline() {
        let frame = globalRect.insetBy(dx: -3, dy: -3)
        let panel = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.contentView = NSHostingView(rootView: RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous)
            .strokeBorder(Theme.accent, style: StrokeStyle(lineWidth: 2, dash: [6, 4])))
        panel.setFrame(frame, display: true)
        panel.orderFrontRegardless()
        outline = panel
    }

    private func showControls() {
        let size = NSSize(width: 340, height: 44)
        let visible = screen.visibleFrame
        // Under the area, or above it when there's no room.
        var origin = NSPoint(x: globalRect.midX - size.width / 2, y: globalRect.minY - size.height - 12)
        if origin.y < visible.minY { origin.y = min(globalRect.maxY + 12, visible.maxY - size.height) }
        if origin.y < visible.minY || globalRect.insetBy(dx: -12, dy: -12).intersects(NSRect(origin: origin, size: size)) {
            origin.y = visible.minY + 12
        }
        origin.x = min(max(origin.x, visible.minX + 8), visible.maxX - size.width - 8)
        let panel = ShotScrollPanel(contentRect: NSRect(origin: origin, size: size), styleMask: [.borderless, .nonactivatingPanel],
                                    backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = NSHostingView(rootView: ShotScrollControls(state: state,
                                                                      done: { [weak self] in self?.stop(keep: true) },
                                                                      cancel: { [weak self] in self?.stop(keep: false) }))
        panel.orderFrontRegardless()
        panel.makeKey()
        controls = panel
    }
}

/// Takes ↩ and ⎋ without bringing Nabız to the front.
final class ShotScrollPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

struct ShotScrollControls: View {
    let state: ShotScroller.State
    let done: () -> Void
    let cancel: () -> Void

    var body: some View {
        HStack(spacing: Theme.Spacing.m) {
            Image(systemName: "arrow.up.and.down.text.horizontal").foregroundStyle(Theme.accent).accessibilityHidden(true)
            Text(state.automatic ? L("Kaydırılıyor · \(state.screens) ekran", "Scrolling · \(state.screens) screens")
                                 : L("Sayfayı kaydır · \(state.screens) ekran", "Scroll the page · \(state.screens) screens"))
                .font(Theme.body).monospacedDigit().foregroundStyle(Theme.text).lineLimit(1)
            Spacer(minLength: 0)
            Button(L("Vazgeç", "Cancel"), action: cancel).keyboardShortcut(.cancelAction)
            Button(L("Bitti", "Done"), action: done).keyboardShortcut(.defaultAction)
        }
        .controlSize(.small)
        .padding(.horizontal, Theme.Spacing.m)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(MenuMaterial().clipShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)))
        .appearanceRoot(opaqueFill: Theme.surface)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L("Kayan ekran görüntüsü", "Scrolling capture"))
    }
}
