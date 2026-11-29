// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import ScreenCaptureKit

/// What screenshots and recordings leave out: password managers, the apps kept out of the clipboard history,
/// notification banners and Nabız itself. Shared by the recorder and the AI apps' screenshot tool.
enum ScreenPrivacy {
    /// Notification banners and Notification Center.
    static let notificationApps = ["com.apple.notificationcenterui", "com.apple.UserNotificationCenter"]

    /// Bundle IDs of apps whose windows are never captured unless the user picks that window on purpose.
    static func privateBundles(includeNotifications: Bool) -> Set<String> {
        var bundles = Set(ClipboardHistory.defaultExcluded)
            .union(Prefs.string(Prefs.clipboardExcluded).split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) })
        if includeNotifications { bundles.formUnion(notificationApps) }
        bundles.remove("")
        return bundles
    }

    static func isPrivate(bundle: String?) -> Bool {
        guard let bundle else { return false }
        return privateBundles(includeNotifications: false).contains(bundle)
    }

    /// The apps in `content` to leave out of a capture: always Nabız, and the private ones when `hidePrivate`.
    static func excludedApps(in content: SCShareableContent, hidePrivate: Bool) -> [SCRunningApplication] {
        let own = ProcessInfo.processInfo.processIdentifier
        let bundles = hidePrivate ? privateBundles(includeNotifications: true) : []
        return content.applications.filter { $0.processID == own || bundles.contains($0.bundleIdentifier) }
    }
}
