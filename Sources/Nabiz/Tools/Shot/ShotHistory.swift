// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import Observation

/// The last screenshots, kept as PNGs in Application Support/Nabiz/Captures (readable by this user only), so one
/// copied over or closed a minute ago can be opened again. Never a password app's; forgotten after 30 days.
@MainActor
@Observable
final class ShotHistory {
    static let shared = ShotHistory()

    struct Entry: Identifiable, Equatable, Sendable {
        let url: URL
        let date: Date
        var id: URL { url }
    }

    private(set) var entries: [Entry] = []
    private(set) var loaded = false

    nonisolated static let maxAge: TimeInterval = 30 * 86_400

    nonisolated static var folder: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Nabiz/Captures", isDirectory: true)
    }

    /// How many are kept: 10, 30 or 100.
    static var keep: Int {
        let saved = UserDefaults.standard.integer(forKey: Prefs.shotHistoryKeep)
        return [10, 30, 100].contains(saved) ? saved : 30
    }

    /// Reads the folder (and forgets the old ones) the first time the list is wanted.
    func load() {
        guard !loaded else { return }
        refresh()
    }

    func refresh() {
        let keep = Self.keep
        Task {
            let list = await Task.detached(priority: .utility) { Self.tidy(keep: keep) }.value
            entries = list
            loaded = true
        }
    }

    /// Keeps a copy of a fresh capture, when the history is on; encoded and written off the main thread.
    func add(_ image: CGImage, scale: CGFloat) {
        guard Prefs.bool(Prefs.shotHistory) else { return }
        let keep = Self.keep
        Task {
            let list = await Task.detached(priority: .utility) { () -> [Entry] in
                if let data = ShotRenderer.encode(image, type: "png", scale: scale) { Self.write(data) }
                return Self.tidy(keep: keep)
            }.value
            entries = list
            loaded = true
        }
    }

    /// To the Trash, so a mistake can be undone.
    func trash(_ entry: Entry) {
        NSWorkspace.shared.recycle([entry.url]) { _, _ in
            Task { @MainActor in ShotHistory.shared.refresh() }
        }
    }

    func trashAll() {
        guard !entries.isEmpty else { return }
        NSWorkspace.shared.recycle(entries.map(\.url)) { _, _ in
            Task { @MainActor in ShotHistory.shared.refresh() }
        }
    }

    func open(_ entry: Entry) { ShotEditor.show(file: entry.url) }

    func copy(_ entry: Entry) {
        guard let doc = ShotDocument(contentsOf: entry.url), ShotExport.copy(doc.image, scale: doc.scale) else {
            Monitor.panelActions.flash(L("Kopyalanamadı", "Couldn't copy"))
            return
        }
        Monitor.panelActions.flash(L("Kopyalandı", "Copied"))
    }

    func reveal(_ entry: Entry) { NSWorkspace.shared.activateFileViewerSelecting([entry.url]) }

    // MARK: Files

    /// The folder only this user may open, and the file only this user may read.
    nonisolated private static func write(_ data: Data) {
        let manager = FileManager.default
        try? manager.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try? manager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let name = "\(formatter.string(from: Date()))-\(UUID().uuidString.prefix(8)).png"
        let url = folder.appendingPathComponent(name)
        guard manager.createFile(atPath: url.path, contents: data, attributes: [.posixPermissions: 0o600]) else {
            ShotLog.write("history write failed")
            return
        }
    }

    /// Lists the folder newest first, after removing what is past `keep` or older than 30 days.
    nonisolated private static func tidy(keep: Int) -> [Entry] {
        let manager = FileManager.default
        let files = (try? manager.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.creationDateKey])) ?? []
        let all = files.filter { $0.pathExtension.lowercased() == "png" }.map { url in
            Entry(url: url, date: (try? url.resourceValues(forKeys: [.creationDateKey]))?.creationDate ?? .distantPast)
        }
        let gone = Set(expired(all, keep: keep, now: Date()).map(\.url))
        for url in gone { try? manager.removeItem(at: url) }
        return all.filter { !gone.contains($0.url) }.sorted { $0.date > $1.date }
    }

    /// The ones to forget: everything past the newest `keep`, and anything older than 30 days.
    nonisolated static func expired(_ entries: [Entry], keep: Int, now: Date) -> [Entry] {
        let sorted = entries.sorted { $0.date > $1.date }
        return sorted.enumerated().filter { index, entry in index >= keep || now.timeIntervalSince(entry.date) > maxAge }.map(\.element)
    }
}
