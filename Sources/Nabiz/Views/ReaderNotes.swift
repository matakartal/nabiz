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
        HStack(spacing: Theme.Spacing.xs) {
            item(L("Sarı", "Yellow"), "highlighter", help: L("Sarıyla işaretle (⌘Y)", "Highlight in yellow (⌘Y)")) { perform(.highlight) }
            item(L("Altını çiz", "Underline"), "underline", help: L("Altını çiz (⌘U)", "Underline (⌘U)")) { perform(.underline) }
            item(L("Not", "Note"), "square.and.pencil", help: L("Not ekle", "Add a note")) { perform(.note) }
            if marked {
                item(L("Kaldır", "Remove"), "eraser", help: L("İşareti kaldır", "Remove the mark")) { perform(.clear) }
            }
            Rectangle().fill(Theme.hairline).frame(width: 1, height: 18)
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
            item(nil, "doc.on.doc", help: L("Yeriyle kopyala", "Copy with its place")) { perform(.copy) }
        }
        .padding(.horizontal, Theme.Spacing.s)
        .padding(.vertical, Theme.Spacing.xs)
        .background { MenuMaterial().clipShape(Capsule()) }
        .overlay { Capsule().strokeBorder(Theme.hairline) }
    }

    private func item(_ title: String?, _ symbol: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            if let title { Label(title, systemImage: symbol).font(Theme.body) } else { Image(systemName: symbol).font(Theme.body) }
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
        case .highlight: text.background(Theme.marker)
        case .underline: text.underline(true, color: Theme.accent)
        case nil: text.foregroundStyle(Theme.textMuted)
        }
    }
}

/// The AI on the right of the reading page: the conversation, the verses waiting to go with your question, the box.
struct ReaderChatPanel: View {
    @Bindable var chat: ReaderChat
    @FocusState private var focused: Bool

    var body: some View {
        let conversation = chat.conversation
        let engine = conversation?.engine ?? AIEngines.shared.resolve(AIEngine.chosen) ?? .onDevice
        VStack(spacing: 0) {
            HStack(spacing: Theme.Spacing.s) {
                Image(systemName: "sparkles").foregroundStyle(Theme.textMuted)
                Text(L("AI ile konuş", "Talk with AI")).font(Theme.bodyStrong)
                Spacer(minLength: 0)
                if let conversation {
                    RowButton(symbol: "arrow.up.forward.app", help: L("AI penceresinde aç", "Open in the AI window")) {
                        AIChatWindow.show(conversation)
                    }
                    RowButton(symbol: "square.and.pencil", help: L("Yeni sohbet", "New chat")) { chat.newChat() }
                }
                RowButton(symbol: "xmark", help: L("Kapat", "Close")) { chat.toggle() }
            }
            .padding(.horizontal, Theme.Spacing.m)
            .frame(height: 40)
            Rectangle().fill(Theme.hairline).frame(height: 1)
            if let conversation, !conversation.messages.isEmpty {
                AITranscriptView(conversation: conversation, compact: true)
            } else {
                VStack(spacing: Theme.Spacing.s) {
                    Spacer()
                    Image(systemName: "sparkles").font(Theme.scaled(Theme.chatText * 1.73)).foregroundStyle(Theme.textMuted.opacity(0.6))
                    Text(L("Okurken bir ayeti ya da kelimeleri seç, \"AI'ya sor\"a bas: açıklasın, bağlamını anlatsın ya da kendi sorunu sor. Bugünkü okumanın sonunda özet ve sorular da var.",
                           "Select a verse or some words while reading and press \"Ask AI\": have it explained, hear its context, or ask your own question. Today's reading ends with a summary and questions too."))
                        .font(Theme.small).foregroundStyle(Theme.textMuted).multilineTextAlignment(.center)
                        .padding(.horizontal, Theme.Spacing.l)
                    Spacer()
                }
            }
            if let problem = chat.problem {
                Text(verbatim: problem).font(Theme.small).foregroundStyle(Theme.warning.mark)
                    .padding(.horizontal, Theme.Spacing.m).padding(.top, Theme.Spacing.xs)
            }
            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                if let pending = chat.pending {
                    HStack(spacing: Theme.Spacing.xs) {
                        Image(systemName: "book.closed").font(Theme.small)
                        Text(verbatim: pending.name).font(Theme.small).lineLimit(1)
                        Button { chat.pending = nil } label: { Image(systemName: "xmark").font(Theme.small) }
                            .buttonStyle(.borderless)
                            .help(L("Ayetleri çıkar", "Leave the verses out"))
                    }
                    .foregroundStyle(Theme.textMuted)
                    .padding(.horizontal, Theme.Spacing.s)
                    .padding(.vertical, Theme.Spacing.xs)
                    .background(Theme.hover, in: Capsule())
                }
                HStack(alignment: .bottom, spacing: Theme.Spacing.s) {
                    TextField(chat.pending == nil ? L("Bir şey sor…", "Ask something…") : L("Bu ayetler hakkında sor…", "Ask about these verses…"),
                              text: $chat.draft, axis: .vertical)
                        .textFieldStyle(.plain)
                        .font(Theme.body)
                        .lineLimit(1...6)
                        .focused($focused)
                        .onSubmit { chat.send() }
                        .onExitCommand { if conversation?.isRunning == true { conversation?.stop() } else { chat.toggle() } }
                    AISendButton(engine: engine, running: conversation?.isRunning == true,
                                 enabled: !chat.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) {
                        if conversation?.isRunning == true { conversation?.stop() } else { chat.send() }
                    }
                }
            }
            .padding(Theme.Spacing.s)
            .background(Theme.field.opacity(0.7), in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).strokeBorder(Theme.hairline) }
            .padding(Theme.Spacing.s)
        }
        .onAppear { focused = true }
        .onChange(of: chat.focus) { focused = true }
    }
}
