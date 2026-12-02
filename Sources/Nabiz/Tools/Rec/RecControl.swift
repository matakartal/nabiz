// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import AVFoundation
import ScreenCaptureKit
import SwiftUI

/// Starting and stopping a recording: a bar at the bottom of the screen (like macOS's ⌘⇧5) to pick the whole
/// screen, a window or an area and the sound; a 3-2-1 countdown; a red dot and the time in the menu bar while it
/// runs (click it, or press the shortcut again, to stop); then the editor opens.
@MainActor
enum RecControl {
    enum Target: String, CaseIterable, Identifiable {
        case screen, window, area
        var id: String { rawValue }
        var title: String {
            switch self {
            case .screen: L("Tüm ekran", "Whole screen")
            case .window: L("Pencere", "Window")
            case .area: L("Alan", "Area")
            }
        }
        var symbol: String {
            switch self {
            case .screen: "display"
            case .window: "macwindow"
            case .area: "rectangle.dashed"
            }
        }
    }

    private static var bar: NSPanel?
    private static var countdown: NSPanel?
    private static var outline: NSPanel?
    private static var indicator: NSStatusItem?
    private static var ticker: Timer?
    /// Set by ⎋ (or the shortcut again) while a countdown runs.
    private static var countdownCancelled = false
    private static var stopping = false
    /// What the last recording was started with, for "record again".
    private static var lastStart: (screen: NSScreen, rect: CGRect?, window: CGWindowID?)?
    static let options = RecOptions()

    /// The shortcut and the launcher: open the bar, or stop if a recording is running (or cancel its countdown).
    static func toggle() {
        if countdown != nil { cancelCountdown(); return }
        if RecRecorder.shared.isRecording { stop(); return }
        // Still starting or saving the last one: a new one waits until that's done.
        if RecRecorder.shared.busy { return }
        if bar != nil { closeBar(); return }
        guard ScreenAccess.granted else { ScreenAccess.ask(for: .area); return }
        showBar()
    }

    // MARK: The bar

