// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit

/// Removing an app with what it left in ~/Library (settings, caches, saved windows, support files): everything is
/// listed with its size first and goes to the Trash, so a wrong choice can be put back. Apple's own apps, apps
/// outside the Applications folders, running apps and apps installed with administrator rights are left alone.
@MainActor
enum AppUninstaller {
    /// What would go, worked out before asking.
    struct Plan: Sendable {
        let app: URL
        let name: String
        let leftovers: [URL]
        let size: UInt64
    }

    /// Folders in ~/Library where an app keeps files named after its bundle id. Group Containers stay out: they are
    /// shared with an app's siblings, which may still be installed.
    nonisolated static let idFolders = ["Application Support", "Caches", "Preferences", "Preferences/ByHost", "Containers",
                                        "Saved Application State", "Logs", "HTTPStorages", "WebKit", "Cookies",
                                        "Application Scripts", "LaunchAgents"]
    /// Folders where many apps use their plain name instead ("~/Library/Application Support/Raycast").
    nonisolated static let nameFolders = ["Application Support", "Logs"]

    /// Why an app can't be removed here, or nil when it can.
    nonisolated static func blockReason(path: String, bundleID: String?, home: String, ownID: String?,
                                        writable: Bool) -> String? {
        guard let bundleID, !bundleID.isEmpty else { return L("Bu uygulamanın kimliği okunamadı.", "This app's identity couldn't be read.") }
        if bundleID.lowercased().hasPrefix("com.apple.") || path.hasPrefix("/System/") {
            return L("macOS'un kendi uygulamaları kaldırılamaz.", "macOS's own apps can't be removed.")
        }
        if bundleID == ownID { return L("Nabız kendini kaldıramaz; Finder'dan Çöp Sepeti'ne taşıyabilirsin.", "Nabız can't remove itself; drag it to the Trash in Finder.") }
        let roots = ["/Applications/", "\(home)/Applications/"]
        guard roots.contains(where: path.hasPrefix) else {
            return L("Yalnız Uygulamalar klasöründeki uygulamalar kaldırılır.", "Only apps in the Applications folder can be removed.")
        }
        guard writable else {
            return L("Bu uygulama yönetici izniyle kurulmuş. Finder'dan Çöp Sepeti'ne taşıyabilirsin.",
                     "This app was installed with administrator rights. You can move it to the Trash in Finder.")
        }
        return nil
    }

    /// Whether a file or folder name in ~/Library belongs to `id`: the id itself, the id with an extension
    /// ("com.foo.app.plist", ".savedState") or a helper under it ("com.foo.app.helper"). A name that belongs to
    /// another installed app more closely ("com.foo.app.pro" while Foo Pro is installed) isn't counted.
    nonisolated static func belongs(_ entry: String, to id: String, others: Set<String>) -> Bool {
        let lower = entry.lowercased()
        let me = id.lowercased()
        func matches(_ candidate: String) -> Bool { lower == candidate || lower.hasPrefix(candidate + ".") }
        guard matches(me) else { return false }
        return !others.contains { other in
            let other = other.lowercased()
            return other != me && other.hasPrefix(me + ".") && matches(other)
        }
    }

    /// Everything the app left in `library`, sorted by path.
    nonisolated static func leftovers(bundleID id: String, name: String, library: URL, others: Set<String>) -> [URL] {
        let manager = FileManager.default
        var found = Set<URL>()
        for folder in idFolders {
            let dir = library.appendingPathComponent(folder, isDirectory: true)
            for entry in (try? manager.contentsOfDirectory(atPath: dir.path)) ?? [] where belongs(entry, to: id, others: others) {
                found.insert(dir.appendingPathComponent(entry))
            }
        }
        // A plain name is only trusted when it is distinctive and no other installed app could share it.
        let plain = name.trimmingCharacters(in: .whitespaces)
        if plain.count >= 4, !plain.contains("/") {
            for folder in nameFolders {
                let url = library.appendingPathComponent(folder, isDirectory: true).appendingPathComponent(plain)
                if manager.fileExists(atPath: url.path) { found.insert(url) }
            }
        }
        return found.sorted { $0.path < $1.path }
    }

