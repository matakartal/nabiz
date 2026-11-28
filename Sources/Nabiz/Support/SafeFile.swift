// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation
import UserNotifications

/// What to do with a saved file Nabız can't read (damaged, written by a newer version, or encrypted with a key that's
/// gone): move it aside before anything is saved, so the next save never replaces what the user had.
enum SafeFile {
    /// Moves `file` next to itself as `name.unreadable-<time>`, never over an earlier copy. Returns where it went, or
    /// nil when there was nothing to move or it couldn't be moved (then the caller must not save over it).
    @discardableResult
    static func setAside(_ file: URL, now: Date = Date()) -> URL? {
        let manager = FileManager.default
        guard manager.fileExists(atPath: file.path) else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let base = "\(file.lastPathComponent).unreadable-\(formatter.string(from: now))"
        let folder = file.deletingLastPathComponent()
        var target = folder.appendingPathComponent(base)
        var number = 2
        while manager.fileExists(atPath: target.path) {
            target = folder.appendingPathComponent("\(base)-\(number)")
            number += 1
        }
        do {
            try manager.moveItem(at: file, to: target)
            Log.storage.error("\(file.lastPathComponent, privacy: .public) couldn't be read; kept as \(target.lastPathComponent, privacy: .public)")
            return target
        } catch {
            Log.storage.fault("\(file.lastPathComponent, privacy: .public) couldn't be read nor moved aside (\(error.localizedDescription, privacy: .public)); not saving over it")
            return nil
        }
    }

    /// Tells the user once that a file was kept aside, so an empty list doesn't look like their data is gone.
    @MainActor
    static func tellKeptAside(_ what: String, at copy: URL) {
        // Tests and command-line runs have no app bundle, and the notification centre needs one.
        guard Bundle.main.bundleIdentifier != nil, Bundle.main.bundleURL.pathExtension == "app" else { return }
        let content = UNMutableNotificationContent()
        content.title = L("\(what) açılamadı", "\(what) couldn't be opened")
        content.body = L("Eski dosya silinmedi, şurada duruyor: \(copy.lastPathComponent) (Application Support/Nabiz).",
                         "The old file wasn't deleted; it's kept as \(copy.lastPathComponent) (Application Support/Nabiz).")
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "kept-aside-\(copy.lastPathComponent)",
                                                                     content: content, trigger: nil))
    }
}
