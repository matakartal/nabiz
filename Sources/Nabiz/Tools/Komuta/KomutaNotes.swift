// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import SwiftUI

// MARK: - Notes

/// Komuta's notes page, laid out like its chat: your notes in a column of their own beside the open note (hide it
/// with ⌥⌘L), the note's own editor on the right. The floating note window stays one click away in the bar.
struct KomutaNotesContent: View {
    @AppStorage("komutaNotesListVisible") private var listVisible = true
    @AppStorage("panelStyle") private var style = "material"
    private let store = NoteStore.shared

    var body: some View {
        HStack(spacing: 0) {
            if listVisible {
                KomutaNoteList()
                    .frame(width: 270)
                    .background(style == "opaque" ? Theme.track : Theme.track.opacity(0.6))
                    .transition(.move(edge: .leading).combined(with: .opacity))
                Rectangle().fill(Theme.hairline).frame(width: 1)
            }
            Group {
                if let note = store.current {
                    VStack(spacing: 0) {
                        NoteEditor(id: note.id, text: note.text).id(note.id)
                            .frame(maxWidth: Theme.komutaColumn * 2.4)
                            .frame(maxWidth: .infinity)
                        Rectangle().fill(Theme.hairline).frame(height: 1)
                        KomutaNoteFooter(note: note)
                    }
                } else {
                    KomutaEmpty(symbol: "note.text", title: L("Henüz not yok", "No notes yet"),
                                text: L("İlk satır notun başlığı olur. Listeler, yapılacaklar (⌘L), **kalın** ve `kod` yazdıkça biçimlenir.",
                                        "The first line is the note's title. Lists, to-dos (⌘L), **bold** and `code` take shape as you type."),
                                button: L("Yeni not", "New note")) { KomutaNotes.new() }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onAppear { if store.current == nil, let first = store.sorted.first { store.select(first.id) } }
        .onDisappear {
            store.dropEmpty()
            store.saveNow()
        }
        .background {
            Group {
                Button("") { KomutaNotes.new() }.keyboardShortcut("n", modifiers: .command)
                Button("") { withAnimation(.easeInOut(duration: 0.22)) { listVisible.toggle() } }.keyboardShortcut("l", modifiers: [.command, .option])
                Button("") { NoteFormat.checklist.apply() }.keyboardShortcut("l", modifiers: .command)
                Button("") { NoteFormat.bullets.apply() }.keyboardShortcut("l", modifiers: [.command, .shift])
                Button("") { NoteFormat.bold.apply() }.keyboardShortcut("b", modifiers: .command)
                Button("") { NoteFormat.italic.apply() }.keyboardShortcut("i", modifiers: .command)
                Button("") { NoteFormat.heading.apply() }.keyboardShortcut("h", modifiers: [.command, .shift])
                Button("") { NoteFormat.code.apply() }.keyboardShortcut("e", modifiers: .command)
                Button("") { NoteFormat.quote.apply() }.keyboardShortcut("'", modifiers: .command)
                Button("") { NoteWindow.copyCurrent() }.keyboardShortcut("c", modifiers: [.command, .shift])
                Button("") { KomutaNotes.find(.showFindInterface) }.keyboardShortcut("f", modifiers: .command)
                Button("") { KomutaNotes.find(.nextMatch) }.keyboardShortcut("g", modifiers: .command)
                Button("") { KomutaNotes.find(.previousMatch) }.keyboardShortcut("g", modifiers: [.command, .shift])
                Button("") { NoteStore.shared.step(1) }.keyboardShortcut("[", modifiers: [.command, .option])
                Button("") { NoteStore.shared.step(-1) }.keyboardShortcut("]", modifiers: [.command, .option])
            }
            .hidden()
        }
    }
}

@MainActor
enum KomutaNotes {
    /// A new note, open in Komuta with the cursor in it.
    static func new() {
        let store = NoteStore.shared
        store.select(store.create())
        focusEditor()
    }

    static func focusEditor() {
        DispatchQueue.main.async { if let editor = NoteWindow.editor { editor.window?.makeFirstResponder(editor) } }
    }

    /// ⌘F, ⌘G and ⇧⌘G: the note's own find bar.
    static func find(_ action: NSTextFinder.Action) {
        guard let editor = NoteWindow.editor else { return }
        let item = NSMenuItem()
        item.tag = action.rawValue
        editor.performTextFinderAction(item)
    }
}

/// The note's formatting, from the bar's Aa menu or its shortcut.
enum NoteFormat: CaseIterable, Identifiable {
    case heading, bold, italic, code, checklist, bullets, quote

    var id: Self { self }

    var title: String {
        switch self {
        case .heading: L("Başlık", "Heading")
        case .bold: L("Kalın", "Bold")
        case .italic: L("İtalik", "Italic")
        case .code: L("Kod", "Code")
        case .checklist: L("Yapılacak listesi", "To-do list")
        case .bullets: L("Madde listesi", "Bulleted list")
        case .quote: L("Alıntı", "Quote")
        }
    }

    var symbol: String {
        switch self {
        case .heading: "textformat.size"
        case .bold: "bold"
        case .italic: "italic"
        case .code: "chevron.left.forwardslash.chevron.right"
        case .checklist: "checklist"
        case .bullets: "list.bullet"
        case .quote: "text.quote"
        }
    }

    var shortcut: String {
        switch self {
        case .heading: "⇧⌘H"
        case .bold: "⌘B"
        case .italic: "⌘I"
        case .code: "⌘E"
        case .checklist: "⌘L"
        case .bullets: "⇧⌘L"
        case .quote: "⌘'"
        }
    }

    @MainActor func apply() {
        guard let editor = NoteWindow.editor else { return }
        switch self {
        case .heading: editor.togglePrefix("# ")
        case .bold: editor.wrap("**")
        case .italic: editor.wrap("_")
        case .code: editor.wrap("`")
        case .checklist: editor.toggleList(.checklist)
        case .bullets: editor.toggleList(.bullet)
        case .quote: editor.togglePrefix("> ")
        }
        editor.window?.makeFirstResponder(editor)
    }
}

extension NoteTextView {
    /// "# " or "> " on or off at the start of the selected lines.
    func togglePrefix(_ prefix: String) {
        let ns = string as NSString
        let lines = ns.lineRange(for: selectedRange())
        let text = ns.substring(with: lines)
        let hasNewline = text.hasSuffix("\n")
        let rows = (hasNewline ? String(text.dropLast()) : text).components(separatedBy: "\n")
        let allHave = rows.allSatisfy { $0.hasPrefix(prefix) }
        let changed = rows.map { row in
            if allHave { return String(row.dropFirst(prefix.count)) }
            // A heading replaces another heading's marks instead of adding to them.
            let bare = prefix == "# " ? row.replacingOccurrences(of: #"^#{1,6} "#, with: "", options: .regularExpression) : row
            return prefix + bare
        }.joined(separator: "\n") + (hasNewline ? "\n" : "")
        insertText(changed, replacementRange: lines)
        let length = (changed as NSString).length - (hasNewline ? 1 : 0)
        setSelectedRange(NSRange(location: lines.location + length, length: 0))
    }
}

/// How the notes column is ordered.
enum NoteSort: String, CaseIterable, Identifiable {
    case edited, created, title

    var id: String { rawValue }

    var title: String {
        switch self {
        case .edited: L("Son düzenlenen", "Last edited")
        case .created: L("Oluşturma tarihi", "Date created")
        case .title: L("Başlık", "Title")
        }
    }
}

/// The notes column: search, a new note, then pinned notes and the rest by day (or in one list by title), on the chat
/// list's grid; every section folds.
private struct KomutaNoteList: View {
    @State private var query = ""
    @AppStorage("komutaNotesSort") private var sort = NoteSort.edited.rawValue
    @AppStorage("komutaNotesCollapsed") private var collapsed = ""
    private let store = NoteStore.shared

    var body: some View {
        let notes = visible
        VStack(alignment: .leading, spacing: 0) {
            SidebarSearchField(text: $query, onMove: { move($0, in: notes) }) { if let first = notes.first { open(first.id) } }
                .padding(.horizontal, Theme.sidebarInset)
                .padding(.top, Theme.Spacing.s)
                .padding(.bottom, Theme.Spacing.xs)
            KomutaNewNoteRow { query = ""; KomutaNotes.new() }
                .padding(.horizontal, Theme.sidebarInset)
                .padding(.bottom, Theme.Spacing.xs)
            if notes.isEmpty {
                Text(searching ? L("“\(query)” için sonuç yok. Notların tüm metninde aranır.", "No results for “\(query)”. The whole text of every note is searched.")
                               : L("Notların burada görünür.", "Your notes show up here."))
                    .font(Theme.small).foregroundStyle(Theme.textMuted)
                    .padding(.horizontal, Theme.sidebarInset + Theme.Spacing.s)
                    .padding(.top, Theme.Spacing.s)
                Spacer()
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            if searching {
                                section("results", L("\(notes.count) sonuç", "\(notes.count) results"), notes)
                            } else {
                                ForEach(groups(notes), id: \.key) { group in section(group.key, group.title, group.notes) }
                            }
                        }
                        .padding(.horizontal, Theme.sidebarInset)
                        .padding(.bottom, Theme.Spacing.m)
                    }
                    .scrollIndicators(.never)
                    .onChange(of: store.currentID) { _, id in if let id { withAnimation { proxy.scrollTo(id) } } }
                }
            }
            footer
        }
    }

    private var searching: Bool { !query.trimmingCharacters(in: .whitespaces).isEmpty }

    private var words: [String] { AIChatSearch.words(query) }

    /// Notes worth listing (an empty one only while it's open), searched, in the chosen order.
    private var visible: [Note] {
        let list = store.notes.filter { !$0.isEmpty || $0.id == store.currentID }
            .filter { !searching || Fuzzy.contains(query, $0.text) }
        switch NoteSort(rawValue: sort) ?? .edited {
        case .edited: return list.sorted { $0.modified > $1.modified }
        case .created: return list.sorted { $0.created > $1.created }
        case .title: return list.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        }
    }

    private func groups(_ notes: [Note]) -> [(key: String, title: String, notes: [Note])] {
        var result: [(key: String, title: String, notes: [Note])] = []
        let pinned = notes.filter(\.pinned)
        if !pinned.isEmpty { result.append(("pinned", L("Sabitlenenler", "Pinned"), pinned)) }
        let rest = notes.filter { !$0.pinned }
        guard (NoteSort(rawValue: sort) ?? .edited) != .title else {
            if !rest.isEmpty { result.append(("all", L("Notlar", "Notes"), rest)) }
            return result
        }
        let byCreated = sort == NoteSort.created.rawValue
        for note in rest {
            let title = AIChatStore.group(byCreated ? note.created : note.modified)
            if let index = result.firstIndex(where: { $0.key == "date:\(title)" }) {
                result[index].notes.append(note)
            } else {
                result.append(("date:\(title)", title, [note]))
            }
        }
        return result
    }

    @ViewBuilder private func section(_ key: String, _ title: String, _ notes: [Note]) -> some View {
        let isOpen = !collapsed.split(separator: ",").contains { $0 == key }
        Button { toggle(key) } label: {
            HStack(spacing: Theme.Spacing.xs) {
                Text(verbatim: title).font(Theme.smallStrong).foregroundStyle(Theme.textMuted)
                Image(systemName: "chevron.right").font(Theme.small.weight(.semibold)).imageScale(.small).foregroundStyle(Theme.textMuted)
                    .rotationEffect(.degrees(isOpen ? 90 : 0))
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Theme.Spacing.s)
            .padding(.top, Theme.Spacing.m)
            .padding(.bottom, Theme.Spacing.xs)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isHeader)
        if isOpen {
            ForEach(notes) { note in
                KomutaNoteRow(note: note, selected: note.id == store.currentID, words: searching ? words : []) { open(note.id) }
                    .id(note.id)
                    .contextMenu { KomutaNoteActions(note: note) }
            }
        }
    }

    private func toggle(_ key: String) {
        var keys = collapsed.split(separator: ",").map(String.init)
        if let index = keys.firstIndex(of: key) { keys.remove(at: index) } else { keys.append(key) }
        withAnimation(.easeOut(duration: 0.2)) { collapsed = keys.joined(separator: ",") }
    }

    /// How many notes, and how the list is ordered.
    private var footer: some View {
        VStack(spacing: 0) {
            Rectangle().fill(Theme.hairline).frame(height: 1)
            HStack(spacing: Theme.Spacing.xs) {
                let count = store.notes.filter { !$0.isEmpty }.count
                Text(L("\(count) not", "\(count) \(count == 1 ? "note" : "notes")")).font(Theme.body).foregroundStyle(Theme.textMuted)
                Spacer()
                Menu {
                    Section(L("Sırala", "Sort by")) {
                        ForEach(NoteSort.allCases) { option in
                            Toggle(option.title, isOn: Binding(get: { sort == option.rawValue }, set: { _ in
                                withAnimation(.easeOut(duration: 0.2)) { sort = option.rawValue }
                            }))
                        }
                    }
                    Divider()
                    Button(L("Tüm bölümleri aç", "Expand all sections"), systemImage: "rectangle.expand.vertical") { collapsed = "" }
                } label: {
                    Image(systemName: "line.3.horizontal.decrease.circle")
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .tint(Theme.textMuted)
                .fixedSize()
                .help(L("Sıralama", "Sorting"))
            }
            .padding(.horizontal, Theme.sidebarInset + Theme.Spacing.s)
            .frame(height: Theme.sidebarFooter)
        }
    }

    private func open(_ id: UUID) {
        store.select(id)
        KomutaNotes.focusEditor()
    }

    /// ↑↓ in the search field walk the notes.
    private func move(_ step: Int, in notes: [Note]) {
        guard !notes.isEmpty else { return }
        let index = notes.firstIndex { $0.id == store.currentID }.map { $0 + step } ?? (step > 0 ? 0 : notes.count - 1)
        store.select(notes[min(max(index, 0), notes.count - 1)].id)
    }
}

/// "New note" at the top of the column, like "New chat".
private struct KomutaNewNoteRow: View {
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: SidebarGrid.gap) {
                Image(systemName: "square.and.pencil").font(Theme.body).frame(width: SidebarGrid.icon, height: SidebarGrid.icon)
                Text(L("Yeni not", "New note")).font(Theme.body)
                Spacer(minLength: 0)
                Text(verbatim: "⌘N").font(Theme.small).foregroundStyle(Theme.textMuted).opacity(hovering ? 1 : 0)
            }
            .foregroundStyle(Theme.text)
            .padding(.horizontal, Theme.Spacing.s)
            .frame(height: SidebarGrid.row + 2)
            .background(hovering ? Theme.hover : .clear, in: RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(L("Yeni not (⌘N)", "New note (⌘N)"))
        .onHover { hovering = $0 }
    }
}

/// A note in the column: its title and to-do progress, when it changed and its first lines; pin and ⋯ on hover.
private struct KomutaNoteRow: View {
    let note: Note
    let selected: Bool
    var words: [String] = []
    let action: () -> Void
    @State private var hovering = false
    private let store = NoteStore.shared

