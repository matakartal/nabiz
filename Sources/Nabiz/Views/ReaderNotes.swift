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

/// The bar under a reading page while something is selected: highlight, underline, a note, the AI, copy.
struct ReaderSelectionBar: View {
    let selection: ReaderSelection
    /// Some of it is marked already, so it can be cleared.
    let marked: Bool
    let perform: (ReaderAction) -> Void

    var body: some View {
        // Whatever fits the page: with words, then icons only, then icons on two rows.
        ViewThatFits(in: .horizontal) {
            capsule { HStack(spacing: Theme.Spacing.xs) { colours; actions(labels: true); ai(label: true) } }
            capsule { HStack(spacing: Theme.Spacing.xs) { colours; actions(labels: false); ai(label: false) } }
            capsule {
                VStack(spacing: Theme.Spacing.xs) {
                    HStack(spacing: Theme.Spacing.xs) { colours; ai(label: false) }
                    HStack(spacing: Theme.Spacing.xs) { actions(labels: false) }
                }
            }
        }
        .padding(.horizontal, Theme.Spacing.m)
    }

    /// A floating control over the text, so it stands off it like a menu does: raised, outlined, a soft shadow.
    private func capsule(@ViewBuilder _ content: () -> some View) -> some View {
        content()
            .fixedSize()
            .padding(.horizontal, Theme.Spacing.s)
            .padding(.vertical, Theme.Spacing.xs)
            .background(Theme.surfaceRaised, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).strokeBorder(Theme.textMuted.opacity(0.35)) }
            .shadow(color: .black.opacity(0.25), radius: 12, y: 4)
    }

    /// One dot per highlighter colour; ⌘Y uses the last one.
    private var colours: some View {
        HStack(spacing: Theme.Spacing.xs) {
            Image(systemName: "highlighter").font(Theme.body).foregroundStyle(Theme.textMuted)
            ForEach(MarkerColor.allCases, id: \.self) { colour in
                Button { perform(.highlight(colour)) } label: {
                    Circle().fill(Theme.marker(colour)).overlay { Circle().strokeBorder(Theme.textMuted.opacity(0.4)) }
                        .frame(width: 16, height: 16)
                }
                .buttonStyle(.plain)
                .help(colour == MarkerColor.last ? L("\(colour.title) ile işaretle (⌘Y)", "Highlight \(colour.title.lowercased()) (⌘Y)")
                                                 : L("\(colour.title) ile işaretle", "Highlight \(colour.title.lowercased())"))
                .accessibilityLabel(colour.title)
            }
        }
        .padding(.horizontal, Theme.Spacing.s)
    }

    @ViewBuilder
    private func actions(labels: Bool) -> some View {
        item(labels ? L("Altını çiz", "Underline") : nil, "underline", help: L("Altını çiz (⌘U)", "Underline (⌘U)")) { perform(.underline) }
        item(labels ? L("Not", "Note") : nil, "square.and.pencil", help: L("Not ekle", "Add a note")) { perform(.note) }
        item(nil, "bookmark", help: L("Yer imi ekle ya da kaldır (⌘D)", "Add or remove a bookmark (⌘D)")) { perform(.bookmark) }
        item(nil, "speaker.wave.2", help: L("Buradan sesli oku", "Read aloud from here")) { perform(.listen) }
        if marked {
            item(labels ? L("Kaldır", "Remove") : nil, "eraser", help: L("İşareti kaldır", "Remove the mark")) { perform(.clear) }
        }
        item(nil, "doc.on.doc", help: L("Yeriyle kopyala", "Copy with its place")) { perform(.copy) }
    }

    private func ai(label: Bool) -> some View {
        HStack(spacing: Theme.Spacing.xs) {
            Rectangle().fill(Theme.hairline).frame(width: 1, height: 18)
            Menu {
                ForEach(ReaderAITask.forSelection, id: \.self) { task in
                    Button(task.title, systemImage: task.symbol) { perform(.ask(task)) }
                }
            } label: {
                if label {
                    Label(L("AI'ya sor", "Ask AI"), systemImage: "sparkles").font(Theme.body)
                } else {
                    Image(systemName: "sparkles").font(Theme.body)
                }
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .padding(.horizontal, Theme.Spacing.s)
            .help(L("Seçtiğini sağdaki AI ile konuş", "Talk about it with the AI on the right"))
            .accessibilityLabel(L("AI'ya sor", "Ask AI"))
        }
    }

    private func item(_ title: String?, _ symbol: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            if let title { Label(title, systemImage: symbol).font(Theme.body).fixedSize() } else { Image(systemName: symbol).font(Theme.body) }
        }
        .buttonStyle(.borderless)
        .padding(.horizontal, Theme.Spacing.s)
        .padding(.vertical, Theme.Spacing.xs)
        .help(help)
        .accessibilityLabel(help)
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