    nonisolated static func size(of url: URL) -> UInt64 {
        let keys: Set<URLResourceKey> = [.totalFileAllocatedSizeKey, .isDirectoryKey]
        guard let values = try? url.resourceValues(forKeys: keys) else { return 0 }
        guard values.isDirectory == true else { return UInt64(values.totalFileAllocatedSize ?? 0) }
        var total: UInt64 = 0
        let walker = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.totalFileAllocatedSizeKey],
                                                     options: [], errorHandler: { _, _ in true })
        while let file = walker?.nextObject() as? URL {
            total += UInt64((try? file.resourceValues(forKeys: [.totalFileAllocatedSizeKey]))?.totalFileAllocatedSize ?? 0)
        }
        return total
    }

    private static func isRunning(_ app: URL) -> NSRunningApplication? {
        NSWorkspace.shared.runningApplications.first { $0.bundleURL?.standardizedFileURL == app.standardizedFileURL }
    }

    /// From the launcher's ⌘K: works out what would go, asks, then moves it all to the Trash.
    static func uninstall(_ path: String) {
        let app = URL(fileURLWithPath: path)
        let bundle = Bundle(url: app)
        let id = bundle?.bundleIdentifier
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let writable = FileManager.default.isWritableFile(atPath: app.path)
            && FileManager.default.isWritableFile(atPath: app.deletingLastPathComponent().path)
        let name = FileManager.default.displayName(atPath: path).replacingOccurrences(of: ".app", with: "")
        if let reason = blockReason(path: path, bundleID: id, home: home, ownID: Bundle.main.bundleIdentifier, writable: writable) {
            tell(L("\(name) kaldırılamıyor", "\(name) can't be removed"), reason, reveal: writable ? nil : app)
            return
        }
        guard let id else { return }
        if let running = isRunning(app) {
            askToQuit(running, name: name)
            return
        }
        Monitor.panelActions.flash(L("Bakılıyor…", "Looking…"))
        let fileName = app.deletingPathExtension().lastPathComponent
        Task {
            let plan = await Task.detached(priority: .userInitiated) { () -> Plan in
                let others = Set(AppIndex.scan().compactMap { $0.path == path ? nil : Bundle(path: $0.path)?.bundleIdentifier })
                let library = URL(fileURLWithPath: home).appendingPathComponent("Library", isDirectory: true)
                let left = leftovers(bundleID: id, name: fileName, library: library, others: others)
                let total = ([app] + left).reduce(UInt64(0)) { $0 + size(of: $1) }
                return Plan(app: app, name: name, leftovers: left, size: total)
            }.value
            confirm(plan)
        }
    }

    private static func confirm(_ plan: Plan) {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let alert = NSAlert()
        alert.messageText = L("\(plan.name) kaldırılsın mı?", "Remove \(plan.name)?")
        var lines = [L("Uygulama ve geride bıraktıkları Çöp Sepeti'ne taşınır (\(Format.bytes(plan.size))). Çöp'ten geri alabilirsin.",
                       "The app and what it left behind go to the Trash (\(Format.bytes(plan.size))). You can put them back from there.")]
        if !plan.leftovers.isEmpty {
            lines.append("")
            let shown = plan.leftovers.prefix(8).map { $0.path.replacingOccurrences(of: home, with: "~") }
            lines += shown
            if plan.leftovers.count > shown.count {
                lines.append(L("ve \(plan.leftovers.count - shown.count) tane daha", "and \(plan.leftovers.count - shown.count) more"))
            }
        }
        alert.informativeText = lines.joined(separator: "\n")
        alert.addButton(withTitle: L("Çöp Sepeti'ne taşı", "Move to Trash"))
        alert.addButton(withTitle: L("Vazgeç", "Cancel"))
        alert.buttons.first?.hasDestructiveAction = true
        NSApp.activate()
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        // Checked again: the app may have been opened, or files moved, while the question was up.
        if let running = isRunning(plan.app) {
            askToQuit(running, name: plan.name)
            return
        }
        let items = ([plan.app] + plan.leftovers).filter { FileManager.default.fileExists(atPath: $0.path) }
        guard !items.isEmpty else { return }
        NSWorkspace.shared.recycle(items) { moved, error in
            MainActor.assumeIsolated {
                if error == nil {
                    Monitor.panelActions.flash(L("\(plan.name) kaldırıldı · \(Format.bytes(plan.size))", "\(plan.name) removed · \(Format.bytes(plan.size))"))
                } else {
                    Log.storage.error("uninstall: moved \(moved.count, privacy: .public) of \(items.count, privacy: .public) items to the Trash")
                    tell(L("Bazı dosyalar taşınamadı", "Some files couldn't be moved"),
                         L("\(moved.count)/\(items.count) öğe Çöp Sepeti'ne taşındı.", "\(moved.count) of \(items.count) items went to the Trash."),
                         reveal: nil)
                }
                AppIndex.shared.refreshIfNeeded()
            }
        }
    }

    private static func askToQuit(_ running: NSRunningApplication, name: String) {
        let alert = NSAlert()
        alert.messageText = L("\(name) açık", "\(name) is open")
        alert.informativeText = L("Kaldırmadan önce uygulamadan çık, sonra yeniden dene.", "Quit the app before removing it, then try again.")
        alert.addButton(withTitle: L("Çık", "Quit"))
        alert.addButton(withTitle: L("Vazgeç", "Cancel"))
        NSApp.activate()
        if alert.runModal() == .alertFirstButtonReturn { running.terminate() }
    }

    private static func tell(_ title: String, _ text: String, reveal: URL?) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        alert.addButton(withTitle: L("Tamam", "OK"))
        if reveal != nil { alert.addButton(withTitle: L("Finder'da göster", "Show in Finder")) }
        NSApp.activate()
        if alert.runModal() == .alertSecondButtonReturn, let reveal { NSWorkspace.shared.activateFileViewerSelecting([reveal]) }
    }
}
