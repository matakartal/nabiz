// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import UniformTypeIdentifiers

/// One file with everything you set up: settings, snippets, quicklinks, shortcuts, aliases, window layouts, AI
/// commands, schedules and notes. Save it, move it to another Mac, load it there. Optionally a daily copy goes to
/// iCloud Drive. The clipboard history, caches and sign-ins are never included.
@MainActor
enum Backup {
    static let fileExtension = "nabizbackup"
    private static let lastKey = "lastAutoBackup"
    /// Not worth carrying to another Mac, or private to this one.
    private static let skipped: Set<String> = ["rateCache", "aiAlertLog", "notifyLog", "launcherRecents", lastKey, "lastAutoBackupFailure", "currentNote",
                                               "NSWindow Frame", "bluetoothAsked", "crashReports"]

    static var lastAutoBackup: Date? { UserDefaults.standard.object(forKey: lastKey) as? Date }

    /// iCloud Drive's own folder, when iCloud Drive is on.
    static var iCloudFolder: URL? {
        let drive = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs")
        guard FileManager.default.fileExists(atPath: drive.path) else { return nil }
        return drive.appendingPathComponent(L("Nabız Yedekleri", "Nabiz Backups"))
    }

    static func data() -> Data? {
        guard let domain = Bundle.main.bundleIdentifier,
              let defaults = UserDefaults.standard.persistentDomain(forName: domain) else { return nil }
        let settings = defaults.filter { key, _ in !skipped.contains(key) && !key.hasPrefix("NS") }
        let notes = (try? JSONEncoder().encode(NoteStore.shared.notes)) ?? Data()
        let marks = (try? JSONEncoder().encode(ReadingMarkStore.shared.marks)) ?? Data()
        let bookmarks = (try? JSONEncoder().encode(ReadingMarkStore.shared.bookmarks)) ?? Data()
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        let file: [String: Any] = ["format": 1, "app": version, "created": Date(), "settings": settings, "notes": notes,
                                   "readingMarks": marks, "readingBookmarks": bookmarks]
        return try? PropertyListSerialization.data(fromPropertyList: file, format: .binary, options: 0)
    }

    static var fileName: String {
        "Nabiz-\(Date().formatted(.iso8601.year().month().day())).\(fileExtension)"
    }

    /// Asks where, then saves; says whether a backup was written.
    @discardableResult
    static func saveAs() -> Bool {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = fileName
        panel.allowedContentTypes = [UTType(filenameExtension: fileExtension) ?? .data]
        NSApp.activate()
        guard panel.runModal() == .OK, let url = panel.url else { return false }
        guard let data = data(), (try? data.write(to: url, options: .atomic)) != nil else {
            Monitor.panelActions.flash(L("Yedek yazılamadı", "Couldn't write the backup"))
            return false
        }
        Monitor.panelActions.flash(L("Yedeklendi", "Backed up"))
        return true
    }

    /// Why the last daily backup didn't get written, until one does.
    static var lastFailure: String? { UserDefaults.standard.string(forKey: failureKey) }
    private static let failureKey = "lastAutoBackupFailure"
    /// Asked every second: a failing backup is tried again hourly, not every tick.
    private static var attemptedAt: Date?

    /// Once a day into iCloud Drive, keeping the last ten. The date only moves on once the file is written.
    static func autoBackupIfNeeded() {
        guard Prefs.bool(Prefs.autoBackup) else { return }
        if let last = lastAutoBackup, Date().timeIntervalSince(last) < 20 * 3600 { return }
        if let attemptedAt, Date().timeIntervalSince(attemptedAt) < 3600 { return }
        attemptedAt = Date()
        do {
            guard let folder = iCloudFolder else { throw BackupError(L("iCloud Drive kapalı", "iCloud Drive is off")) }
            guard let data = data() else { throw BackupError(L("ayarlar okunamadı", "couldn't read the settings")) }
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try data.write(to: folder.appendingPathComponent(fileName), options: .atomic)
            UserDefaults.standard.set(Date(), forKey: lastKey)
            UserDefaults.standard.removeObject(forKey: failureKey)
            let old = ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
                .filter { $0.pathExtension == fileExtension }
                .sorted { $0.lastPathComponent > $1.lastPathComponent }
                .dropFirst(10)
            old.forEach { try? FileManager.default.removeItem(at: $0) }
        } catch {
            UserDefaults.standard.set((error as? BackupError)?.text ?? error.localizedDescription, forKey: failureKey)
        }
    }