    var body: some View {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: Theme.Spacing.s) {
                    Text(AIChatSearch.highlighted(note.title, words, strong: Theme.bodyStrong))
                        .font(Theme.body).foregroundStyle(Theme.text).lineLimit(1)
                    Spacer(minLength: 0)
                    if hovering {
                        HStack(spacing: Theme.Spacing.xs / 2) {
                            RowButton(symbol: note.pinned ? "pin.slash" : "pin", help: note.pinned ? L("Sabitlemeyi kaldır", "Unpin") : L("Sabitle", "Pin")) {
                                withAnimation(.easeOut(duration: 0.2)) { store.setPinned(note.id, !note.pinned) }
                            }
                            Menu { KomutaNoteActions(note: note) } label: {
                                Image(systemName: "ellipsis").font(Theme.small.weight(.semibold))
                            }
                            .menuStyle(.borderlessButton)
                            .menuIndicator(.hidden)
                            .tint(Theme.textMuted)
                            .fixedSize()
                            .frame(width: 22, height: 22)
                            .help(L("Daha fazla", "More"))
                        }
                        .transition(.opacity)
                    } else {
                        let list = note.checklist
                        if list.total > 0 {
                            Text(verbatim: "\(list.done)/\(list.total)").font(Theme.small).monospacedDigit()
                                .foregroundStyle(list.done == list.total ? Theme.accent : Theme.textMuted).fixedSize()
                        }
                        if note.pinned {
                            Image(systemName: "pin.fill").font(Theme.small).foregroundStyle(Theme.textMuted)
                        }
                    }
                }
                .frame(height: 22)
                HStack(spacing: Theme.Spacing.s) {
                    Text(note.modified.formatted(.relative(presentation: .named).locale(Format.locale))).fixedSize()
                    if let snippet {
                        Text(AIChatSearch.highlighted(snippet, words, strong: Theme.small.weight(.semibold))).lineLimit(1)
                    }
                }
                .font(Theme.small).foregroundStyle(Theme.textMuted)
            }
            .padding(.horizontal, Theme.Spacing.s)
            .padding(.vertical, Theme.Spacing.xs)
            .frame(maxWidth: .infinity, minHeight: SidebarGrid.row, alignment: .leading)
            .background(selected ? Theme.hover : hovering ? Theme.track : .clear,
                        in: RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous))
            .contentShape(Rectangle())
            .onTapGesture(perform: action)
        .onHover { over in withAnimation(.easeOut(duration: 0.12)) { hovering = over } }
        .draggable(note.text)
        .accessibilityAddTraits(.isButton)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    /// The first lines, or while searching the line the words were found in.
    private var snippet: String? {
        if let first = words.first {
            let lines = note.text.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
            if let hit = lines.dropFirst().first(where: { SettingsIndex.fold($0).contains(first) }) { return hit }
        }
        return note.preview.isEmpty ? nil : Self.readable(note.preview)
    }

    /// A preview without the to-do marks: "☐ Süt al · ☑ Kargo" instead of "- [ ] Süt al 📅 2026-12-01 - [x] Kargo".
    static func readable(_ text: String) -> String {
        text.replacingOccurrences(of: #"📅\s*\d{4}-\d{2}-\d{2}(\s+\d{1,2}:\d{2})?|⏫|🔼"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"[-*•] \[[xX]\] ?"#, with: "☑ ", options: .regularExpression)
            .replacingOccurrences(of: #"[-*•] \[ \] ?"#, with: "☐ ", options: .regularExpression)
            .replacingOccurrences(of: #"(^|\s)[-*•] "#, with: "$1· ", options: .regularExpression)
            .replacingOccurrences(of: #"!\[[^\]]*\]\([^)]*\)"#, with: "🖼", options: .regularExpression)
            .replacingOccurrences(of: #"\[([^\]]+)\]\([^)]*\)"#, with: "$1", options: .regularExpression)
            .replacingOccurrences(of: #"(\*\*|__|~~|==|`)"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"(?<![\w*_])[*_](?=\S)([^*_\n]+?)(?<=\S)[*_](?![\w*_])"#, with: "$1", options: .regularExpression)
            .replacingOccurrences(of: #"(^|\s)(#{1,6}|>) "#, with: "$1", options: .regularExpression)
            .replacingOccurrences(of: #"\|?\s*:?-{3,}:?\s*(\|\s*:?-{3,}:?\s*)*\|?"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"\s{2,}"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }
}

/// What can be done with a note, in its row's menu and the bar's ⋯.
private struct KomutaNoteActions: View {
    let note: Note
    private let store = NoteStore.shared

    var body: some View {
        Button(note.pinned ? L("Sabitlemeyi kaldır", "Unpin") : L("Sabitle", "Pin"), systemImage: note.pinned ? "pin.slash" : "pin") {
            withAnimation(.easeOut(duration: 0.2)) { store.setPinned(note.id, !note.pinned) }
        }
        Button(L("Yüzen pencerede aç", "Open in a floating window"), systemImage: "pip") { NoteWindow.show(note.id) }
        Button(L("Çoğalt", "Duplicate"), systemImage: "plus.square.on.square") {
            store.duplicate(note.id)
            KomutaNotes.focusEditor()
        }
        .disabled(note.isEmpty)
        Divider()
        Button(L("Kopyala", "Copy"), systemImage: "doc.on.doc") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(note.text, forType: .string)
        }
        .disabled(note.isEmpty)
        Button(L("Markdown olarak kaydet…", "Save as Markdown…"), systemImage: "square.and.arrow.down") { NoteWindow.export(note) }
            .disabled(note.isEmpty)
        if note.checklist.total > 0 {
            Button(L("Yapılacaklarda göster", "Show in To-dos"), systemImage: "checklist") { KomutaWindow.show(.todos) }
        }
        Divider()
        Button(L("Notu sil…", "Delete note…"), systemImage: "trash", role: .destructive) { NoteWindow.delete(note) }
    }
}

/// Words, characters, to-dos and when it changed, under the note.
private struct KomutaNoteFooter: View {
    let note: Note

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { _ in
            HStack(spacing: Theme.Spacing.m) {
                Text(L("\(note.words) kelime", "\(note.words) words"))
                Text(L("\(note.text.count) karakter", "\(note.text.count) characters"))
                let list = note.checklist
                if list.total > 0 {
                    Button { KomutaWindow.show(.todos) } label: {
                        Label("\(list.done)/\(list.total)", systemImage: list.done == list.total ? "checkmark.circle.fill" : "checklist")
                            .foregroundStyle(list.done == list.total ? Theme.accent : Theme.textMuted)
                    }
                    .buttonStyle(.plain)
                    .help(L("Yapılacaklarda göster", "Show in To-dos"))
                }
                Spacer()
                Text(L("düzenlendi ", "edited ") + note.modified.formatted(.relative(presentation: .named).locale(Format.locale)))
                    .help(L("Oluşturuldu: ", "Created: ") + note.created.formatted(date: .long, time: .shortened))
            }
            .font(Theme.small)
            .foregroundStyle(Theme.textMuted)
            .padding(.horizontal, Theme.Spacing.m)
            .frame(height: Theme.launcherFooter)
        }
    }
}

/// The notes page's bar: the list and a new note, then "Notes / Title", the formatting menu and the note's menu.
struct KomutaNotesBar: View {
    @AppStorage("komutaNotesListVisible") private var listVisible = true
    private let store = NoteStore.shared

    var body: some View {
        HStack(spacing: Theme.Spacing.s) {
            HStack(spacing: BarButton.spacing) {
                BarButton(symbol: "sidebar.squares.left", help: L("Not listesi (⌥⌘L)", "Note list (⌥⌘L)"), active: listVisible) {
                    withAnimation(.easeInOut(duration: 0.22)) { listVisible.toggle() }
                }
                BarButton(symbol: "square.and.pencil", help: L("Yeni not (⌘N)", "New note (⌘N)")) { KomutaNotes.new() }
            }
            Rectangle().fill(Theme.hairline).frame(width: 1, height: Theme.menuRow - Theme.Spacing.xs)
            if store.current != nil {
                // The breadcrumb's "Notes" brings the note list back when it's hidden.
                CrumbButton(title: KomutaPage.notes.title) {
                    withAnimation(.easeInOut(duration: 0.22)) { listVisible = true }
                }
            } else {
                Text(verbatim: KomutaPage.notes.title).font(Theme.body).foregroundStyle(Theme.textMuted).lineLimit(1)
            }
            if let note = store.current {
                CrumbSeparator()
                Text(verbatim: note.title).font(Theme.bodyStrong).foregroundStyle(Theme.text).lineLimit(1)
                if note.pinned { Image(systemName: "pin.fill").font(Theme.small).foregroundStyle(Theme.textMuted) }
            }
            Spacer(minLength: 0)
            if let note = store.current {
                HStack(spacing: BarButton.spacing) {
                    BarMenu(symbol: "textformat", help: L("Biçim", "Format")) {
                        ForEach(NoteFormat.allCases) { format in
                            Button("\(format.title)  \(format.shortcut)", systemImage: format.symbol) { format.apply() }
                        }
                    }
                    BarButton(symbol: "magnifyingglass", help: L("Notta bul (⌘F)", "Find in note (⌘F)")) { KomutaNotes.find(.showFindInterface) }
                    BarButton(symbol: "pip", help: L("Yüzen pencerede aç", "Open in a floating window")) { NoteWindow.show(note.id) }
                    BarMenu(symbol: "ellipsis", help: L("Daha fazla", "More")) { KomutaNoteActions(note: note) }
                }
            }
        }
    }
}

// MARK: - To-dos

/// Which to-dos the page shows.
enum TodoFilter: String, CaseIterable, Identifiable {
    case today, upcoming, all, done

    var id: String { rawValue }

    var title: String {
        switch self {
        case .today: L("Bugün", "Today")
        case .upcoming: L("Yaklaşan", "Upcoming")
        case .all: L("Tümü", "All")
        case .done: L("Bitenler", "Done")
        }
    }

    var symbol: String {
        switch self {
        case .today: "star"
        case .upcoming: "calendar"
        case .all: "tray"
        case .done: "checkmark.circle"
        }
    }

    func matches(_ todo: NoteTodo, _ meta: TodoMeta, now: Date = Date()) -> Bool {
        switch self {
        case .today: !todo.done && (TodoDates.isToday(meta, now: now) || TodoDates.overdue(meta, now: now))
        case .upcoming: !todo.done && meta.due != nil
        case .all: !todo.done
        case .done: todo.done
        }
    }
}

/// What the to-do page keeps while you look at others: the filter, the grouping, what's selected and what was just
/// deleted (for Undo).
@MainActor
@Observable
final class TodoPageState {
    var filter = TodoFilter(rawValue: UserDefaults.standard.string(forKey: "komutaTodoFilter") ?? "") ?? .all {
        didSet { UserDefaults.standard.set(filter.rawValue, forKey: "komutaTodoFilter") }
    }
    var byNote = UserDefaults.standard.bool(forKey: "komutaTodoByNote") {
        didSet { UserDefaults.standard.set(byNote, forKey: "komutaTodoByNote") }
    }
    var selected: String?
    var editing: String?
    var deleted: NoteTodo?
    /// Ticked a moment ago: still shown, struck through, before it leaves the list.
    var leaving: Set<String> = []
    var focusAdd = 0
    /// Where a new to-do goes: a note, or the "To-dos" note when nil.
    var target: UUID?

    static let shared = TodoPageState()

    func tick(_ todo: NoteTodo) {
        let store = NoteStore.shared
        // Unticking, or in the done list: at once. Ticking: struck through first, then it goes.
        guard !todo.done, filter != .done else {
            withAnimation(.easeOut(duration: 0.2)) { store.toggle(todo) }
            return
        }
        withAnimation(.easeOut(duration: 0.15)) { _ = leaving.insert(todo.id) }
        Task {
            try? await Task.sleep(for: .milliseconds(650))
            withAnimation(.easeOut(duration: 0.25)) {
                leaving.remove(todo.id)
                if let current = store.todo(note: todo.note, raw: todo.raw) { store.toggle(current) }
            }
        }
    }

    func delete(_ todo: NoteTodo) {
        withAnimation(.easeOut(duration: 0.2)) { NoteStore.shared.removeLine(todo) }
        deleted = todo
        if selected == todo.id { selected = nil }
        let id = todo.id
        Task {
            try? await Task.sleep(for: .seconds(6))
            if deleted?.id == id { withAnimation { deleted = nil } }
        }
    }

    func undo() {
        guard let todo = deleted else { return }
        withAnimation(.easeOut(duration: 0.2)) { NoteStore.shared.restore(todo) }
        deleted = nil
    }

    func setDate(_ todo: NoteTodo, _ due: Date?, timed: Bool = false) {
        var meta = todo.meta
        meta.due = due
        meta.timed = due != nil && timed
        withAnimation(.easeOut(duration: 0.2)) { NoteStore.shared.setBody(todo, meta.body()) }
    }

    func setPriority(_ todo: NoteTodo, _ priority: TodoPriority) {
        var meta = todo.meta
        meta.priority = priority
        withAnimation(.easeOut(duration: 0.2)) { NoteStore.shared.setBody(todo, meta.body()) }
    }
}

/// Every checklist line of every note in one place, Things-style: today, upcoming by day, everything by date or by
/// note, and what's done. Type a to-do with its day in words ("tomorrow 15:00 !"), tick it with a click or Space,
/// edit with ↩, delete with ⌫ (and undo). Ticking here ticks it in its note.
struct KomutaTodosPage: View {
    let state: KomutaState
    @Bindable var page = TodoPageState.shared
    @FocusState private var listFocused: Bool
    private let store = NoteStore.shared

    var body: some View {
        let now = Date()
        let all = store.todos.map { ($0, $0.meta) }
        let shown = all.filter { page.filter.matches($0.0, $0.1, now: now) || page.leaving.contains($0.0.id) }
        let sections = sections(shown, now: now)
        ZStack(alignment: .bottom) {
            KomutaScroll {
                ShellPageHeader(symbol: KomutaPage.todos.symbol, title: KomutaPage.todos.title, subtitle: subtitle(all, now: now))
                filters(all, now: now)
                KomutaTodoAdd(page: page)
                if shown.isEmpty {
                    empty
                } else {
                    VStack(alignment: .leading, spacing: Theme.Spacing.l) {
                        ForEach(sections, id: \.key) { section in
                            KomutaCard(section.title, summary: "\(section.items.count)",
                                       summaryColor: section.key == "overdue" ? Theme.danger : Theme.textMuted) {
                                ForEach(section.items, id: \.0.id) { todo, meta in
                                    KomutaTodoRow(todo: todo, meta: meta, page: page, showNote: !page.byNote || page.filter != .all) {
                                        NoteStore.shared.select(todo.note)
                                        state.go(.notes)
                                    }
                                }
                                if section.key == "done" {
                                    Divider().padding(.horizontal, Theme.menuInset)
                                    PanelRow(icon: .symbol("trash"), title: L("Bitenleri notlardan temizle", "Clear done ones from the notes"),
                                             titleColor: Theme.textMuted, hoverable: true,
                                             action: { withAnimation { store.removeDone() } }) { _ in EmptyView() }
                                }
                            }
                        }
                    }
                    .focusable()
                    .focusEffectDisabled()
                    .focused($listFocused)
                    .onKeyPress(.downArrow) { move(1, in: shown.map(\.0)) }
                    .onKeyPress(.upArrow) { move(-1, in: shown.map(\.0)) }
                    .onKeyPress(.space) { act(in: shown.map(\.0)) { page.tick($0) } }
                    .onKeyPress(.return) { act(in: shown.map(\.0)) { page.editing = $0.id } }
                    .onKeyPress(.delete) { act(in: shown.map(\.0)) { page.delete($0) } }
                    .onKeyPress(.deleteForward) { act(in: shown.map(\.0)) { page.delete($0) } }
                }
                shortcuts
            }
            if let deleted = page.deleted {
                undoBar(deleted)
                    .padding(.bottom, Theme.Spacing.l)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.2), value: page.deleted)
        .background {
            Group {
                Button("") { page.focusAdd += 1 }.keyboardShortcut("n", modifiers: .command)
                Button("") { page.undo() }.keyboardShortcut("z", modifiers: .command).disabled(page.deleted == nil)
                ForEach(Array(TodoFilter.allCases.enumerated()), id: \.offset) { index, filter in
                    Button("") { page.filter = filter }.keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
                }
            }
            .hidden()
        }
    }

    private func subtitle(_ all: [(NoteTodo, TodoMeta)], now: Date) -> String {
        let open = all.filter { !$0.0.done }
        let late = open.filter { TodoDates.overdue($0.1, now: now) }.count
        let today = open.filter { TodoDates.isToday($0.1, now: now) && !TodoDates.overdue($0.1, now: now) }.count
        var parts = [L("\(open.count) açık", "\(open.count) open")]
        if today > 0 { parts.append(L("\(today) bugün", "\(today) today")) }
        if late > 0 { parts.append(L("\(late) gecikmiş", "\(late) late")) }
        return parts.joined(separator: " · ") + " — " + L("her nottaki yapılacaklar; burada işaretle, notunda da işaretlensin.",
                                                          "every note's to-dos; tick one here and it's ticked in its note.")
    }

    /// Today, Upcoming, All and Done as chips with their counts; ⌘1–4.
    private func filters(_ all: [(NoteTodo, TodoMeta)], now: Date) -> some View {
        HStack(spacing: Theme.Spacing.xs) {
            ForEach(Array(TodoFilter.allCases.enumerated()), id: \.element) { index, filter in
                let count = all.filter { filter.matches($0.0, $0.1, now: now) }.count
                KomutaChip(symbol: filter.symbol, title: filter.title, count: count, on: page.filter == filter,
                           help: "\(filter.title) (⌘\(index + 1))") {
                    withAnimation(.easeOut(duration: 0.15)) { page.filter = filter }
                }
            }
            Spacer(minLength: 0)
        }
    }

    /// The groups the list falls into for the filter.
    private func sections(_ list: [(NoteTodo, TodoMeta)], now: Date) -> [(key: String, title: String, items: [(NoteTodo, TodoMeta)])] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        func ordered(_ items: [(NoteTodo, TodoMeta)]) -> [(NoteTodo, TodoMeta)] {
            items.enumerated().sorted { a, b in
                let (x, y) = (a.element.1, b.element.1)
                if x.priority != y.priority { return x.priority > y.priority }
                switch (x.due, y.due) {
                case let (p?, q?) where p != q: return p < q
                case (_?, nil): return true
                case (nil, _?): return false
                default: return a.offset < b.offset
                }
            }.map(\.element)
        }
        func group(_ key: ((NoteTodo, TodoMeta)) -> (String, String)) -> [(key: String, title: String, items: [(NoteTodo, TodoMeta)])] {
            var result: [(key: String, title: String, items: [(NoteTodo, TodoMeta)])] = []
            for item in list {
                let (id, title) = key(item)
                if let index = result.firstIndex(where: { $0.key == id }) { result[index].items.append(item) } else { result.append((id, title, [item])) }
            }
            return result.map { ($0.key, $0.title, ordered($0.items)) }
        }
        switch page.filter {
        case .done:
            return [("done", L("Bitenler", "Done"), list)]
        case .all where page.byNote:
            return group { ("note:\($0.0.note)", $0.0.noteTitle) }
        case .upcoming:
            return group { item in
                guard let due = item.1.due else { return ("none", "") }
                if TodoDates.overdue(item.1, now: now) { return ("overdue", L("Gecikmiş", "Late")) }
                let day = calendar.startOfDay(for: due)
                return ("day:\(day.timeIntervalSince1970)", Self.dayTitle(day, today: today))
            }
            .sorted { a, b in a.key == "overdue" || (b.key != "overdue" && a.key < b.key) }
        case .today, .all:
            let rank = ["overdue", "today", "tomorrow", "week", "later", "none"]
            return group { item in
                let meta = item.1
                guard let due = meta.due else { return ("none", L("Tarihsiz", "No date")) }
                if TodoDates.overdue(meta, now: now) { return ("overdue", L("Gecikmiş", "Late")) }
                let days = calendar.dateComponents([.day], from: today, to: calendar.startOfDay(for: due)).day ?? 0
                switch days {
                case 0: return ("today", L("Bugün", "Today"))
                case 1: return ("tomorrow", L("Yarın", "Tomorrow"))
                case 2...7: return ("week", L("Bu hafta", "This week"))
                default: return ("later", L("Daha sonra", "Later"))
                }
            }
            .sorted { (rank.firstIndex(of: $0.key) ?? 9) < (rank.firstIndex(of: $1.key) ?? 9) }
        }
    }

    private static func dayTitle(_ day: Date, today: Date) -> String {
        let calendar = Calendar.current
        let days = calendar.dateComponents([.day], from: today, to: day).day ?? 0
        let date = day.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Format.locale))
        switch days {
        case 0: return L("Bugün", "Today") + " · " + date
        case 1: return L("Yarın", "Tomorrow") + " · " + date
        default: return date
        }
    }

    @ViewBuilder private var empty: some View {
        switch page.filter {
        case .today:
            KomutaEmpty(symbol: "sun.max", title: L("Bugün için bir şey yok", "Nothing for today"),
                        text: L("Bir yapılacağa \"bugün\" ya da bir saat yaz, burada çıksın.", "Give a to-do \"today\" or a time and it shows up here."))
        case .upcoming:
            KomutaEmpty(symbol: "calendar", title: L("Tarihli yapılacak yok", "No to-dos with a date"),
                        text: L("\"yarın\", \"cuma 15:00\", \"5 aralık\" gibi yaz; günü gelince hatırlatırım.",
                                "Type \"tomorrow\", \"friday 3:00\" or \"5 dec\"; you'll get a reminder on the day."))
        case .all:
            KomutaEmpty(symbol: "checklist", title: L("Yapılacak yok", "Nothing to do"),
                        text: L("Yukarıya yaz ya da bir notta ⌘L ile liste yap: her nottaki yapılacaklar burada toplanır.",
                                "Type one above, or make a list in any note with ⌘L: every note's to-dos gather here."))
        case .done:
            KomutaEmpty(symbol: "checkmark.circle", title: L("Henüz biten yok", "Nothing done yet"),
                        text: L("İşaretlediklerin burada durur, istersen notlardan temizlersin.", "What you tick stays here until you clear it from the notes."))
        }
    }

    /// Keys, shown once under the list.
    private var shortcuts: some View {
        Text(L("↑↓ seç · Boşluk işaretle · ↩ düzenle · ⌫ sil · ⌘N yeni · ⌘1–4 filtre",
               "↑↓ select · Space tick · ↩ edit · ⌫ delete · ⌘N new · ⌘1–4 filter"))
            .font(Theme.small).foregroundStyle(Theme.textMuted.opacity(0.8))
            .padding(.horizontal, Theme.formInset)
    }

    private func undoBar(_ todo: NoteTodo) -> some View {
        HStack(spacing: Theme.Spacing.m) {
            Text(L("“\(todo.meta.title)” silindi", "“\(todo.meta.title)” deleted")).font(Theme.body).foregroundStyle(Theme.text).lineLimit(1)
            InlineButton(L("Geri al (⌘Z)", "Undo (⌘Z)")) { page.undo() }
        }
        .padding(.horizontal, Theme.Spacing.m)
        .frame(height: Theme.menuRow + Theme.Spacing.s)
        .background(MenuMaterial().clipShape(Capsule()))
        .overlay { Capsule().strokeBorder(Theme.hairline) }
        .shadow(color: .black.opacity(0.15), radius: 10, y: 4)
    }

    private func move(_ step: Int, in list: [NoteTodo]) -> KeyPress.Result {
        guard page.editing == nil, !list.isEmpty else { return .ignored }
        let index = list.firstIndex { $0.id == page.selected }.map { $0 + step } ?? (step > 0 ? 0 : list.count - 1)
        page.selected = list[min(max(index, 0), list.count - 1)].id
        return .handled
    }

    private func act(in list: [NoteTodo], _ action: (NoteTodo) -> Void) -> KeyPress.Result {
        guard page.editing == nil, let todo = list.first(where: { $0.id == page.selected }) else { return .ignored }
        action(todo)
        return .handled
    }
}

/// A filter chip, like the AI chat's: the symbol, the name and a count; filled when on.
private struct KomutaChip: View {
    let symbol: String
    let title: String
    let count: Int
    let on: Bool
    let help: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: Theme.Spacing.xs) {
                Image(systemName: symbol)
                Text(verbatim: title).lineLimit(1)
                if count > 0 { Text(verbatim: "\(count)").monospacedDigit().foregroundStyle(Theme.textMuted) }
            }
            .fixedSize()
            .font(Theme.body)
            .foregroundStyle(on ? Theme.text : Theme.textMuted)
            .padding(.horizontal, Theme.Spacing.m)
            .frame(height: 28)
            .background(on ? Theme.hover : hovering ? Theme.track : .clear, in: Capsule())
            .overlay { Capsule().strokeBorder(Theme.hairline, lineWidth: on ? 0 : 1) }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(help)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// The new to-do field: type it with its day and priority in words, see what was understood under it before ↩, and
/// pick which note it goes to.
private struct KomutaTodoAdd: View {
    @Bindable var page: TodoPageState
    @State private var text = ""
    @FocusState private var focused: Bool
    private let store = NoteStore.shared

    var body: some View {
        let meta = TodoQuick.parse(text)
        KomutaCard {
            HStack(spacing: 0) {
                Image(systemName: "plus.circle").font(Theme.body).foregroundStyle(focused ? Theme.accent : Theme.textMuted)
                    .frame(width: Theme.menuTextInset - Theme.menuInset, alignment: .leading)
                TextField(L("Yapılacak ekle: \"Faturayı öde yarın 10:00 !\"", "Add a to-do: \"Pay the bill tomorrow 10:00 !\""), text: $text)
                    .textFieldStyle(.plain)
                    .font(Theme.body)
                    .focused($focused)
                    .onSubmit { add(meta) }
                Menu {
                    Button(L("Yapılacaklar notu", "The To-dos note")) { page.target = nil }
                    let notes = store.sorted.filter { !$0.isEmpty }
                    if !notes.isEmpty { Divider() }
                    ForEach(notes.prefix(15)) { note in
                        Button(note.title) { page.target = note.id }
                    }
                } label: {
                    Label(targetTitle, systemImage: "note.text").font(Theme.small).lineLimit(1)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .tint(Theme.textMuted)
                .fixedSize()
                .help(L("Nereye eklensin", "Where it goes"))
            }
            .padding(.horizontal, Theme.menuInset)
            .frame(height: Theme.menuRow)
            if !text.trimmingCharacters(in: .whitespaces).isEmpty && (meta.due != nil || meta.priority != .none) {
                HStack(spacing: Theme.Spacing.s) {
                    if let date = TodoDates.text(meta) {
                        Label(date, systemImage: meta.timed ? "alarm" : "calendar")
                    }
                    if meta.priority != .none {
                        Label(meta.priority.title, systemImage: "exclamationmark")
                            .foregroundStyle(meta.priority == .high ? Theme.danger : Theme.warning.mark)
                    }
                    Text(verbatim: "→ " + (meta.title.isEmpty ? "…" : meta.title)).lineLimit(1)
                    Spacer(minLength: 0)
                    Text(L("↩ ekle", "↩ add"))
                }
                .font(Theme.small)
                .foregroundStyle(Theme.textMuted)
                .padding(.leading, Theme.menuTextInset)
                .padding(.trailing, Theme.menuInset)
                .frame(height: Theme.menuRow - Theme.Spacing.xs)
                .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.15), value: meta.due)
        .onChange(of: page.focusAdd) { focused = true }
        .onAppear { if store.todos.isEmpty { focused = true } }
    }

    private var targetTitle: String {
        page.target.flatMap { id in store.notes.first { $0.id == id }?.title } ?? L("Yapılacaklar", "To-dos")
    }

    private func add(_ meta: TodoMeta) {
        guard !meta.title.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        var meta = meta
        // Added on the Today list with no day: it's for today.
        if page.filter == .today && meta.due == nil { meta.due = Calendar.current.startOfDay(for: Date()) }
        withAnimation(.easeOut(duration: 0.2)) { store.addTodo(meta.body(), to: page.target) }
        text = ""
    }
}

/// A to-do: its box (priority in its ring), the words, its note, its day; on hover the day, priority and more. Click
/// the box to tick it, double-click or ↩ to edit (with "tomorrow 15:00 !" understood again).
private struct KomutaTodoRow: View {
    let todo: NoteTodo
    let meta: TodoMeta
    @Bindable var page: TodoPageState
    var showNote = true
    let openNote: () -> Void
    @State private var hovering = false
    @State private var draft = ""
    @State private var picking = false
    @FocusState private var editingFocused: Bool

    var body: some View {
        let leaving = page.leaving.contains(todo.id)
        let done = todo.done || leaving
        let selected = page.selected == todo.id
        HStack(spacing: 0) {
            Button { page.tick(todo) } label: {
                ZStack {
                    Circle().strokeBorder(ringColor, lineWidth: meta.priority == .none ? 1.2 : 1.8)
                    if done {
                        Circle().fill(Theme.accent)
                        Image(systemName: "checkmark").font(Theme.small.weight(.bold)).imageScale(.small).foregroundStyle(.white)
                    }
                }
                .frame(width: 15, height: 15)
                .contentShape(Rectangle())
                .frame(width: Theme.menuTextInset - Theme.menuInset, height: Theme.menuRow, alignment: .leading)
            }
            .buttonStyle(.plain)
            .help(done ? L("Geri aç", "Mark as not done") : L("Bitti olarak işaretle (Boşluk)", "Mark as done (Space)"))
            .accessibilityLabel(done ? L("Bitti", "Done") : L("Bitmedi", "Not done"))

            if page.editing == todo.id {
                TextField("", text: $draft)
                    .textFieldStyle(.plain)
                    .font(Theme.body)
                    .focused($editingFocused)
                    .onSubmit(commit)
                    .onExitCommand { page.editing = nil }
                    .onAppear {
                        draft = meta.title
                        editingFocused = true
                    }
                    .onChange(of: editingFocused) { _, on in if !on && page.editing == todo.id { commit() } }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.s) {
                    Text(verbatim: meta.title.isEmpty ? " " : meta.title)
                        .font(Theme.body)
                        .foregroundStyle(done ? Theme.textMuted : Theme.text)
                        .strikethrough(done, color: Theme.textMuted)
                        .lineLimit(1)
                        .layoutPriority(1)
                    if showNote {
                        Text(verbatim: todo.noteTitle).font(Theme.small).foregroundStyle(Theme.textMuted).lineLimit(1)
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture(count: 2) { page.editing = todo.id }
                .onTapGesture { page.selected = todo.id }
            }
            Spacer(minLength: Theme.Spacing.s)
            if hovering && page.editing != todo.id && !leaving {
                actions.transition(.opacity)
            } else if let date = TodoDates.text(meta) {
                Label(date, systemImage: meta.timed ? "alarm" : "calendar")
                    .font(Theme.small).monospacedDigit()
                    .foregroundStyle(!todo.done && TodoDates.overdue(meta) ? Theme.danger
                                     : !todo.done && TodoDates.isToday(meta) ? Theme.accent : Theme.textMuted)
                    .lineLimit(1).fixedSize()
            }
        }
        .padding(.horizontal, Theme.menuInset)
        .frame(minHeight: Theme.menuRow)
        .background(selected ? Theme.hover : hovering ? Theme.track : .clear,
                    in: RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous))
        .padding(.horizontal, Theme.menuHighlightInset)
        .onHover { over in withAnimation(.easeOut(duration: 0.12)) { hovering = over } }
        .contextMenu { menu }
        .popover(isPresented: $picking, arrowEdge: .bottom) { TodoDatePicker(meta: meta) { page.setDate(todo, $0, timed: $1) } }
        .accessibilityElement(children: .combine)
        .accessibilityValue([done ? L("bitti", "done") : nil, TodoDates.text(meta), meta.priority == .none ? nil : meta.priority.title]
            .compactMap { $0 }.joined(separator: ", "))
    }

    private var ringColor: Color {
        switch meta.priority {
        case .high: Theme.danger
        case .medium: Theme.warning.mark
        case .none: Theme.textMuted
        }
    }

    private var actions: some View {
        HStack(spacing: Theme.Spacing.xs / 2) {
            Menu { dateItems } label: { Image(systemName: "calendar").font(Theme.small.weight(.medium)) }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).tint(Theme.textMuted).fixedSize()
                .frame(width: 22, height: 22)
                .help(L("Tarih", "Date"))
            Menu { priorityItems } label: { Image(systemName: "exclamationmark").font(Theme.small.weight(.semibold)) }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).tint(Theme.textMuted).fixedSize()
                .frame(width: 22, height: 22)
                .help(L("Öncelik", "Priority"))
            RowButton(symbol: "arrow.up.right.square", help: L("Notunda aç", "Open in its note"), action: openNote)
            RowButton(symbol: "trash", help: L("Sil (⌫)", "Delete (⌫)")) { page.delete(todo) }
        }
    }

    @ViewBuilder private var dateItems: some View {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        Button(L("Bugün", "Today"), systemImage: "star") { page.setDate(todo, today) }
        Button(L("Yarın", "Tomorrow"), systemImage: "sunrise") { page.setDate(todo, calendar.date(byAdding: .day, value: 1, to: today)) }
        Button(L("Hafta sonu", "This weekend"), systemImage: "sofa") {
            let saturday = calendar.nextDate(after: today.addingTimeInterval(-1), matching: DateComponents(weekday: 7), matchingPolicy: .nextTime)
            page.setDate(todo, saturday)
        }
        Button(L("Gelecek hafta", "Next week"), systemImage: "arrow.right.circle") {
            let monday = calendar.nextDate(after: today, matching: DateComponents(weekday: 2), matchingPolicy: .nextTime)
            page.setDate(todo, monday)
        }
        Button(L("Tarih ve saat seç…", "Pick a date and time…"), systemImage: "calendar.badge.clock") { picking = true }
        if meta.due != nil {
            Divider()
            Button(L("Tarihi kaldır", "Remove the date"), systemImage: "calendar.badge.minus") { page.setDate(todo, nil) }
        }
    }

    @ViewBuilder private var priorityItems: some View {
        ForEach(TodoPriority.allCases.reversed()) { priority in
            Toggle(priority.title, isOn: Binding(get: { meta.priority == priority }, set: { _ in page.setPriority(todo, priority) }))
        }
    }

    @ViewBuilder private var menu: some View {
        Button(todo.done ? L("Geri aç", "Mark as not done") : L("Bitti", "Done"), systemImage: "checkmark.circle") { page.tick(todo) }
        Button(L("Düzenle", "Edit"), systemImage: "pencil") { page.editing = todo.id }
        Menu(L("Tarih", "Date")) { dateItems }
        Menu(L("Öncelik", "Priority")) { priorityItems }
        Button(L("Notunda aç", "Open in its note"), systemImage: "note.text", action: openNote)
        Button(L("Kopyala", "Copy"), systemImage: "doc.on.doc") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(meta.title, forType: .string)
        }
        Divider()
        Button(L("Sil", "Delete"), systemImage: "trash", role: .destructive) { page.delete(todo) }
    }

    /// The edited words, with any day or priority typed in them taking the place of the old ones.
    private func commit() {
        guard page.editing == todo.id else { return }
        page.editing = nil
        let typed = TodoQuick.parse(draft)
        guard !typed.title.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        var next = meta
        next.title = typed.title
        if typed.due != nil { next.due = typed.due; next.timed = typed.timed }
        if typed.priority != .none { next.priority = typed.priority }
        if next != meta { NoteStore.shared.setBody(todo, next.body()) }
    }
}

/// A calendar and, if you want one, a time.
private struct TodoDatePicker: View {
    let meta: TodoMeta
    let save: (Date, Bool) -> Void
    @State private var date = Date()
    @State private var timed = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            DatePicker("", selection: $date, displayedComponents: .date).datePickerStyle(.graphical).labelsHidden()
            Toggle(L("Saat", "Time"), isOn: $timed)
            if timed {
                DatePicker(L("Saat", "Time"), selection: $date, displayedComponents: .hourAndMinute).labelsHidden()
            }
            HStack {
                Spacer()
                Button(L("Vazgeç", "Cancel")) { dismiss() }
                Button(L("Kaydet", "Save")) {
                    save(timed ? date : Calendar.current.startOfDay(for: date), timed)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(Theme.Spacing.l)
        .frame(width: 260)
        .onAppear {
            date = meta.due ?? Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: Date()) ?? Date()
            timed = meta.timed
        }
    }
}

/// The to-do page's bar: "To-dos", then grouping, reminders and clearing.
struct KomutaTodosBar: View {
    @Bindable var page = TodoPageState.shared
    @AppStorage("todoReminders") private var reminders = true

    var body: some View {
        HStack(spacing: Theme.Spacing.s) {
            Text(verbatim: KomutaPage.todos.title).font(Theme.bodyStrong).foregroundStyle(Theme.text).lineLimit(1)
            Spacer(minLength: 0)
            HStack(spacing: BarButton.spacing) {
                BarButton(symbol: "plus", help: L("Yeni yapılacak (⌘N)", "New to-do (⌘N)")) { page.focusAdd += 1 }
                BarMenu(symbol: "ellipsis", help: L("Daha fazla", "More")) {
                    Toggle(L("Tümü'nde nota göre grupla", "Group All by note"), isOn: $page.byNote)
                    Toggle(L("Günü gelince hatırlat", "Remind me on the day"), isOn: Binding(get: { reminders }, set: { on in
                        reminders = on
                        TodoReminders.sync(NoteStore.shared.todos)
                    }))
                    Divider()
                    Button(L("Bitenleri notlardan temizle", "Clear done ones from the notes"), systemImage: "trash") {
                        withAnimation { NoteStore.shared.removeDone() }
                    }
                    .disabled(!NoteStore.shared.todos.contains(where: \.done))
                    Button(L("Notlar'a git", "Go to Notes"), systemImage: "note.text") { KomutaWindow.show(.notes) }
                }
            }
        }
    }
}
