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
                    .frame(width: 260)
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
                Button("") { NoteWindow.editor?.toggleList(.checklist) }.keyboardShortcut("l", modifiers: .command)
                Button("") { NoteWindow.editor?.toggleList(.bullet) }.keyboardShortcut("l", modifiers: [.command, .shift])
                Button("") { NoteWindow.editor?.wrap("**") }.keyboardShortcut("b", modifiers: .command)
                Button("") { NoteWindow.editor?.wrap("_") }.keyboardShortcut("i", modifiers: .command)
                Button("") { NoteWindow.copyCurrent() }.keyboardShortcut("c", modifiers: [.command, .shift])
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
}

/// The notes column: search, a new note, then every note last edited first, on the chat list's grid.
private struct KomutaNoteList: View {
    @State private var query = ""
    private let store = NoteStore.shared

    var body: some View {
        let notes = store.sorted.filter { !$0.isEmpty || $0.id == store.currentID }
            .filter { query.isEmpty || Fuzzy.contains(query, $0.text) }
        VStack(alignment: .leading, spacing: 0) {
            SidebarSearchField(text: $query, onMove: { move($0, in: notes) }) { if let first = notes.first { open(first.id) } }
                .padding(.horizontal, Theme.sidebarInset)
                .padding(.top, Theme.Spacing.s)
                .padding(.bottom, Theme.Spacing.xs)
            KomutaNewNoteRow { query = ""; KomutaNotes.new() }
                .padding(.horizontal, Theme.sidebarInset)
                .padding(.bottom, Theme.Spacing.xs)
            if notes.isEmpty {
                Text(query.isEmpty ? L("Notların burada görünür.", "Your notes show up here.")
                                   : L("“\(query)” için sonuç yok.", "No results for “\(query)”."))
                    .font(Theme.small).foregroundStyle(Theme.textMuted)
                    .padding(.horizontal, Theme.sidebarInset + Theme.Spacing.s)
                    .padding(.top, Theme.Spacing.s)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(notes) { note in
                            KomutaNoteRow(note: note, selected: note.id == store.currentID) { open(note.id) }
                                .contextMenu { KomutaNoteActions(note: note) }
                        }
                    }
                    .padding(.horizontal, Theme.sidebarInset)
                    .padding(.bottom, Theme.Spacing.m)
                }
                .scrollIndicators(.never)
            }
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

/// A note in the column: its title and when it changed, its first lines under it, and how far its to-dos got.
private struct KomutaNoteRow: View {
    let note: Note
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: Theme.Spacing.s) {
                    Text(verbatim: note.title).font(Theme.body).foregroundStyle(Theme.text).lineLimit(1)
                    Spacer(minLength: 0)
                    let list = note.checklist
                    if list.total > 0 {
                        Text(verbatim: "\(list.done)/\(list.total)").font(Theme.small).monospacedDigit()
                            .foregroundStyle(list.done == list.total ? Theme.accent : Theme.textMuted).fixedSize()
                    }
                }
                HStack(spacing: Theme.Spacing.s) {
                    Text(note.modified.formatted(.relative(presentation: .named).locale(Format.locale))).fixedSize()
                    if !note.preview.isEmpty { Text(verbatim: note.preview).lineLimit(1) }
                }
                .font(Theme.small).foregroundStyle(Theme.textMuted)
            }
            .padding(.horizontal, Theme.Spacing.s)
            .padding(.vertical, Theme.Spacing.xs)
            .frame(maxWidth: .infinity, minHeight: SidebarGrid.row, alignment: .leading)
            .background(selected ? Theme.hover : hovering ? Theme.track : .clear,
                        in: RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// What can be done with a note, in its row's menu and the bar's ⋯.
private struct KomutaNoteActions: View {
    let note: Note

    var body: some View {
        Button(L("Yüzen pencerede aç", "Open in a floating window"), systemImage: "pip") { NoteWindow.show(note.id) }
        Button(L("Kopyala", "Copy"), systemImage: "doc.on.doc") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(note.text, forType: .string)
        }
        .disabled(note.isEmpty)
        Button(L("Markdown olarak kaydet…", "Save as Markdown…"), systemImage: "square.and.arrow.down") { NoteWindow.export(note) }
            .disabled(note.isEmpty)
        Divider()
        Button(L("Notu sil…", "Delete note…"), systemImage: "trash", role: .destructive) { NoteWindow.delete(note) }
    }
}

/// Words, to-dos and when it changed, under the note.
private struct KomutaNoteFooter: View {
    let note: Note

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { _ in
            HStack(spacing: Theme.Spacing.m) {
                Text(L("\(note.words) kelime", "\(note.words) words"))
                let list = note.checklist
                if list.total > 0 {
                    Label("\(list.done)/\(list.total)", systemImage: list.done == list.total ? "checkmark.circle.fill" : "checklist")
                        .foregroundStyle(list.done == list.total ? Theme.accent : Theme.textMuted)
                }
                Spacer()
                Text(note.modified.formatted(.relative(presentation: .named).locale(Format.locale)))
            }
            .font(Theme.small)
            .foregroundStyle(Theme.textMuted)
            .padding(.horizontal, Theme.Spacing.m)
            .frame(height: Theme.launcherFooter)
        }
    }
}