    private static func showBar() {
        Monitor.panelActions.close()
        LauncherPanel.shared.close()
        let panel = KeyPanel()
        panel.level = .statusBar
        panel.contentViewController = NSHostingController(rootView: RecBarView(options: options))
        panel.useMenuMaterial()
        panel.layoutIfNeeded()
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main ?? NSScreen.screens[0]
        let size = panel.contentViewController?.view.fittingSize ?? NSSize(width: 520, height: 52)
        let end = NSRect(x: screen.visibleFrame.midX - size.width / 2, y: screen.visibleFrame.minY + 48, width: size.width, height: size.height)
        let still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        panel.setFrame(still ? end : end.offsetBy(dx: 0, dy: -14), display: true)
        panel.alphaValue = 0
        panel.onClose = { bar = nil; RecPicker.close() }
        // Clicks on the picker (Nabız's own windows) mustn't close the bar.
        panel.keepsOpenOnClick = { _ in true }
        panel.present()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = still ? 0.12 : 0.26
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.3, 1)
            panel.animator().setFrame(end, display: true)
            panel.animator().alphaValue = 1
        }
        bar = panel
        RecPicker.show(options.target)
    }

    static func closeBar() {
        bar?.orderOut(nil)
        bar = nil
        RecPicker.close()
    }

    /// A target picked in the bar: the picker on screen switches with it, like ⌘⇧5.
    static func choose(_ target: Target) {
        options.target = target
        RecPicker.show(target)
    }

    /// The bar's record button: the whole screen with the pointer, or the area on screen.
    static func begin() {
        switch options.target {
        case .screen:
            let screen = RecPicker.hoveredScreen ?? NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main ?? NSScreen.screens[0]
            record(screen: screen, rect: nil, window: nil)
        case .area:
            guard let (screen, rect) = RecPicker.areaOnScreen() else { return }
            record(screen: screen, rect: rect, window: nil)
        case .window:
            Monitor.panelActions.flash(L("Kaydetmek için bir pencereye tıkla", "Click a window to record it"))
        }
    }

    /// Starts after the picker: asks for the camera first if it's on, then counts down.
    static func record(screen: NSScreen, rect: CGRect?, window: CGWindowID?) {
        closeBar()
        options.save()
        Task {
            if options.camera, !(await RecCamera.allowed()) {
                options.camera = false
                Monitor.panelActions.flash(L("Kamera izni yok", "No camera access"))
            }
            // Without the permission the microphone would fail the whole recording; ask first, explain if refused.
            if options.microphone {
                let status = AVCaptureDevice.authorizationStatus(for: .audio)
                let allowed = status == .notDetermined ? await AVCaptureDevice.requestAccess(for: .audio) : status == .authorized
                guard allowed else { explain(RecError.noMicrophoneAccess); return }
            }
            count(on: screen, rect: rect, window: window)
        }
    }

    static func cancelCountdown() { countdownCancelled = true }

    // MARK: Countdown

    private static func count(on screen: NSScreen, rect: CGRect?, window: CGWindowID?) {
        let area = rect ?? CGRect(origin: .zero, size: screen.frame.size)
        // The area in global (bottom-left) coordinates.
        let global = NSRect(x: screen.frame.minX + area.minX, y: screen.frame.maxY - area.maxY, width: area.width, height: area.height)
        lastStart = (screen, rect, window)
        Task {
            let seconds = Prefs.int(Prefs.recCountdown)
            if seconds > 0 {
                guard await countDown(over: global, from: seconds, step: .milliseconds(seconds > 3 ? 1000 : 800)) else { return }
            }
            do {
                try await RecRecorder.shared.start(screen: screen, rect: rect, window: window, wholeApp: window != nil && options.wholeApp,
                                                  sound: options.sound, microphone: options.microphone, camera: options.camera)
                showRecording(global: global, whole: rect == nil || (window != nil && options.wholeApp))
            } catch {
                ShotLog.write("recording failed: \(error)")
                explain(error)
            }
        }
    }

    /// A big number counting down over `global` (bottom-left coordinates), one per `step`; gone when it returns.
    /// Recordings count 3-2-1; the timed screenshot counts from 5. ⎋ cancels: then it returns false.
    @discardableResult
    static func countDown(over global: NSRect, from start: Int, step: Duration, caption: String? = nil) async -> Bool {
        let state = RecCountdownState()
        state.number = start
        state.caption = caption
        countdownCancelled = false
        let panel = NSPanel(contentRect: global, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .screenSaver
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentViewController = NSHostingController(rootView: RecCountdownView(state: state))
        panel.setFrame(global, display: true)
        panel.orderFrontRegardless()
        countdown = panel
        // ⎋ anywhere: a global monitor for other apps (with Accessibility access), a local one for Nabız's own.
        let escape: (NSEvent) -> Void = { event in
            if event.keyCode == 53 { MainActor.assumeIsolated { RecControl.cancelCountdown() } }
        }
        var monitors: [Any] = []
        if let global = NSEvent.addGlobalMonitorForEvents(matching: .keyDown, handler: escape) { monitors.append(global) }
        if let local = NSEvent.addLocalMonitorForEvents(matching: .keyDown, handler: { event in
            escape(event)
            return event.keyCode == 53 ? nil : event
        }) { monitors.append(local) }
        defer {
            monitors.forEach(NSEvent.removeMonitor)
            panel.orderOut(nil)
            if countdown === panel { countdown = nil }
        }
        let slices = 10
        for n in stride(from: start, through: 1, by: -1) {
            state.number = n
            for _ in 0..<slices {
                if countdownCancelled { return false }
                try? await Task.sleep(for: step / slices)
            }
        }
        return !countdownCancelled
    }

    /// Why a recording didn't start, in words; and the privacy page to open when a permission is missing.
    static func failure(_ error: Error, screenAllowed: Bool, microphoneWanted: Bool, microphoneAllowed: Bool) -> (text: String, pane: String?) {
        let declined = (error as NSError).domain == SCStreamErrorDomain && (error as NSError).code == SCStreamError.userDeclined.rawValue
        if !screenAllowed || declined {
            return (L("Nabız'ın ekran kaydı izni yok. Gizlilik ve Güvenlik → Ekran Kaydı'nda Nabız'ı aç.",
                      "Nabız isn't allowed to record the screen. Turn Nabız on in Privacy & Security → Screen Recording."), "Privacy_ScreenCapture")
        }
        if microphoneWanted, !microphoneAllowed || (error as? RecError) == .noMicrophoneAccess {
            return (RecError.noMicrophoneAccess.errorDescription ?? "", "Privacy_Microphone")
        }
        return (sentence(describe(error)), nil)
    }

    /// An error in a few plain words, starting lower-case so it reads inside a sentence.
    static func describe(_ error: Error) -> String {
        let text = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        let ns = error as NSError
        // A full disk shows up as a writer error with a cryptic code; say it plainly.
        if ns.code == AVError.diskFull.rawValue || ns.code == NSFileWriteOutOfSpaceError || (ns.domain == NSPOSIXErrorDomain && ns.code == 28) {
            return RecError.lowDisk.errorDescription ?? text
        }
        guard let head = text.first else { return text }
        return head.lowercased() + text.dropFirst()
    }

    private static func sentence(_ text: String) -> String {
        guard let head = text.first else { return text }
        return head.uppercased() + text.dropFirst()
    }

    private static func explain(_ error: Error) {
        let wanted = options.microphone
        let reason = failure(error, screenAllowed: ScreenAccess.granted, microphoneWanted: wanted,
                             microphoneAllowed: AVCaptureDevice.authorizationStatus(for: .audio) == .authorized)
        let alert = NSAlert()
        alert.messageText = L("Kayıt başlamadı", "Recording didn't start")
        alert.informativeText = reason.text
        if reason.pane != nil { alert.addButton(withTitle: L("Gizlilik ayarlarını aç", "Open Privacy Settings")) }
        alert.addButton(withTitle: L("Tamam", "OK"))
        NSApp.activate()
        let response = alert.runModal()
        if let pane = reason.pane, response == .alertFirstButtonReturn,
           let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") {
            NSWorkspace.shared.open(url)
        }
    }

    /// For an AI app over MCP: a 3-2-1 that says an AI app is about to record (⎋ refuses it), then the same red
    /// indicator and outline as always, so a recording never starts unseen.
    static func recordNow(screen: NSScreen, rect: CGRect?, window: CGWindowID?, sound: Bool, microphone: Bool, camera: Bool) async throws {
        guard !RecRecorder.shared.isRecording, !RecRecorder.shared.busy, countdown == nil else { throw RecError.busy }
        closeBar()
        let area = rect ?? CGRect(origin: .zero, size: screen.frame.size)
        let global = NSRect(x: screen.frame.minX + area.minX, y: screen.frame.maxY - area.maxY, width: area.width, height: area.height)
        let what = microphone || camera ? L("ekranı ve seni", "the screen and you") : L("ekranı", "the screen")
        guard await countDown(over: global, from: 3, step: .milliseconds(800),
                              caption: L("Bir yapay zekâ uygulaması \(what) kaydedecek  ·  ⎋ engeller", "An AI app is about to record \(what)  ·  ⎋ stops it"))
        else { throw RecError.cancelled }
        lastStart = (screen, rect, window)
        try await RecRecorder.shared.start(screen: screen, rect: rect, window: window, sound: sound, microphone: microphone, camera: camera)
        showRecording(global: global, whole: rect == nil)
    }

    /// Stops and hands the recording back (for MCP); the editor opens only when asked.
    static func stopNow(openEditor: Bool) async -> RecMeta? {
        clearIndicator()
        guard let meta = await RecRecorder.shared.stop() else { return nil }
        if openEditor { RecEditor.show(meta) }
        return meta
    }

    // MARK: While recording

    private static func showRecording(global: NSRect, whole: Bool) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.target = RecStopTarget.shared
        item.button?.action = #selector(RecStopTarget.clicked)
        // A click stops; a right-click (or ⌃-click) offers pause, record again and discard.
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        item.button?.toolTip = L("Kaydı durdur · sağ tık: duraklat, yeniden kaydet, sil", "Stop recording · right-click: pause, record again, discard")
        item.button?.setAccessibilityLabel(L("Ekran kaydı", "Screen recording"))
        indicator = item
        updateIndicator()
        let timer = Timer(timeInterval: 0.5, repeats: true) { _ in MainActor.assumeIsolated { updateIndicator() } }
        RunLoop.main.add(timer, forMode: .common)
        ticker = timer
        // A thin frame around a recorded area (left out of the recording itself).
        if !whole {
            let panel = NSPanel(contentRect: global.insetBy(dx: -3, dy: -3), styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered, defer: false)
            panel.level = .statusBar
            panel.backgroundColor = .clear
            panel.isOpaque = false
            panel.ignoresMouseEvents = true
            panel.hasShadow = false
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
            panel.contentView = NSHostingView(rootView: RoundedRectangle(cornerRadius: 4)
                .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                .foregroundStyle(Color.red.opacity(0.8)))
            panel.orderFrontRegardless()
            outline = panel
        }
    }

    private static func updateIndicator() {
        guard let button = indicator?.button, RecRecorder.shared.isRecording else { return }
        let seconds = Int(RecRecorder.shared.elapsed)
        let paused = RecRecorder.shared.isPaused
        let title = NSMutableAttributedString(string: paused ? "❚❚ " : "● ",
                                              attributes: [.foregroundColor: paused ? NSColor.secondaryLabelColor : NSColor.systemRed,
                                                           .font: NSFont.systemFont(ofSize: paused ? 10 : 12, weight: .bold)])
        title.append(NSAttributedString(string: String(format: "%d:%02d", seconds / 60, seconds % 60),
                                        attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)]))
        button.attributedTitle = title
        button.setAccessibilityValue(paused ? L("Duraklatıldı, \(seconds) saniye", "Paused, \(seconds) seconds")
                                            : L("Kaydediliyor, \(seconds) saniye", "Recording, \(seconds) seconds"))
    }

    /// The menu bar item's menu: pause or resume, stop, record again, discard.
    static func showMenu() {
        guard let item = indicator, RecRecorder.shared.isRecording else { return }
        let menu = NSMenu()
        let add = { (title: String, action: Selector) in
            let entry = NSMenuItem(title: title, action: action, keyEquivalent: "")
            entry.target = RecStopTarget.shared
            menu.addItem(entry)
        }
        add(RecRecorder.shared.isPaused ? L("Devam et", "Resume") : L("Duraklat", "Pause"), #selector(RecStopTarget.togglePause))
        add(L("Durdur ve düzenle", "Stop and edit"), #selector(RecStopTarget.stop))
        menu.addItem(.separator())
        add(L("Silip yeniden kaydet…", "Discard and record again…"), #selector(RecStopTarget.restart))
        add(L("Kaydı sil…", "Discard recording…"), #selector(RecStopTarget.discard))
        item.menu = menu
        item.button?.performClick(nil)
        item.menu = nil
    }

    static func togglePause() {
        if RecRecorder.shared.isPaused { RecRecorder.shared.resume() } else { RecRecorder.shared.pause() }
        updateIndicator()
    }

    /// Throws the running recording away, after asking; with `again`, the same screen, window or area counts down
    /// and records afresh.
    static func discard(again: Bool) {
        guard RecRecorder.shared.isRecording else { return }
        let wasPaused = RecRecorder.shared.isPaused
        RecRecorder.shared.pause()
        let alert = NSAlert()
        alert.messageText = again ? L("Bu kayıt silinip yeniden başlasın mı?", "Discard this recording and start again?")
                                  : L("Bu kayıt silinsin mi?", "Discard this recording?")
        alert.informativeText = L("Şimdiye kadar kaydedilen \(RecFormat.duration(RecRecorder.shared.elapsed)) silinir.",
                                  "The \(RecFormat.duration(RecRecorder.shared.elapsed)) recorded so far will be deleted.")
        alert.addButton(withTitle: again ? L("Sil ve yeniden kaydet", "Discard and Record Again") : L("Sil", "Discard"))
        alert.addButton(withTitle: L("Vazgeç", "Cancel"))
        alert.buttons.first?.hasDestructiveAction = true
        NSApp.activate()
        guard alert.runModal() == .alertFirstButtonReturn, RecRecorder.shared.isRecording else {
            if !wasPaused { RecRecorder.shared.resume() }
            updateIndicator()
            return
        }
        clearIndicator()
        let start = lastStart
        Task {
            await RecRecorder.shared.discard()
            if again, let start { count(on: start.screen, rect: start.rect, window: start.window) }
        }
    }

    static func stop() { stop(because: nil) }

    /// Stops (by hand, or on its own because of `reason`) and opens the editor, saying first if something went wrong.
    static func stop(because reason: Error?) {
        clearIndicator()
        // The writer, a limit and a click can all ask at once: the first one stops it.
        guard RecRecorder.shared.isRecording, !stopping else { return }
        stopping = true
        Task {
            let meta = await RecRecorder.shared.stop(because: reason)
            stopping = false
            if let note = RecRecorder.shared.stopNote { Monitor.panelActions.flash(note) }
            guard let meta else {
                if RecRecorder.shared.stopNote == nil { Monitor.panelActions.flash(L("Kayıt boş", "Nothing was recorded")) }
                return
            }
            RecEditor.show(meta)
        }
    }

    private static func clearIndicator() {
        ticker?.invalidate()
        ticker = nil
        if let indicator { NSStatusBar.system.removeStatusItem(indicator) }
        indicator = nil
        outline?.orderOut(nil)
        outline = nil
    }
}

/// The status item's action needs an Objective-C target.
final class RecStopTarget: NSObject {
    @MainActor static let shared = RecStopTarget()
    @MainActor @objc func stop() { RecControl.stop() }
    @MainActor @objc func togglePause() { RecControl.togglePause() }
    @MainActor @objc func restart() { RecControl.discard(again: true) }
    @MainActor @objc func discard() { RecControl.discard(again: false) }

    @MainActor @objc func clicked() {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true { RecControl.showMenu() } else { RecControl.stop() }
    }
}

/// What the bar is set to; remembered between recordings.
@MainActor
@Observable
final class RecOptions {
    var target: RecControl.Target
    var sound: Bool
    var microphone: Bool
    var camera: Bool
    /// In window mode: every window of the clicked window's app, not just that one.
    var wholeApp: Bool

    init() {
        let defaults = UserDefaults.standard
        target = RecControl.Target(rawValue: defaults.string(forKey: "rec.target") ?? "") ?? .area
        sound = defaults.object(forKey: "rec.sound") as? Bool ?? true
        microphone = defaults.bool(forKey: "rec.microphone")
        camera = defaults.bool(forKey: "rec.camera")
        wholeApp = defaults.bool(forKey: "rec.wholeApp")
    }

    func save() {
        let defaults = UserDefaults.standard
        defaults.set(target.rawValue, forKey: "rec.target")
        defaults.set(sound, forKey: "rec.sound")
        defaults.set(microphone, forKey: "rec.microphone")
        defaults.set(camera, forKey: "rec.camera")
        defaults.set(wholeApp, forKey: "rec.wholeApp")
    }

    /// The microphone comes through ScreenCaptureKit from macOS 15.
    var microphoneAvailable: Bool {
        if #available(macOS 15.0, *) { return true }
        return false
    }
}

/// The recording bar, in Nabız's own look: frosted, 28-point controls, thin dividers, the chosen target lit with a
/// soft highlight that slides between them, the accent only for what's on and for the one main action.
struct RecBarView: View {
    @Bindable var options: RecOptions
    @Namespace private var selection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: Theme.Spacing.xs) {
            BarButton(symbol: "xmark", help: L("Kapat  ⎋", "Close  ⎋")) { RecControl.closeBar() }
            divider
            HStack(spacing: 2) {
                ForEach(RecControl.Target.allCases) { target in
                    targetButton(target)
                }
            }
            divider
            ShotToolButton(symbol: options.sound ? "speaker.wave.2" : "speaker.slash", help: L("Bilgisayarın sesi", "The Mac's sound"),
                           active: options.sound) { options.sound.toggle() }
            ShotToolButton(symbol: options.microphone ? "mic" : "mic.slash",
                           help: options.microphoneAvailable ? L("Mikrofon", "Microphone") : L("Mikrofon için macOS 15 gerekir", "The microphone needs macOS 15"),
                           active: options.microphone) { options.microphone.toggle() }
                .disabled(!options.microphoneAvailable)
                .opacity(options.microphoneAvailable ? 1 : 0.4)
            ShotToolButton(symbol: options.camera ? "video" : "video.slash", help: L("Kamera, köşede", "Camera, in a corner"),
                           active: options.camera) { options.camera.toggle() }
            divider
            ZStack {
            if options.target == .window {
                HStack(spacing: Theme.Spacing.xs) {
                    ShotToolButton(symbol: options.wholeApp ? "square.stack.3d.up.fill" : "square.stack.3d.up",
                                   help: L("Uygulamanın tüm pencereleri", "Every window of the app"),
                                   active: options.wholeApp) { options.wholeApp.toggle(); options.save() }
                    Text(options.wholeApp ? L("Bir uygulamaya tıkla", "Click an app") : L("Bir pencereye tıkla", "Click a window"))
                        .font(Theme.body).foregroundStyle(Theme.textMuted)
                        .lineLimit(1)
                }
                .frame(height: 28)
                .transition(.opacity)
            } else {
                Button { RecControl.begin() } label: {
                    HStack(spacing: Theme.Spacing.xs + 2) {
                        Image(systemName: "record.circle").font(.system(size: 13, weight: .semibold))
                        Text(L("Kaydet", "Record")).font(Theme.bodyStrong)
                        Text(verbatim: "↩").font(Theme.small).opacity(0.75)
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, Theme.Spacing.m)
                    .frame(height: 28)
                    .background(Theme.accent, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.defaultAction)
                .transition(.opacity)
            }
            }
            // One width for both, so the bar never jumps.
            .frame(width: 136)
        }
        .animation(reduceMotion ? nil : .spring(duration: 0.28, bounce: 0.12), value: options.target)
        .padding(Theme.Spacing.s)
        .fixedSize()
        .onExitCommand { RecControl.closeBar() }
        .appearanceRoot(opaqueFill: Theme.surface)
    }

    private var divider: some View {
        Rectangle().fill(Theme.hairline).frame(width: 1, height: 18).padding(.horizontal, Theme.Spacing.xs)
    }

    private func targetButton(_ target: RecControl.Target) -> some View {
        let chosen = options.target == target
        return Button { RecControl.choose(target) } label: {
            HStack(spacing: Theme.Spacing.xs + 2) {
                Image(systemName: target.symbol).font(.system(size: 13))
                    .foregroundStyle(chosen ? Theme.accent : Theme.textMuted)
                Text(target.title).font(chosen ? Theme.bodyStrong : Theme.body)
                    .foregroundStyle(chosen ? Theme.text : Theme.textMuted)
            }
            .padding(.horizontal, Theme.Spacing.s + 2)
            .frame(height: 28)
            .background {
                if chosen {
                    RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Theme.hover)
                        .matchedGeometryEffect(id: "target", in: selection)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

@MainActor
@Observable
final class RecCountdownState {
    var number = 3
    var caption: String?
}

struct RecCountdownView: View {
    let state: RecCountdownState

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Color.black.opacity(0.25)
            VStack(spacing: Theme.Spacing.m) {
                Text(verbatim: "\(state.number)")
                    .font(.system(size: 96, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .frame(width: 168, height: 168)
                    .background(.ultraThinMaterial, in: Circle())
                    .contentTransition(reduceMotion ? .identity : .numericText(countsDown: true))
                    .animation(reduceMotion ? nil : .spring(duration: 0.35), value: state.number)
                Text(verbatim: state.caption ?? L("⎋ vazgeçer", "⎋ cancels"))
                    .font(Theme.bodyStrong)
                    .foregroundStyle(.white)
                    .padding(.horizontal, Theme.Spacing.m)
                    .padding(.vertical, Theme.Spacing.xs + 2)
                    .background(.ultraThinMaterial, in: Capsule())
            }
            .environment(\.colorScheme, .dark)
            .accessibilityElement(children: .combine)
        }
    }
}
