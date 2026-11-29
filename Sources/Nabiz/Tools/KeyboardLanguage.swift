// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import Carbon
import Observation
import SwiftUI

/// One of the keyboard languages (input sources) turned on in System Settings → Keyboard.
struct InputSource: Identifiable, Equatable, Sendable {
    /// "com.apple.keylayout.Turkish".
    let id: String
    /// "Turkish Q", as macOS names it in the user's language.
    let name: String
    /// "TR", "EN": the first language it types.
    let short: String
}

/// The keyboard language follows the app: each app gets back the one you last typed in it, or the one you pinned for
/// it, and a small label says which when it changes. Only which app had which keyboard is kept, on this Mac; nothing
/// typed is read. A password field's forced ABC is never learned. Off by default.
@MainActor
@Observable
final class KeyboardLanguage {
    static let shared = KeyboardLanguage()

    private(set) var sources: [InputSource] = []
    /// Apps pinned to a keyboard: bundle id → source id.
    var rules: [String: String] {
        didSet { UserDefaults.standard.set(rules, forKey: Self.rulesKey) }
    }
    /// The keyboard last typed with in each app.
    private(set) var learned: [String: String] {
        didSet { UserDefaults.standard.set(learned, forKey: Self.learnedKey) }
    }

    @ObservationIgnored private var appObserver: NSObjectProtocol?
    @ObservationIgnored private var sourceObserver: NSObjectProtocol?
    @ObservationIgnored private var listObserver: NSObjectProtocol?
    /// A switch Nabız made itself: its notification isn't the user choosing.
    @ObservationIgnored private var expected: String?
    /// The one before the current, for "Switch keyboard".
    @ObservationIgnored private var previous: String?
    @ObservationIgnored private var hud: BarPanel?
    @ObservationIgnored private var hideHUD: Task<Void, Never>?

    private static let rulesKey = "inputRules", learnedKey = "inputLearned"
    private static let own = Bundle.main.bundleIdentifier ?? "app.nabiz.menubar"