/// The notes page's bar: the list and a new note, then "Notes / Title" and the note's menu.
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
            Text(verbatim: KomutaPage.notes.title).font(Theme.body).foregroundStyle(Theme.textMuted).lineLimit(1)
            if let note = store.current {
                Text(verbatim: "/").font(Theme.body).foregroundStyle(Theme.textMuted.opacity(0.6))
                Text(verbatim: note.title).font(Theme.bodyStrong).foregroundStyle(Theme.text).lineLimit(1)
            }
            Spacer(minLength: 0)
            if let note = store.current {
                HStack(spacing: BarButton.spacing) {
                    BarButton(symbol: "pip", help: L("Yüzen pencerede aç", "Open in a floating window")) { NoteWindow.show(note.id) }
                    BarMenu(symbol: "ellipsis", help: L("Daha fazla", "More")) { KomutaNoteActions(note: note) }
                }
            }
        }
    }
}

// MARK: - To-dos

/// Every checklist line of every note in one place: tick it here and it's ticked in its note. New ones go to the
/// "To-dos" note.
struct KomutaTodosPage: View {
    let state: KomutaState
    @AppStorage("komutaTodosShowDone") private var showDone = false
    private let store = NoteStore.shared

    var body: some View {
        let todos = store.todos
        let open = todos.filter { !$0.done }
        let done = todos.filter(\.done)
        let groups = open.map(\.note).reduce(into: [UUID]()) { if !$0.contains($1) { $0.append($1) } }
        KomutaScroll {
            HStack(alignment: .center, spacing: Theme.Spacing.m) {
                ShellPageHeader(symbol: KomutaPage.todos.symbol, title: KomutaPage.todos.title, subtitle: KomutaPage.todos.subtitle)
                if !done.isEmpty {
                    Button(showDone ? L("Bitenleri gizle", "Hide done") : L("Bitenleri göster (\(done.count))", "Show done (\(done.count))")) {
                        withAnimation(.easeOut(duration: 0.2)) { showDone.toggle() }
                    }
                }
            }
            KomutaCard(L("Yeni", "New")) {
                KomutaAddRow(placeholder: L("Yapılacak ekle ve ↩ bas…", "Add a to-do and press ↩…")) { store.addTodo($0) }
            }
            if open.isEmpty && (done.isEmpty || !showDone) {
                KomutaEmpty(symbol: "checklist", title: done.isEmpty ? L("Yapılacak yok", "Nothing to do") : L("Hepsi bitti", "All done"),
                            text: L("Yukarıya yaz ya da bir notta ⌘L ile liste yap: her nottaki yapılacaklar burada toplanır.",
                                    "Type one above, or make a list in any note with ⌘L: every note's to-dos gather here."))
            } else {
                KomutaMasonry(items: groups, most: 3) { id in
                    let items = open.filter { $0.note == id }
                    KomutaCard(items.first?.noteTitle, summary: "\(items.count)") {
                        ForEach(items) { KomutaTodoRow(todo: $0, state: state) }
                    }
                }
                if showDone && !done.isEmpty {
                    KomutaCard(L("Bitenler", "Done"), summary: "\(done.count)") {
                        ForEach(done) { KomutaTodoRow(todo: $0, state: state) }
                        Divider().padding(.horizontal, Theme.menuInset)
                        PanelRow(icon: .symbol("trash"), title: L("Bitenleri notlardan sil", "Remove done ones from the notes"),
                                 titleColor: Theme.textMuted, hoverable: true, action: { store.removeDone() }) { _ in EmptyView() }
                    }
                    .frame(maxWidth: Theme.komutaColumn * 1.5, alignment: .leading)
                }
            }
        }
    }
}

/// A to-do: its box (click the row to tick it), the words, and on hover a way to its note.
private struct KomutaTodoRow: View {
    let todo: NoteTodo
    let state: KomutaState

    var body: some View {
        PanelRow(icon: .symbol(todo.done ? "checkmark.circle.fill" : "circle"), title: todo.text,
                 titleColor: todo.done ? Theme.textMuted : nil, hoverable: true,
                 action: { withAnimation(.easeOut(duration: 0.2)) { NoteStore.shared.toggle(todo) } }) { hovering in
            if hovering {
                InlineButton(L("Nota git", "Open note")) {
                    NoteStore.shared.select(todo.note)
                    state.go(.notes)
                }
            }
        }
        .strikethrough(todo.done, color: Theme.textMuted)
        .accessibilityValue(todo.done ? L("bitti", "done") : L("bekliyor", "to do"))
    }
}