    private struct BackupError: Error {
        let text: String
        init(_ text: String) { self.text = text }
    }

    /// Asks for a file, says what will change, loads it and restarts Nabız so everything reads it.
    static func restore() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: fileExtension) ?? .data]
        panel.directoryURL = iCloudFolder
        NSApp.activate()
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let data = try? Data(contentsOf: url),
              let file = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let settings = file["settings"] as? [String: Any] else {
            alert(L("Bu bir Nabız yedeği değil.", "This isn't a Nabız backup."), "")
            return
        }
        let opensAI = protectedChanges(by: settings)
        let notes = (file["notes"] as? Data).flatMap { try? JSONDecoder().decode([Note].self, from: $0) } ?? []
        let created = (file["created"] as? Date)?.formatted(date: .abbreviated, time: .shortened) ?? "?"
        let confirm = NSAlert()
        confirm.messageText = L("Yedek yüklensin mi?", "Load this backup?")
        confirm.informativeText = L("\(created) tarihli yedek. Ayarlar, parçacıklar, bağlantılar, kısayollar ve yerleşimler bu yedektekilerle değişir; \(notes.count) not mevcut notlarına eklenir (aynı notun yenisi kalır). Nabız sonra yeniden açılır.",
                                    "Backup from \(created). Settings, snippets, quicklinks, shortcuts and layouts are replaced by the backup's; its \(notes.count) notes are added to yours (the newer copy of the same note stays). Nabız then restarts.")
        confirm.addButton(withTitle: L("Yükle", "Load"))
        confirm.addButton(withTitle: L("Vazgeç", "Cancel"))
        if !opensAI.isEmpty {
            // A backup someone shared could open this Mac to AI apps or loosen what stays private; that takes a tick
            // of its own, off by default.
            confirm.showsSuppressionButton = true
            confirm.informativeText += L("\n\nBu yedek AI izinlerini ya da gizlilik ayarlarını da değiştiriyor: AI uygulamaları Mac'te işlem yapabilir, betiklerini çalıştırabilir, ekranı ya da panoyu okuyabilir; şifre uygulamalarından kopyalananlar pano geçmişine girebilir. Kendi yedeğin değilse işaretleme.",
                                         "\n\nThis backup also changes AI permissions or privacy settings: AI apps could act on the Mac, run your scripts, or read the screen or the clipboard, and copies from password apps could be kept. Leave it unticked if it isn't your own backup.")
            confirm.suppressionButton?.title = L("AI ve gizlilik ayarlarını da yükle", "Also load AI and privacy settings")
            confirm.suppressionButton?.state = .off
        }
        guard confirm.runModal() == .alertFirstButtonReturn else { return }
        let withAI = confirm.suppressionButton?.state == .on
        for (key, value) in restorable(settings, aiAccess: withAI) { UserDefaults.standard.set(value, forKey: key) }
        NoteStore.shared.merge(notes)
        // Reading marks and notes, added the same way (older backups have none).
        if let marks = (file["readingMarks"] as? Data).flatMap({ try? JSONDecoder().decode([ReadingMark].self, from: $0) }) {
            ReadingMarkStore.shared.merge(marks)
        }
        if let bookmarks = (file["readingBookmarks"] as? Data).flatMap({ try? JSONDecoder().decode([ReadingBookmark].self, from: $0) }) {
            ReadingMarkStore.shared.mergeBookmarks(bookmarks)
        }
        relaunch()
    }

    /// Switches that let AI apps (over MCP) or the AI chat reach this Mac.
    static let aiAccessKeys: Set<String> = [Prefs.mcpEnabled, Prefs.mcpCommands, Prefs.mcpNotes, Prefs.mcpClipboard,
                                            Prefs.mcpClipboardNow, Prefs.mcpScreen, Prefs.mcpScripts, Prefs.aiReadsMac]
    /// Text that changes what stays private or what the AI is told: the apps whose copies are never kept, and the
    /// instructions added to every chat.
    static let privacyKeys: Set<String> = [Prefs.clipboardExcluded, Prefs.aiInstructions]
    /// Without the tick in the restore dialog these stay as they are on this Mac, so a backup file alone never
    /// changes them.
    static var protectedKeys: Set<String> { aiAccessKeys.union(privacyKeys) }

    /// The settings a restore writes: everything but the skipped and system keys, and the protected ones only when
    /// asked.
    static func restorable(_ settings: [String: Any], aiAccess: Bool) -> [String: Any] {
        settings.filter { key, _ in
            !skipped.contains(key) && !key.hasPrefix("NS") && (aiAccess || !protectedKeys.contains(key))
        }
    }

    /// The protected settings the backup would change: AI switches it turns on that are off here, and privacy text
    /// that differs from this Mac's.
    static func protectedChanges(by settings: [String: Any], current: (String) -> Bool = { Prefs.bool($0) },
                                 currentText: (String) -> String = { Prefs.string($0) }) -> [String] {
        let switches = aiAccessKeys.filter { (settings[$0] as? Bool) == true && !current($0) }
        let texts = privacyKeys.filter { key in (settings[key] as? String).map { $0 != currentText(key) } ?? false }
        return switches.union(texts).sorted()
    }

    /// Opens Nabız again once it has really quit (however long that takes), so everything reads the new settings.
    static func relaunch() {
        let path = Bundle.main.bundlePath
        guard path.hasSuffix(".app") else { return }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", "while /bin/kill -0 $1 2>/dev/null; do sleep 0.2; done; /usr/bin/open \"$0\"", path,
                           String(ProcessInfo.processInfo.processIdentifier)]
        try? process.run()
        NSApp.terminate(nil)
    }

    private static func alert(_ title: String, _ text: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        alert.runModal()
    }
}

