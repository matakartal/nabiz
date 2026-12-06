// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation
import ServiceManagement

/// "Open at login" points at the copy that turned it on. When that copy moves or goes (a test build, an older install),
/// macOS starts a stale or second Nabız at login, so the copy in Applications takes the login item over once.
@MainActor
enum LoginItem {
    private static let pathKey = "loginItem.path"

    static var isOn: Bool { SMAppService.mainApp.status == .enabled }

    static func set(_ on: Bool) throws {
        if on {
            try SMAppService.mainApp.register()
            UserDefaults.standard.set(Bundle.main.bundlePath, forKey: pathKey)
        } else {
            try SMAppService.mainApp.unregister()
            UserDefaults.standard.removeObject(forKey: pathKey)
        }
    }

    /// At launch: if login is on and this installed copy isn't the one it was turned on from, register this one.
    static func follow() {
        let path = Bundle.main.bundlePath
        let installed = path.hasPrefix("/Applications/")
            || path.hasPrefix(FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications").path + "/")
        guard installed, isOn, UserDefaults.standard.string(forKey: pathKey) != path else { return }
        try? SMAppService.mainApp.unregister()
        try? set(true)
    }
}
