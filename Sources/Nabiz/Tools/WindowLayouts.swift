// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import ApplicationServices
import Observation

/// A window position of the user's own: a share of the screen ("left 70%"), for the window in front or for one app.
/// Layouts that share a set name are applied together ("Code": Xcode left two thirds, Simulator right third).
struct WindowLayout: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    /// Percent of the usable screen, measured from the top left.
    var x = 0
    var y = 0
    var width = 50
    var height = 100
    /// A bundle id: place this app's window (opening the app if needed) instead of the one in front.
    var app: String?
    /// Layouts with the same set name also run together as "Set: name".
    var set = ""

    var commandID: String { "layout:\(id.uuidString)" }

    var appName: String? {
        guard let app, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app) else { return nil }
        return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
    }

    /// Where it goes as shares of the screen from the top left, kept on the screen.
    var unit: CGRect {
        let share: (Int) -> CGFloat = { CGFloat(min(max($0, 0), 100)) / 100 }
        let w = share(width), h = share(height)
        return CGRect(x: min(share(x), 1 - w), y: min(share(y), 1 - h), width: w, height: h)
    }

    /// The frame on a screen whose usable area (AppKit coordinates, bottom-left origin) is `v`.
    func frame(in v: CGRect, gap: CGFloat = 0) -> CGRect { WindowAction.frame(unit, in: v, gap: gap) }

    static var presets: [WindowLayout] { [
        WindowLayout(name: L("Sol üçte iki", "Left two thirds"), x: 0, y: 0, width: 67, height: 100),
        WindowLayout(name: L("Sağ üçte iki", "Right two thirds"), x: 33, y: 0, width: 67, height: 100),
        WindowLayout(name: L("Sol üst çeyrek", "Top left quarter"), x: 0, y: 0, width: 50, height: 50),
        WindowLayout(name: L("Sağ üst çeyrek", "Top right quarter"), x: 50, y: 0, width: 50, height: 50),
        WindowLayout(name: L("Sol alt çeyrek", "Bottom left quarter"), x: 0, y: 50, width: 50, height: 50),
        WindowLayout(name: L("Sağ alt çeyrek", "Bottom right quarter"), x: 50, y: 50, width: 50, height: 50),
        WindowLayout(name: L("Ortada geniş", "Wide centre"), x: 10, y: 5, width: 80, height: 90),
    ] }
}

@MainActor
@Observable
final class WindowLayouts {
    static let shared = WindowLayouts()
    private static let key = "windowLayouts"

    var layouts: [WindowLayout] = [] {
        didSet { save() }
    }

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let saved = SavedList.decode(WindowLayout.self, from: data, key: Self.key) { layouts = saved }
    }

    private func save() {
        UserDefaults.standard.set(try? JSONEncoder().encode(layouts), forKey: Self.key)
    }

    /// Set names in the order they first appear.
    var sets: [String] {
        var seen: [String] = []
        for layout in layouts {
            let name = layout.set.trimmingCharacters(in: .whitespaces)
            if !name.isEmpty && !seen.contains(name) { seen.append(name) }
        }
        return seen
    }

    func add(_ layout: WindowLayout) { layouts.append(layout) }

    func remove(_ id: UUID) { layouts.removeAll { $0.id == id } }

    func apply(_ layout: WindowLayout) {
        guard Paster.isTrusted else {
            Paster.requestTrust()
            return
        }
        if let bundle = layout.app {
            Self.withWindow(of: bundle) { window in
                if let window { Self.place(window, layout) } else {
                    Monitor.panelActions.flash(L("\(layout.appName ?? bundle) penceresi bulunamadı", "No \(layout.appName ?? bundle) window"))
                }
            }
        } else if let window = WindowMover.frontWindow() {
            Self.place(window, layout)
        } else {
            NSSound.beep()
        }
    }

    func applySet(_ name: String) {
        let members = layouts.filter { $0.set.trimmingCharacters(in: .whitespaces) == name }
        guard !members.isEmpty else { return }
        // App windows first, the front-window ones last (they act on whatever ends up in front).
        for layout in members.sorted(by: { ($0.app == nil ? 1 : 0) < ($1.app == nil ? 1 : 0) }) { apply(layout) }
        Monitor.panelActions.flash(L("Düzen: \(name)", "Set: \(name)"))
    }

    // MARK: Accessibility

    /// The app's main window; opens the app first and waits up to 5 s for a window when it isn't running.
    private static func withWindow(of bundle: String, _ body: @escaping @MainActor (AXUIElement?) -> Void) {
        if let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundle).first,
           let window = WindowMover.focusedWindow(of: running.processIdentifier) {
            body(window)
            return
        }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) else { body(nil); return }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        NSWorkspace.shared.openApplication(at: url, configuration: configuration) { _, _ in
            Task { @MainActor in
                for _ in 0..<25 {
                    if let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundle).first,
                       let window = WindowMover.focusedWindow(of: running.processIdentifier) {
                        body(window)
                        return
                    }
                    try? await Task.sleep(for: .milliseconds(200))
                }
                body(nil)
            }
        }
    }

    private static func place(_ window: AXUIElement, _ layout: WindowLayout) {
        guard let current = WindowMover.frame(of: window), let screen = WindowMover.screen(of: current) else { return }
        WindowMover.move(window, from: current, to: layout.frame(in: screen.visibleFrame, gap: WindowMover.gap), unit: layout.unit)
    }
}
