// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import SwiftUI

/// A note being written on a selection, or an existing one being edited.
struct ReaderNoteEdit: Identifiable {
    let id = UUID()
    var markID: UUID?
    /// The mark the note goes on when it's new (saved only if the note isn't empty).
    var newMark: ReadingMark?
    var label: String
    var quote: String
    var text: String
}

/// The bar under a reading page while something is selected: what is selected, the highlighter colours, underline, a
/// note, a bookmark, reading aloud, copy and the AI. What the selection already has shows as on, and turning it on
/// again takes it off.
struct ReaderSelectionBar: View {
    /// Where the selection is ("Bakara 255–257").
    let label: String
    /// The colour it's highlighted in, if it is.
    let colour: MarkerColor?
    let underlined: Bool
    let bookmarked: Bool
    let noted: Bool
    let perform: (ReaderAction) -> Void

    var body: some View {
        // Whatever fits the page: in one row, or the tools on two.
        ViewThatFits(in: .horizontal) {
            card { HStack(spacing: Theme.Spacing.xs) { colours; divider; tools; divider; ai } }
            card {
                VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                    HStack(spacing: Theme.Spacing.xs) { colours; divider; ai }
                    HStack(spacing: Theme.Spacing.xs) { tools }
                }
            }
        }
        .padding(.horizontal, Theme.Spacing.m)
    }

    /// A floating card over the text: what is selected on top, the tools under it.
    private func card(@ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            HStack(spacing: Theme.Spacing.s) {
                Image(systemName: "text.cursor").font(Theme.small).foregroundStyle(Theme.accent)
                Text(verbatim: label).font(Theme.smallStrong).foregroundStyle(Theme.text).lineLimit(1)
                Text(L("seçili", "selected")).font(Theme.small).foregroundStyle(Theme.textMuted).fixedSize()
                Spacer(minLength: Theme.Spacing.s)
                BarButton(symbol: "xmark", help: L("Seçimi bırak (Esc)", "Deselect (Esc)")) { perform(.deselect) }
            }
            .padding(.leading, Theme.Spacing.s)
            content().fixedSize()
        }
        .padding(Theme.Spacing.s)
        .fixedSize()
        // The window's own material, like a menu over the page, with a hairline edge.
        .background { MenuMaterial(blending: .withinWindow).clipShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)) }
        .overlay { RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).strokeBorder(Theme.hairline) }
        .shadow(color: .black.opacity(0.2), radius: 10, y: 3)
    }

    private var divider: some View { Rectangle().fill(Theme.hairline).frame(width: 1, height: 18) }

    /// One dot per highlighter colour; the one it's painted in has a ring and a tick, and takes it off.
    private var colours: some View {
        HStack(spacing: Theme.Spacing.xs) {
            ForEach(MarkerColor.allCases, id: \.self) { item in
                let on = colour == item
                ReaderToolButton(help: on ? L("İşareti kaldır", "Remove the highlight")
                                     : item == MarkerColor.last ? L("\(item.title) ile işaretle (⌘Y)", "Highlight \(item.title.lowercased()) (⌘Y)")
                                     : L("\(item.title) ile işaretle", "Highlight \(item.title.lowercased())"),
                                 active: false) {
                    perform(on ? .unmark(underline: false) : .highlight(item))
                } label: {
                    Circle().fill(Theme.markerSolid(item))
                        .overlay { Circle().strokeBorder(on ? Theme.accent : Theme.textMuted.opacity(0.4), lineWidth: on ? 2 : 1) }
                        .overlay {
                            if on { Image(systemName: "checkmark").font(Theme.smallStrong).imageScale(.small).foregroundStyle(Theme.text) }
                        }
                        .frame(width: 16, height: 16)
                }
                .accessibilityLabel(item.title)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    @ViewBuilder
    private var tools: some View {
        tool("underline", on: underlined, help: underlined ? L("Alt çizgiyi kaldır", "Remove the underline") : L("Altını çiz (⌘U)", "Underline (⌘U)")) {
            perform(underlined ? .unmark(underline: true) : .underline)
        }
        tool(noted ? "note.text" : "square.and.pencil", on: noted, help: noted ? L("Notu düzenle", "Edit the note") : L("Not ekle", "Add a note")) {
            perform(.note)
        }
        tool(bookmarked ? "bookmark.fill" : "bookmark", on: bookmarked,
             help: bookmarked ? L("Yer imini kaldır (⌘D)", "Remove the bookmark (⌘D)") : L("Yer imi ekle (⌘D)", "Bookmark (⌘D)")) {
            perform(.bookmark)
        }
        tool("speaker.wave.2", on: false, help: L("Buradan sesli oku", "Read aloud from here")) { perform(.listen) }
        tool("doc.on.doc", on: false, help: L("Yeriyle kopyala", "Copy with its place")) { perform(.copy) }
    }

    private func tool(_ symbol: String, on: Bool, help: String, action: @escaping () -> Void) -> some View {
        ReaderToolButton(help: help, active: on, action: action) {
            Image(systemName: symbol).font(Theme.body).foregroundStyle(on ? Theme.accent : Theme.text)
        }
    }

    private var ai: some View {
        Menu {
            ForEach(ReaderAITask.forSelection, id: \.self) { task in
                Button(task.title, systemImage: task.symbol) { perform(.ask(task)) }
            }
        } label: {
            Label(L("AI'ya sor", "Ask AI"), systemImage: "sparkles").font(Theme.body)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .padding(.horizontal, Theme.Spacing.s)
        .help(L("Seçtiğini sağdaki AI ile konuş", "Talk about it with the AI on the right"))
    }
}

/// A button in the selection bar: a soft fill under the pointer, and a tinted one while it's on.
struct ReaderToolButton<Content: View>: View {
    let help: String
    let active: Bool
    let action: () -> Void
    @ViewBuilder let label: () -> Content
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            label()
                .frame(width: 28, height: 26)
                .background(active ? Theme.accent.opacity(0.18) : hovering ? Theme.hover : .clear,
                            in: RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(help)
        .accessibilityLabel(help)
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

/// Writing or editing a note: where it is, the words it's on, the note.
struct ReaderNoteSheet: View {
    let edit: ReaderNoteEdit
    let close: () -> Void
    @State private var text = ""
    @State private var confirmDelete = false
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            Text(verbatim: edit.label).font(Theme.title)
            if !edit.quote.isEmpty {
                Text(verbatim: "«\(edit.quote)»").font(Theme.body).foregroundStyle(Theme.textMuted)
                    .lineLimit(4).help(edit.quote) // nabiz-ui: ignore the marked words in a sheet, not a panel row
            }
            TextEditor(text: $text)
                .font(Theme.body)
                .focused($focused)
                .scrollContentBackground(.hidden)
                .padding(Theme.Spacing.s)
                .frame(minHeight: 140)
                .background(Theme.field, in: RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous))
            HStack {
                if edit.markID != nil {
                    Button(L("Notu sil", "Delete the note"), role: .destructive) { confirmDelete = true }
                }
                Spacer()
                Button(L("Vazgeç", "Cancel")) { close() }.keyboardShortcut(.cancelAction)
                Button(L("Kaydet", "Save")) { save() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(Theme.Spacing.xl)
        .frame(width: 460)
        .onAppear {
            text = edit.text
            focused = true
        }
        .confirmationDialog(L("Bu not silinsin mi?", "Delete this note?"), isPresented: $confirmDelete) {
            Button(L("Sil", "Delete"), role: .destructive) {
                if let id = edit.markID { ReadingMarkStore.shared.setNote(id, "") }
                close()
            }
        } message: {
            Text(verbatim: edit.label)
        }
    }

    private func save() {
        let note = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let id = edit.markID {
            ReadingMarkStore.shared.setNote(id, note)
        } else if var mark = edit.newMark, !note.isEmpty {
            mark.note = note
            ReadingMarkStore.shared.add(mark)
        }
        close()
    }
}

/// One mark on the notes page: where it is, the words as marked, your note; edit and delete on hover.
struct ReaderMarkRow: View {
    let mark: ReadingMark
    let label: String
    let open: () -> Void
    let edit: () -> Void
    @State private var hovering = false
    @State private var confirmDelete = false

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            HStack(spacing: Theme.Spacing.s) {
                Text(verbatim: label).font(Theme.bodyStrong)
                Spacer(minLength: 0)
                RowButton(symbol: "square.and.pencil", help: L("Notu düzenle", "Edit the note")) { edit() }
                    .opacity(hovering ? 1 : 0)
                RowButton(symbol: "trash", help: L("Sil", "Delete")) { confirmDelete = true }
                    .opacity(hovering ? 1 : 0)
            }
            if !mark.quote.isEmpty {
                quote
            }
            if mark.hasNote {
                Text(verbatim: mark.note).font(Theme.body).foregroundStyle(Theme.text)
                    .padding(.leading, Theme.Spacing.m)
                    .overlay(alignment: .leading) { Rectangle().fill(Theme.accent).frame(width: 2) }
            }
        }
        .padding(.vertical, Theme.Spacing.m)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.hairline).frame(height: 1) }
        .contentShape(Rectangle())
        .onTapGesture { open() }
        .onHover { hovering = $0 }
        .help(L("Ayete git", "Go to the verse"))
        .confirmationDialog(L("Bu işaret silinsin mi?", "Delete this mark?"), isPresented: $confirmDelete) {
            Button(L("Sil", "Delete"), role: .destructive) { ReadingMarkStore.shared.delete(mark.id) }
        } message: {
            Text(verbatim: label)
        }
    }

    @ViewBuilder
    private var quote: some View {
        let text = Text(verbatim: mark.quote).font(Theme.body).foregroundStyle(Theme.text)
        switch mark.style {
        case .highlight: text.background(Theme.marker(mark.color ?? .yellow))
        case .underline: text.underline(true, color: Theme.accent)
        case nil: text.foregroundStyle(Theme.textMuted)
        }
    }
}

/// The AI on the right of the reading page: the AI chat as it is in its own window (messages, box, models,
/// attachments), under a small bar to open it there, start over or close.
struct ReaderChatPanel: View {
    let chat: ReaderChat

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: Theme.Spacing.s) {
                Image(systemName: "sparkles").foregroundStyle(Theme.textMuted)
                Text(verbatim: chat.state.conversation?.title ?? L("AI ile konuş", "Talk with AI"))
                    .font(Theme.bodyStrong).lineLimit(1)
                Spacer(minLength: 0)
                if let conversation = chat.state.conversation {
                    RowButton(symbol: "arrow.up.forward.app", help: L("AI penceresinde aç", "Open in the AI window")) {
                        AIChatWindow.show(conversation)
                    }
                    RowButton(symbol: "square.and.pencil", help: L("Yeni sohbet", "New chat")) { chat.state.newChat() }
                }
                RowButton(symbol: "xmark", help: L("Kapat", "Close")) { chat.toggle() }
            }
            .padding(.horizontal, Theme.Spacing.m)
            .frame(height: 40)
            Rectangle().fill(Theme.hairline).frame(height: 1)
            AIChatDetail(state: chat.state)
        }
    }
}

/// A bookmark on the notes page: where it is and the verse's start; remove on hover.
struct ReaderBookmarkRow: View {
    let label: String
    let text: String
    let open: () -> Void
    let remove: () -> Void
    @State private var hovering = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.s) {
            Image(systemName: "bookmark.fill").font(Theme.small).foregroundStyle(Theme.accent)
            Text(verbatim: label).font(Theme.bodyStrong).fixedSize()
            Text(verbatim: text).font(Theme.body).foregroundStyle(Theme.textMuted).lineLimit(1).help(text)
            Spacer(minLength: 0)
            RowButton(symbol: "bookmark.slash", help: L("Yer imini kaldır", "Remove the bookmark")) { remove() }
                .opacity(hovering ? 1 : 0)
        }
        .padding(.vertical, Theme.Spacing.xs)
        .contentShape(Rectangle())
        .onTapGesture { open() }
        .onHover { hovering = $0 }
    }
}