    private init() {
        rules = UserDefaults.standard.dictionary(forKey: Self.rulesKey) as? [String: String] ?? [:]
        learned = UserDefaults.standard.dictionary(forKey: Self.learnedKey) as? [String: String] ?? [:]
        sources = Self.list()
        // Kept up to date even while off: the launcher's keyboard commands use the list too.
        listObserver = DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name(kTISNotifyEnabledKeyboardInputSourcesChanged as String), object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { KeyboardLanguage.shared.sources = KeyboardLanguage.list() }
        }
    }

    func update() {
        let on = Prefs.bool(Prefs.inputPerApp)
        if on && appObserver == nil { start() } else if !on && appObserver != nil { stop() }
        updateSwitchKey()
    }

    // MARK: One key

    @ObservationIgnored private var keyMonitors: [Any] = []
    @ObservationIgnored private var watchedKey = ""
    /// When the switch key went down with nothing else held; a tap is it coming up again soon, with no key between.
    @ObservationIgnored private var downAt: Date?
    /// The first of two taps; the second within 0.4 s switches.
    @ObservationIgnored private var firstTap: Date?

    /// Right ⌘ or right ⌥ tapped twice alone switches the keyboard (Caps Lock is the Hyper key's to watch).
    private func updateSwitchKey() {
        let key = Prefs.string(Prefs.inputSwitchKey)
        let wanted = ["rightCommand", "rightOption"].contains(key) && AXIsProcessTrusted() ? key : ""
        guard wanted != watchedKey else { return }
        keyMonitors.forEach(NSEvent.removeMonitor)
        keyMonitors = []
        watchedKey = wanted
        downAt = nil
        guard !wanted.isEmpty else { return }
        let mask: NSEvent.EventTypeMask = [.flagsChanged, .keyDown, .leftMouseDown, .rightMouseDown]
        if let global = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { event in
            let type = event.type, flags = event.modifierFlags
            // keyCode exists only on key events; asking a click for it throws and the click is lost.
            let code = type == .flagsChanged || type == .keyDown ? event.keyCode : 0
            MainActor.assumeIsolated { KeyboardLanguage.shared.key(type, code: code, flags: flags) }
        }) { keyMonitors.append(global) }
        // Nabız's own windows (Settings) don't reach the global monitor.
        if let local = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { event in
            let type = event.type, flags = event.modifierFlags
            // keyCode exists only on key events; asking a click for it throws and the click is lost.
            let code = type == .flagsChanged || type == .keyDown ? event.keyCode : 0
            MainActor.assumeIsolated { KeyboardLanguage.shared.key(type, code: code, flags: flags) }
            return event
        }) { keyMonitors.append(local) }
    }

    /// A tap of the switch key; the second one in a row switches. One tap alone does nothing, so the key stays usable.
    func tapped() {
        if let firstTap, Date().timeIntervalSince(firstTap) < 0.4 {
            self.firstTap = nil
            switchKeyboard()
        } else {
            firstTap = Date()
        }
    }

    private func key(_ type: NSEvent.EventType, code: UInt16, flags: NSEvent.ModifierFlags) {
        guard type == .flagsChanged else {
            downAt = nil
            firstTap = nil
            return
        }
        let (wantedCode, modifier): (Int, NSEvent.ModifierFlags) = watchedKey == "rightOption" ? (kVK_RightOption, .option) : (kVK_RightCommand, .command)
        guard Int(code) == wantedCode else {
            downAt = nil
            firstTap = nil
            return
        }
        let held = flags.intersection(.deviceIndependentFlagsMask).subtracting([.capsLock, .function, .numericPad])
        if held == modifier {
            downAt = Date()
        } else if held.isEmpty, let downAt, Date().timeIntervalSince(downAt) < 0.4 {
            self.downAt = nil
            tapped()
        } else {
            downAt = nil
        }
    }

    private func start() {
        appObserver = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification,
                                                                        object: nil, queue: .main) { note in
            let bundle = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier
            MainActor.assumeIsolated { KeyboardLanguage.shared.activated(bundle) }
        }
        sourceObserver = DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String), object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { KeyboardLanguage.shared.changed() }
        }
    }

    private func stop() {
        if let appObserver { NSWorkspace.shared.notificationCenter.removeObserver(appObserver) }
        if let sourceObserver { DistributedNotificationCenter.default().removeObserver(sourceObserver) }
        appObserver = nil
        sourceObserver = nil
    }

    // MARK: Following the app

    private func activated(_ bundle: String?) {
        guard let bundle, bundle != Self.own else { return }
        let fallback = Prefs.string(Prefs.inputDefault)
        guard let wanted = Self.choice(for: bundle, rules: rules, learned: Prefs.bool(Prefs.inputLearn) ? learned : [:],
                                       fallback: fallback.isEmpty ? nil : fallback, available: Set(sources.map(\.id))),
              wanted != Self.currentID() else { return }
        select(wanted, announce: Prefs.bool(Prefs.inputHUD))
    }

    private func changed() {
        let current = Self.currentID()
        if let expected, expected == current {
            self.expected = nil
            return
        }
        expected = nil
        // A password field switches to ABC on its own and back after; that's not a choice to remember.
        guard Prefs.bool(Prefs.inputLearn), !IsSecureEventInputEnabled(), let current,
              let bundle = NSWorkspace.shared.frontmostApplication?.bundleIdentifier, bundle != Self.own,
              sources.contains(where: { $0.id == current }) else { return }
        if learned[bundle] != current { learned[bundle] = current }
    }

    /// What an app should get: its pin, else what was last typed there, else the keyboard for new apps; only one
    /// that is still turned on in System Settings.
    nonisolated static func choice(for bundle: String, rules: [String: String], learned: [String: String], fallback: String?,
                                   available: Set<String>) -> String? {
        [rules[bundle], learned[bundle], fallback].compactMap { $0 }.first { available.contains($0) }
    }

    func forgetLearned() { learned = [:] }

    // MARK: Switching

    /// Switches to a keyboard; `announce` shows its name by the text cursor for a moment.
    func select(_ id: String, announce: Bool) {
        guard let source = Self.source(id) else { return }
        let before = Self.currentID()
        expected = id
        guard TISSelectInputSource(source) == noErr else {
            expected = nil
            return
        }
        if before != id { previous = before }
        if announce, let input = sources.first(where: { $0.id == id }) { showHUD(input) }
    }

    /// Back to the keyboard used before this one, else the next one turned on.
    func switchKeyboard() {
        let current = Self.currentID()
        let target = previous.flatMap { id in sources.first { $0.id == id && id != current } }
            ?? sources.firstIndex { $0.id == current }.map { sources[($0 + 1) % sources.count] }
            ?? sources.first
        guard let target else { return }
        select(target.id, announce: true)
    }

    // MARK: The label

    private func showHUD(_ source: InputSource) {
        let panel = hud ?? BarPanel()
        panel.ignoresMouseEvents = true
        hud = panel
        let point = Self.caret() ?? {
            let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
            let visible = screen?.visibleFrame ?? .zero
            return NSPoint(x: visible.midX, y: visible.minY + visible.height / 5)
        }()
        panel.show(InputSourceLabel(source: source), near: point)
        hideHUD?.cancel()
        hideHUD = Task { [weak panel] in
            try? await Task.sleep(for: .seconds(1.2))
            guard !Task.isCancelled else { return }
            panel?.orderOut(nil)
        }
    }

    /// Where the text cursor is (AppKit coordinates), when the app in front tells.
    private static func caret() -> NSPoint? {
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier else { return nil }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.1)
        var focused: CFTypeRef?, range: CFTypeRef?, bounds: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else { return nil }
        let element = unsafeDowncast(focused, to: AXUIElement.self)
        AXUIElementSetMessagingTimeout(element, 0.1)
        guard AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &range) == .success, let range,
              AXUIElementCopyParameterizedAttributeValue(element, kAXBoundsForRangeParameterizedAttribute as CFString, range, &bounds) == .success,
              let bounds, CFGetTypeID(bounds) == AXValueGetTypeID() else { return nil }
        var rect = CGRect.zero
        guard AXValueGetValue(unsafeDowncast(bounds, to: AXValue.self), .cgRect, &rect), rect.height > 0 else { return nil }
        let appKit = WindowMover.flip(rect)
        return NSPoint(x: appKit.midX, y: appKit.maxY)
    }

    // MARK: Text Input Sources

    nonisolated static func currentID() -> String? {
        guard let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue() else { return nil }
        return string(source, kTISPropertyInputSourceID)
    }

    /// The keyboards turned on in System Settings that can be picked, in its order.
    nonisolated static func list() -> [InputSource] {
        let filter = [kTISPropertyInputSourceCategory as String: kTISCategoryKeyboardInputSource as String,
                      kTISPropertyInputSourceIsSelectCapable as String: true] as CFDictionary
        guard let array = TISCreateInputSourceList(filter, false)?.takeRetainedValue() else { return [] }
        return (0..<CFArrayGetCount(array)).compactMap { index -> InputSource? in
            guard let pointer = CFArrayGetValueAtIndex(array, index) else { return nil }
            let source = Unmanaged<TISInputSource>.fromOpaque(pointer).takeUnretainedValue()
            guard let id = string(source, kTISPropertyInputSourceID) else { return nil }
            let name = string(source, kTISPropertyLocalizedName) ?? id
            return InputSource(id: id, name: name, short: short(languages: languages(source), id: id))
        }
    }

    /// "TR" from the first language a keyboard types; a few letters of its id when it names none.
    nonisolated static func short(languages: [String], id: String) -> String {
        if let first = languages.first, !first.isEmpty {
            return String(first.split(separator: "-").first ?? Substring(first)).uppercased()
        }
        return String((id.split(separator: ".").last ?? "").prefix(3)).uppercased()
    }

    nonisolated private static func source(_ id: String) -> TISInputSource? {
        let filter = [kTISPropertyInputSourceID as String: id] as CFDictionary
        guard let array = TISCreateInputSourceList(filter, false)?.takeRetainedValue(), CFArrayGetCount(array) > 0,
              let pointer = CFArrayGetValueAtIndex(array, 0) else { return nil }
        return Unmanaged<TISInputSource>.fromOpaque(pointer).takeUnretainedValue()
    }

    nonisolated private static func string(_ source: TISInputSource, _ key: CFString) -> String? {
        guard let value = TISGetInputSourceProperty(source, key) else { return nil }
        return Unmanaged<CFString>.fromOpaque(value).takeUnretainedValue() as String
    }

    nonisolated private static func languages(_ source: TISInputSource) -> [String] {
        guard let value = TISGetInputSourceProperty(source, kTISPropertyInputSourceLanguages) else { return [] }
        return Unmanaged<CFArray>.fromOpaque(value).takeUnretainedValue() as? [String] ?? []
    }

    /// macOS's own "Automatically switch to a document's input source" also changes keyboards; the two would argue.
    static var systemSwitchesToo: Bool {
        let properties = UserDefaults(suiteName: "com.apple.HIToolbox")?.dictionary(forKey: "AppleGlobalTextInputProperties")
        return (properties?["TextInputGlobalPropertyPerContextInput"] as? Int) == 1
    }

    // MARK: Launcher

    /// "Keyboard: Turkish Q" for each keyboard, and "Switch keyboard".
    func launcherItems(close: @escaping @MainActor () -> Void) -> [LauncherItem] {
        guard sources.count > 1 else { return [] }
        let current = Self.currentID()
        var items = [LauncherItem(id: "kbd:switch", icon: .symbol("keyboard"), title: L("Klavye dilini değiştir", "Switch keyboard"),
                                  accessory: L("Klavye", "Keyboard"), primaryTitle: L("Değiştir", "Switch"),
                                  primary: {
                                      close()
                                      KeyboardLanguage.shared.switchKeyboard()
                                  })]
        for source in sources {
            items.append(LauncherItem(id: "kbd:\(source.id)", icon: .symbol("keyboard"), title: L("Klavye: \(source.name)", "Keyboard: \(source.name)"),
                                      subtitle: source.id == current ? L("şu an", "now") : nil,
                                      accessory: source.short, primaryTitle: L("Seç", "Choose"),
                                      primary: {
                                          close()
                                          KeyboardLanguage.shared.select(source.id, announce: true)
                                      }))
        }
        return items
    }
}

/// The keyboard's name in a small label, like macOS's own when you switch.
private struct InputSourceLabel: View {
    let source: InputSource

    var body: some View {
        HStack(spacing: Theme.Spacing.s) {
            Text(verbatim: source.short).font(Theme.smallStrong).monospacedDigit()
                .padding(.horizontal, Theme.Spacing.xs)
                .background(Theme.hover, in: RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous))
            Text(verbatim: source.name).font(Theme.body)
        }
        .foregroundStyle(Theme.text)
        .padding(.horizontal, Theme.Spacing.m)
        .padding(.vertical, Theme.Spacing.s)
        .fixedSize()
        .accessibilityElement(children: .combine)
    }
}