/// "Reset all settings": says exactly what goes, offers a backup first, and keeps what would only make Nabız
/// greet you or load again (the welcome, the What's New card, cached rates).
@MainActor
enum SettingsReset {
    /// Kept through a reset.
    static let kept = ["rateCache", Prefs.onboarded, Prefs.seenVersion, "appMover.declinedVersion", "crashReported"]

    static func confirm() {
        let alert = NSAlert()
        alert.messageText = L("Tüm ayarlar sıfırlansın mı?", "Reset all settings?")
        alert.informativeText = L("""
            Her ayar ilk hâline döner ve şunlar silinir: parçacıklar, hızlı bağlantılar, AI komutların, pencere yerleşimleri, \
            görevler, fiyat alarmları, başlatıcıdaki kısayolların, takma adların ve favorilerin, hesap makinesi geçmişi. \
            Notlar, pano geçmişi ve ekran kayıtları kalır. Nabız sonra yeniden açılır.
            """, """
            Every setting goes back to how it started, and these are deleted: snippets, quicklinks, your AI commands, window \
            layouts, schedules, price alerts, your launcher shortcuts, aliases and favourites, and the calculator history. \
            Notes, the clipboard history and screen recordings stay. Nabız then restarts.
            """)
        alert.addButton(withTitle: L("Sıfırla", "Reset"))
        alert.addButton(withTitle: L("Önce yedekle…", "Back up first…"))
        alert.addButton(withTitle: L("Vazgeç", "Cancel"))
        alert.buttons.first?.hasDestructiveAction = true
        switch alert.runModal() {
        case .alertFirstButtonReturn:
            run()
        case .alertSecondButtonReturn:
            // Asked again once the backup is written, so the reset is still a choice made with the backup in hand.
            if Backup.saveAs() { confirm() }
        default:
            return
        }
    }

    private static func run() {
        guard let domain = Bundle.main.bundleIdentifier else { return }
        let saved = kept.compactMap { key in UserDefaults.standard.object(forKey: key).map { (key, $0) } }
        UserDefaults.standard.removePersistentDomain(forName: domain)
        for (key, value) in saved { UserDefaults.standard.set(value, forKey: key) }
        UserDefaults.standard.synchronize()
        // The stores still hold the old lists in memory and would write them back; starting fresh avoids that.
        Backup.relaunch()
    }
}
