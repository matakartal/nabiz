// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import ApplicationServices
import Observation

/// Other apps' open windows, for switching to one from the launcher. Read in the background each time the launcher
/// opens, never while it is closed: asking every app over Accessibility can stall on a busy one.
@MainActor
@Observable
final class WindowSwitcher {
    static let shared = WindowSwitcher()

    struct Window: Identifiable, Equatable, Sendable {
        let pid: pid_t
        let appName: String
        let appPath: String?
        let title: String
        /// Which of the app's windows with this same title, so two "Untitled" windows stay apart.
        let index: Int
        /// The window itself, whatever its title: the Accessibility element's hash (equal elements hash alike), or
        /// the window server's number without Accessibility.
        let number: Int
        let minimized: Bool

        /// Not the title: a tab or a page changing it while the launcher is open must not lose the selection.
        var id: String { "window:\(pid):\(number)" }
    }

    /// One running app, as the background reader needs it.
    struct App: Sendable {
        let pid: pid_t
        let name: String
        let path: String?
    }

    private(set) var windows: [Window] = []
    @ObservationIgnored private var reading = false

    func refresh() {
        guard Prefs.bool(Prefs.launcherWindows), !reading else { return }
        reading = true
        let trusted = AXIsProcessTrusted()
        let own = ProcessInfo.processInfo.processIdentifier
        let apps = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && $0.processIdentifier != own }
            .map { App(pid: $0.processIdentifier, name: $0.localizedName ?? "", path: $0.bundleURL?.path) }
        Task {
            let found = await Task.detached(priority: .userInitiated) {
                let order = Self.frontToBack()
                return Self.ordered(trusted ? Self.readAX(apps) : Self.readCG(apps), appOrder: order)
            }.value
            windows = found
            reading = false
        }
    }

    /// Brings the window forward. Without Accessibility only its app can be brought forward, so it says how to allow it.
    func bringForward(_ window: Window) {
        guard let app = NSRunningApplication(processIdentifier: window.pid), !app.isTerminated else {
            Monitor.panelActions.flash(L("\(window.appName) artık açık değil", "\(window.appName) isn't open any more"))
            return
        }
        guard AXIsProcessTrusted() else {
            Self.activate(app)
            Monitor.panelActions.flash(L("Pencereyi seçmek için: Sistem Ayarları → Gizlilik → Erişilebilirlik → Nabız",
                                         "To pick the window: System Settings → Privacy → Accessibility → Nabız"))
            return
        }
        let pid = window.pid, title = window.title, index = window.index, number = window.number
        Task {
            let raised = await Task.detached(priority: .userInitiated) { Self.raise(pid: pid, number: number, title: title, index: index) }.value
            Self.activate(app)
            if !raised { Monitor.panelActions.flash(L("Pencere bulunamadı", "Couldn't find that window")) }
        }
    }

    /// macOS may ignore `activate()` from an app that isn't in front; opening the app again always brings it forward.
    private static func activate(_ app: NSRunningApplication) {
        guard let url = app.bundleURL else {
            app.activate()
            return
        }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    // MARK: Reading (off the main thread)

    /// Apps in the order their front windows are stacked, front first.
    nonisolated private static func frontToBack() -> [pid_t] {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        var order: [pid_t] = []
        for info in list where (info[kCGWindowLayer as String] as? Int) == 0 {
            guard let pid = (info[kCGWindowOwnerPID as String] as? Int).map(pid_t.init), !order.contains(pid) else { continue }
            order.append(pid)
        }
        return order
    }

    /// Every standard window of each app, with its title, over Accessibility.
    nonisolated private static func readAX(_ apps: [App]) -> [Window] {
        apps.flatMap { app -> [Window] in
            let element = AXUIElementCreateApplication(app.pid)
            // A hung app would otherwise hold the list for the default six seconds.
            AXUIElementSetMessagingTimeout(element, 0.25)
            var seen: [String: Int] = [:]
            return axWindows(element).compactMap { window -> Window? in
                guard string(window, kAXSubroleAttribute) == (kAXStandardWindowSubrole as String) else { return nil }
                let title = string(window, kAXTitleAttribute) ?? ""
                let index = seen[title, default: 0]
                seen[title] = index + 1
                return Window(pid: app.pid, appName: app.name, appPath: app.path, title: title, index: index,
                              number: Int(bitPattern: CFHash(window)), minimized: bool(window, kAXMinimizedAttribute))
            }
        }
    }

    /// Without Accessibility: the windows on screen, one per app when titles can't be read (they need screen
    /// recording permission).
    nonisolated private static func readCG(_ apps: [App]) -> [Window] {
        let byPID = Dictionary(apps.map { ($0.pid, $0) }, uniquingKeysWith: { first, _ in first })
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        var seen: [String: Int] = [:]
        return list.compactMap { info -> Window? in
            guard (info[kCGWindowLayer as String] as? Int) == 0,
                  let pid = (info[kCGWindowOwnerPID as String] as? Int).map(pid_t.init), let app = byPID[pid],
                  let boundsInfo = info[kCGWindowBounds as String] as? [String: Any],
                  let bounds = CGRect(dictionaryRepresentation: boundsInfo as CFDictionary), bounds.width > 40, bounds.height > 40
            else { return nil }
            let title = info[kCGWindowName as String] as? String ?? ""
            let key = "\(pid):\(title)"
            let index = seen[key, default: 0]
            seen[key] = index + 1
            // Untitled windows of one app can't be told apart: the app once is enough.
            if title.isEmpty && index > 0 { return nil }
            let number = info[kCGWindowNumber as String] as? Int ?? index
            return Window(pid: pid, appName: app.name, appPath: app.path, title: title, index: index, number: number, minimized: false)
        }
    }

    /// Front apps first, each app's windows in its own order, minimised windows last.
    nonisolated static func ordered(_ windows: [Window], appOrder: [pid_t]) -> [Window] {
        let rank = Dictionary(appOrder.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        return windows.enumerated().sorted { a, b in
            if a.element.minimized != b.element.minimized { return !a.element.minimized }
            let x = rank[a.element.pid] ?? Int.max, y = rank[b.element.pid] ?? Int.max
            return x != y ? x < y : a.offset < b.offset
        }.map(\.element)
    }

    /// Finds the window again (it may have moved in the app's list since it was read, or been renamed) and raises it.
    nonisolated private static func raise(pid: pid_t, number: Int, title: String, index: Int) -> Bool {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.5)
        let windows = axWindows(app)
        let titles = windows.map { string($0, kAXTitleAttribute) ?? "" }
        // The same window by identity first; by title and place when it was read without Accessibility.
        guard let position = windows.firstIndex(where: { Int(bitPattern: CFHash($0)) == number })
                ?? pick(titles: titles, title: title, index: index) else { return false }
        let window = windows[position]
        if bool(window, kAXMinimizedAttribute) { AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanFalse) }
        AXUIElementPerformAction(window, kAXRaiseAction as CFString)
        AXUIElementSetAttributeValue(window, kAXMainAttribute as CFString, kCFBooleanTrue)
        AXUIElementSetAttributeValue(app, kAXFrontmostAttribute as CFString, kCFBooleanTrue)
        return true
    }

    /// The `index`th window with this title; the first with it when there are fewer now.
    nonisolated static func pick(titles: [String], title: String, index: Int) -> Int? {
        let matches = titles.indices.filter { titles[$0] == title }
        guard !matches.isEmpty else { return nil }
        return matches[min(index, matches.count - 1)]
    }

    nonisolated private static func axWindows(_ element: AXUIElement) -> [AXUIElement] {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXWindowsAttribute as CFString, &value) == .success else { return [] }
        return value as? [AXUIElement] ?? []
    }

    nonisolated private static func string(_ element: AXUIElement, _ attribute: String) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
        return value as? String
    }

    nonisolated private static func bool(_ element: AXUIElement, _ attribute: String) -> Bool {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return false }
        return (value as? Bool) ?? false
    }
}

extension LauncherModel {
    /// "windows", "pencere": every open window.
    static func asksForWindows(_ query: String) -> Bool {
        let word = Fuzzy.fold(query)
        // Four letters: "win" alone is still the window commands (left half, centre…).
        guard word.count >= 4 else { return false }
        return ["windows", "pencereler", "acik pencereler", "open windows"].contains { $0.hasPrefix(word) }
    }

    func windowItem(_ window: WindowSwitcher.Window) -> LauncherItem {
        LauncherItem(id: window.id, icon: window.appPath.map { .app($0) } ?? .symbol("macwindow"),
                     title: window.title.isEmpty ? window.appName : window.title,
                     subtitle: window.title.isEmpty || window.title == window.appName ? nil : window.appName,
                     accessory: window.minimized ? L("Küçültülmüş", "Minimised") : L("Açık pencere", "Open window"),
                     primaryTitle: L("Öne getir", "Bring forward"),
                     primary: { [weak self] in
                         self?.close()
                         WindowSwitcher.shared.bringForward(window)
                     },
                     remember: false)
    }
}
