// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit

/// "rename Holiday ###", "rename date", "rename IMG_=>Holiday ", "rename lower" in the file tools: the row shows the
/// first new names before Return, and afterwards the launcher stays on the renamed files with Undo first.
extension LauncherModel {
    /// The last rename of this session, so one Undo can put every name back.
    @MainActor private static var lastRename: [BatchRename.Change]?

    /// The rename rows when the text starts with "rename" / "adlandır"; nil leaves the text to the other tools.
    func renameSections(_ selection: FileTools.Selection, query: String) -> [LauncherSection]? {
        let files = selection.all
        if BatchRename.isKeywordOnly(query) {
            var items = [renameHelpRow()]
            if let undo = renameUndoRow() { items.insert(undo, at: 0) }
            return [LauncherSection(id: "ft-rename", title: L("Yeniden adlandır", "Rename"), items: items)]
        }
        guard let rule = BatchRename.parse(query) else { return nil }
        // Only the first few dates are read while typing; all of them when it runs.
        let preview = rule == .date ? Array(files.prefix(3)) : files
        let changes = BatchRename.plan(rule, files: preview, dates: rule == .date ? preview.map { BatchRename.takenDate($0) } : [],
                                       turkish: Prefs.isTurkish)
        let item: LauncherItem
        if changes.isEmpty {
            item = LauncherItem(id: "ft:rename-none", icon: .symbol("pencil"), title: L("Adlar aynı kalıyor", "The names stay the same"),
                                subtitle: L("yazdığın şey hiçbir adı değiştirmiyor", "what you typed changes no name"),
                                primaryTitle: L("Tamam", "OK"), primary: {}, remember: false)
        } else {
            let shown = changes.prefix(3).map(\.to.lastPathComponent).joined(separator: ", ")
            let more = files.count > 3 || changes.count > 3 ? ", …" : ""
            let title = files.count == 1 ? L("“\(changes[0].to.lastPathComponent)” yap", "Rename to “\(changes[0].to.lastPathComponent)”")
                : L("\(files.count) dosyayı yeniden adlandır", "Rename \(files.count) files")
            let subtitle = files.count == 1 ? L("şimdi \(files[0].lastPathComponent)", "now \(files[0].lastPathComponent)")
                : "\(changes[0].from.lastPathComponent) → \(shown)\(more)"
            item = LauncherItem(id: "ft:rename", icon: .symbol("pencil"), title: title, subtitle: subtitle,
                                primaryTitle: L("Adlandır", "Rename"),
                                primary: { [weak self] in self?.rename(files, rule) }, remember: false)
        }
        return [LauncherSection(id: "ft-rename", title: L("Yeniden adlandır", "Rename"), items: [item])]
    }

    /// In the list of tools: puts "rename " in the field and says what can follow.
    func renameHelpRow() -> LauncherItem {
        LauncherItem(id: "ft:rename-help", icon: .symbol("pencil"), title: L("Yeniden adlandır…", "Rename…"),
                     subtitle: L("adlandır Tatil ### · adlandır tarih · adlandır IMG_=>Tatil · adlandır küçük",
                                 "rename Holiday ### · rename date · rename IMG_=>Holiday · rename lower"),
                     primaryTitle: L("Yaz", "Type"),
                     primary: { [weak self] in
                         guard let self else { return }
                         // The word already typed stays as it is, only the space after it is added.
                         text = BatchRename.isKeywordOnly(text) ? text.trimmingCharacters(in: .whitespaces) + " " : L("adlandır ", "rename ")
                     }, remember: false)
    }

    /// Puts the last rename back, while there is one.
    func renameUndoRow() -> LauncherItem? {
        guard let changes = Self.lastRename, !changes.isEmpty else { return nil }
        let subtitle = changes.count == 1 ? "\(changes[0].to.lastPathComponent) → \(changes[0].from.lastPathComponent)"
            : L("\(changes.count) dosya eski adına döner", "\(changes.count) files get their old names back")
        return LauncherItem(id: "ft:rename-undo", icon: .symbol("arrow.uturn.backward"), title: L("Adları geri al", "Undo the rename"),
                            subtitle: subtitle, primaryTitle: L("Geri al", "Undo"),
                            primary: { [weak self] in self?.undoRename() }, remember: false)
    }

    /// "undo rename", "adları geri al" in the launcher's search.
    func renameUndoSections(_ query: String) -> [LauncherSection] {
        let words = ["undo rename", "rename undo", "adlari geri al", "adlandirmayi geri al", "isimleri geri al"]
        guard words.contains(Fuzzy.fold(query.trimmingCharacters(in: .whitespaces))), let row = renameUndoRow() else { return [] }
        return [LauncherSection(id: "rename-undo", title: L("Yeniden adlandır", "Rename"), items: [row])]
    }

    private func rename(_ files: [URL], _ rule: BatchRename.Rule) {
        let turkish = Prefs.isTurkish
        Monitor.panelActions.flash(L("Adlandırılıyor…", "Renaming…"))
        Task {
            let result = await Task.detached(priority: .userInitiated) { () -> Result<[BatchRename.Change], Error> in
                Result {
                    let dates = rule == .date ? files.map { BatchRename.takenDate($0) } : []
                    return try BatchRename.apply(BatchRename.plan(rule, files: files, dates: dates, turkish: turkish))
                }
            }.value
            switch result {
            case .success(let changes):
                Self.lastRename = changes
                Monitor.panelActions.flash(changes.count == 1 ? L("Adı değişti", "Renamed")
                                           : L("\(changes.count) dosyanın adı değişti", "\(changes.count) files renamed"))
                // The renamed files stay at hand, with Undo first.
                let moved = Dictionary(changes.map { ($0.from.path, $0.to) }, uniquingKeysWith: { first, _ in first })
                enterArgument(.files(files.map { moved[$0.path] ?? $0 }))
            case .failure(let error):
                Monitor.panelActions.flash(L("Adlar değişmedi: \(error.localizedDescription)", "Nothing renamed: \(error.localizedDescription)"))
            }
        }
    }

    private func undoRename() {
        guard let changes = Self.lastRename else { return }
        Task {
            let result = await Task.detached(priority: .userInitiated) { Result { try BatchRename.undo(changes) } }.value
            switch result {
            case .success(let back):
                Self.lastRename = nil
                Monitor.panelActions.flash(L("Eski adlar geri geldi", "The old names are back"))
                if case .files(let urls) = argument?.target {
                    let moved = Dictionary(back.map { ($0.from.path, $0.to) }, uniquingKeysWith: { first, _ in first })
                    enterArgument(.files(urls.map { moved[$0.path] ?? $0 }))
                }
            case .failure(let error):
                Monitor.panelActions.flash(L("Geri alınamadı: \(error.localizedDescription)", "Couldn't undo: \(error.localizedDescription)"))
            }
        }
    }

    /// Right after a rename, the files' tools start with Undo.
    func renameUndoFirst(_ selection: FileTools.Selection) -> LauncherSection? {
        guard let changes = Self.lastRename, let row = renameUndoRow() else { return nil }
        let renamed = Set(changes.map(\.to.path))
        guard selection.all.contains(where: { renamed.contains($0.path) }) else { return nil }
        return LauncherSection(id: "ft-renamed", title: L("Adlar değişti", "Renamed"), items: [row])
    }
}
