// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import SwiftUI
import PDFKit
import UniformTypeIdentifiers

// MARK: - Window

/// The AI chat, a page of Komuta shaped like the AI apps: your chats in a column of their own (pinned, folders, by
/// date or by AI), the conversation beside them and the message box at the bottom; the chat's title and menu in
/// Komuta's bar.
@MainActor
enum AIChatWindow {
    static let state = AIChatState()

    /// The chat is on screen: Komuta open on its chat page.
    static var isVisible: Bool { KomutaWindow.isShowing(.chat) }

    /// The shortcut: opens the chat, or closes Komuta when the chat is already in front.
    static func toggle() {
        if KomutaWindow.isShowing(.chat) && KomutaWindow.isKey { KomutaWindow.close() } else { show() }
    }

    /// Opens a chat, or a new one with nothing given.
    static func show(_ conversation: AIConversation? = nil) {
        prepare()
        if let conversation {
            AIChatStore.shared.touch(conversation)
            state.select(conversation)
        } else if !isVisible {
            state.newChat()
        }
        KomutaWindow.show(.chat)
        state.conversation?.unread = false
        state.focusComposer += 1
    }

    /// The chat page with its limits open, where the overview's AI rows lead.
    static func showLimits() {
        prepare()
        KomutaWindow.show(.chat)
        // The bar's button has to be on screen before its popover can open from it.
        DispatchQueue.main.async { state.limitsOpen = true }
    }

    /// The engines and the saved chats, read before the chat page shows (also when it is opened from Komuta's sidebar).
    static func prepare() {
        AIEngines.shared.refreshIfNeeded()
        AIChatStore.shared.loadIfNeeded()
        AIChatStore.shared.archiveUnused()
    }
}

/// Text you add to a message: a file, a long paste, the clipboard.
struct AIAttachment: Identifiable, Equatable {
    let id = UUID()
    var name: String
    var text: String
    var symbol = "doc.plaintext"
    /// An image's file name in `AIImages.folder`; `text` is then what was read from it.
    var image: String?
}

@MainActor
@Observable
final class AIChatState {
    var selection: UUID? {
        didSet {
            guard selection != oldValue else { return }
            if !navigating {
                if let oldValue { back.removeAll { $0 == oldValue }; back.append(oldValue) }
                if back.count > 50 { back.removeFirst() }
                forward.removeAll()
            }
            // Leaving a chat mid-edit puts its messages back; each chat keeps its own half-written message (what was
            // in the box before the edit, not the message being edited, which is back in the chat).
            let beforeEdit = editing?.chat == oldValue ? editing?.draft : nil
            cancelEdit()
            finding = false
            sideDraft = ""
            drafts[oldValue] = (editing == nil ? beforeEdit : nil) ?? Draft(text: draft, attachments: attachments)
            let next = drafts.removeValue(forKey: selection) ?? Draft()
            draft = next.text
            attachments = next.attachments
            if let chat = conversation, chat.unread { chat.unread = false; AIChatStore.shared.scheduleSave() }
            if let selection { AINotifications.clear(selection) }
        }
    }
    /// The chats you opened before (back, ⌘[) and the ones you came back from (forward, ⌘]), like a browser.
    private(set) var back: [UUID] = []
    private(set) var forward: [UUID] = []
    @ObservationIgnored private var navigating = false
    var canGoBack: Bool { back.contains { AIChatStore.shared.conversation($0) != nil } }
    var canGoForward: Bool { forward.contains { AIChatStore.shared.conversation($0) != nil } }

    func goBack() {
        while let id = back.popLast() {
            guard let chat = AIChatStore.shared.conversation(id) else { continue }
            if let selection { forward.append(selection) }
            travel(to: chat)
            return
        }
    }

    func goForward() {
        while let id = forward.popLast() {
            guard let chat = AIChatStore.shared.conversation(id) else { continue }
            if let selection { back.append(selection) }
            travel(to: chat)
            return
        }
    }

    private func travel(to chat: AIConversation) {
        navigating = true
        select(chat)
        navigating = false
    }

    /// Messages written while an answer was still coming, sent one by one as each answer finishes.
    var queued: [UUID: [Queued]] = [:]
    @ObservationIgnored private var finished: NSObjectProtocol?

    struct Queued: Identifiable, Equatable {
        let id = UUID()
        var text: String
        var attachment: String?
        var attachmentName: String?
        var images: [String] = []
    }

    init() {
        finished = NotificationCenter.default.addObserver(forName: .aiAnswerFinished, object: nil, queue: .main) { [weak self] note in
            guard let id = note.object as? UUID else { return }
            let paused = (note.userInfo?["stopped"] as? Bool ?? false) || (note.userInfo?["failed"] as? Bool ?? false)
            MainActor.assumeIsolated {
                guard !paused, let self else { return }
                if self.queued[id]?.isEmpty ?? true { self.suggestNext(for: id) }
                self.sendQueued(in: id)
            }
        }
    }

    /// The next waiting message goes out (after a stop or an error the queue waits for you).
    func sendQueued(in chat: UUID) {
        guard var list = queued[chat], !list.isEmpty, let conversation = AIChatStore.shared.conversation(chat),
              !conversation.isRunning else { return }
        let next = list.removeFirst()
        // A chat that can't take it right now (being edited or summarised) keeps it waiting at the front.
        guard conversation.send(next.text, attachment: next.attachment, attachmentName: next.attachmentName, images: next.images) else { return }
        queued[chat] = list.isEmpty ? nil : list
    }

    /// Stops the answer being written and sends this waiting message now.
    func sendNow(_ item: Queued) {
        guard let conversation, var list = queued[conversation.id], let index = list.firstIndex(of: item) else { return }
        list.remove(at: index)
        list.insert(item, at: 0)
        queued[conversation.id] = list
        if conversation.isRunning { conversation.stop() } else { sendQueued(in: conversation.id) }
        // A stop pauses the queue, so this one goes out by hand once the answer has ended.
        Task { @MainActor in
            for _ in 0..<100 where conversation.isRunning { try? await Task.sleep(for: .milliseconds(30)) }
            sendQueued(in: conversation.id)
        }
    }

    /// Back into the box to change it.
    func editQueued(_ item: Queued) {
        guard let conversation else { return }
        queued[conversation.id]?.removeAll { $0 == item }
        if queued[conversation.id]?.isEmpty == true { queued[conversation.id] = nil }
        draft = item.text
        attachments = Self.attachments(text: item.attachment, name: item.attachmentName, images: item.images)
        focusComposer += 1
    }

    /// What a message carried, as chips in the box again: images as images (their read text rides on the first),
    /// otherwise the attached text.
    static func attachments(text: String?, name: String?, images: [String]) -> [AIAttachment] {
        guard !images.isEmpty else {
            return text.map { [AIAttachment(name: name ?? L("Ek", "Attachment"), text: $0)] } ?? []
        }
        let names = name?.components(separatedBy: ", ") ?? []
        return images.enumerated().map { index, image in
            AIAttachment(name: names.indices.contains(index) ? names[index] : L("Görsel", "Image"),
                         text: index == 0 ? (text ?? "") : "", symbol: "photo", image: image)
        }
    }

    func removeQueued(_ item: Queued) {
        guard let conversation else { return }
        queued[conversation.id]?.removeAll { $0 == item }
        if queued[conversation.id]?.isEmpty == true { queued[conversation.id] = nil }
        AIImages.remove(item.images)
    }

    /// The grey "what you might say next" in the empty box, by chat (Apple's on-device model writes it; Tab takes it).
    var suggestions: [UUID: String] = [:]

    func suggestNext(for chat: UUID) {
        guard Prefs.bool(Prefs.aiSuggest), let conversation = AIChatStore.shared.conversation(chat),
              let answer = conversation.lastAnswer, answer.error == nil, !answer.text.isEmpty,
              let question = conversation.lastQuestion else { return }
        Task { @MainActor in
            guard let next = await OnDeviceAI.suggestion(question: AIAssistant.content(of: question), answer: answer.text),
                  conversation.lastAnswer?.id == answer.id else { return }
            suggestions[chat] = next
        }
    }

    /// Side chats, one per main chat: questions on the side that see the main chat but don't go in it.
    var sideChats: [UUID: AIConversation] = [:]
    var sideOpen = false
    var sideDraft = ""
    /// The AI accounts' limits, open from the bar over the chat.
    var limitsOpen = false

    var side: AIConversation? { selection.flatMap { sideChats[$0] } }

    func toggleSide() {
        guard conversation != nil else { return }
        withAnimation(.easeOut(duration: 0.2)) { sideOpen.toggle() }
    }

    func sendSide() {
        let text = sideDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, let main = conversation else { return }
        let chat: AIConversation
        if let existing = sideChats[main.id] {
            guard !existing.isRunning else { return }
            chat = existing
        } else {
            chat = AIConversation(engine: main.engine, model: main.model)
            sideChats[main.id] = chat
        }
        // The main chat as it is now, each time (it may have moved on).
        chat.sideContext = Self.background(of: main)
        sideDraft = ""
        chat.send(text)
    }

    func resetSide() {
        guard let id = selection else { return }
        sideChats[id]?.stop()
        sideChats[id] = nil
    }

    /// The main chat for a side chat: its summary and its newest messages, within a budget.
    static func background(of chat: AIConversation) -> String {
        var blocks: [String] = []
        var used = 0
        for message in chat.promptMessages.reversed() where message.error == nil && !message.text.isEmpty {
            let tag = message.role == .user ? "user" : "assistant"
            let block = "<\(tag)>\n\(AIAssistant.content(of: message))\n</\(tag)>"
            if used + block.count > 40_000 { break }
            blocks.insert(block, at: 0)
            used += block.count
        }
        let summary = chat.liveSummary.map { "<summary_of_earlier_part>\n\($0)\n</summary_of_earlier_part>\n\n" } ?? ""
        return "<main_chat title=\"\(chat.title)\">\n\(summary)\(blocks.joined(separator: "\n\n"))\n</main_chat>"
    }

    /// Quotes text into the box (as a Markdown quote), to ask about it.
    func quote(_ text: String) {
        let quoted = text.trimmingCharacters(in: .whitespacesAndNewlines)
            .split(separator: "\n", omittingEmptySubsequences: false).map { "> " + $0 }.joined(separator: "\n")
        guard !quoted.isEmpty else { return }
        draft = (draft.isEmpty ? "" : draft.trimmingCharacters(in: .newlines) + "\n\n") + quoted + "\n\n"
        focusComposer += 1
    }

    /// ⇧⌘' or the quote button: what you selected in the chat; the whole answer when nothing is selected.
    func quoteSelection(fallback: String? = nil) {
        if let selected = TranscriptSelection.read(), !selected.isEmpty { quote(selected) } else if let fallback { quote(fallback) }
    }

    /// ⌘1…⌘9: the chats as the sidebar shows them, top to bottom.
    func jump(to number: Int) {
        let store = AIChatStore.shared
        let list = showArchive ? store.archivedChats
            : AIChatSidebar.order(store.active, folders: store.folders.map(\.id),
                                  grouping: AIChatGrouping(rawValue: Prefs.string("aiGroupBy")) ?? .date,
                                  collapsed: Prefs.string("aiCollapsed"))
        guard list.indices.contains(number - 1) else { return }
        select(list[number - 1])
    }

    /// A new chat from this point of the open one.
    func fork(at message: AIMessage) {
        guard let conversation, let branch = conversation.fork(at: message.id) else { return }
        select(branch)
    }
    var draft = ""
    var attachments: [AIAttachment] = []
    /// What you'd written in other chats (nil: the new chat).
    private var drafts: [UUID?: Draft] = [:]
    /// A message of yours being edited: what left the chat, to put back if you cancel.
    var editing: (chat: UUID, removed: [AIMessage], draft: Draft)?
    /// Shows the drop outline while a file is dragged over the window.
    var dropping = false
    /// Find in the open chat (⌘F): the words, the messages that have them, and the one shown.
    var finding = false {
        didSet { if !finding { findQuery = ""; findMatches = []; findIndex = 0 } }
    }
    var findQuery = ""
    var findMatches: [UUID] = []
    var findIndex = 0
    /// Bumped to put the cursor in the find field.
    var focusFind = 0
    /// Bumped to put the cursor in the sidebar search (⌘K).
    var focusSearch = 0

    var findTarget: UUID? { finding && findMatches.indices.contains(findIndex) ? findMatches[findIndex] : nil }

    func startFind() {
        finding = true
        focusFind += 1
    }

    /// Looks again (new words, or new messages); starts at the newest match, since you're usually at the bottom.
    func updateFind() {
        let query = findQuery.trimmingCharacters(in: .whitespaces)
        guard let conversation, !query.isEmpty else { findMatches = []; findIndex = 0; return }
        findMatches = Self.find(query, in: conversation.messages)
        findIndex = max(0, findMatches.count - 1)
    }

    /// The messages holding the words, as the sidebar's search reads them: any case, no accents, ı = i ("KAPI" has
    /// "kapı", "Işık" has "isik").
    static func find(_ query: String, in messages: [AIMessage]) -> [UUID] {
        let words = SettingsIndex.fold(query.trimmingCharacters(in: .whitespaces))
        guard !words.isEmpty else { return [] }
        return messages.filter { message in
            SettingsIndex.fold(message.text).contains(words) || message.attachment.map { SettingsIndex.fold($0).contains(words) } == true
        }.map(\.id)
    }

    /// -1: the match above, 1: the one below (wrapping around).
    func findStep(_ by: Int) {
        guard !findMatches.isEmpty else { return }
        findIndex = (findIndex + by + findMatches.count) % findMatches.count
    }

    /// ⌘⇧C: the newest answer to the clipboard.
    func copyLastAnswer() {
        guard let text = conversation?.lastAnswer?.text, !text.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        Monitor.panelActions.flash(L("Son cevap kopyalandı", "Last answer copied"))
    }

    struct Draft {
        var text = ""
        var attachments: [AIAttachment] = []
    }
    var query = ""
    /// For a chat not started yet.
    var engine: AIEngine = .onDevice
    var model = ""
    /// A new chat started from a folder goes into it.
    var newChatFolder: UUID?
    /// Bumped to put the cursor in the message box.
    var focusComposer = 0
    var renaming: UUID?
    var renamingFolder: UUID?
    var showArchive = false
    var pendingDelete: AIConversation?
    var pendingFolderDelete: AIFolder?
    /// The folder whose instructions are being written.
    var instructionsFolder: AIFolder?

    var conversation: AIConversation? { AIChatStore.shared.conversation(selection) }

    func newChat(in folder: UUID? = nil) {
        selection = nil
        newChatFolder = folder
        engine = AIEngines.shared.resolve(AIEngine.chosen) ?? .onDevice
        model = engine.chosenModel
        focusComposer += 1
    }

    func select(_ conversation: AIConversation) {
        if conversation.archived { showArchive = true }
        selection = conversation.id
        focusComposer += 1
    }

    var canSend: Bool {
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !attachments.isEmpty
    }

    /// Sends what's in the box (or the given text) to the open chat, starting one if needed.
    func send(_ text: String? = nil, attachment: String? = nil, prompt: String? = nil, attachmentName: String? = nil) {
        // While the chat is being summarised nothing new goes in; what you wrote stays in the box until it's done.
        if let conversation, conversation.compacting { return }
        let fromBox = text == nil
        let text = text ?? draft
        var attachment = attachment
        var attachmentName = attachmentName
        let images = fromBox ? attachments.compactMap(\.image) : []
        if fromBox, !attachments.isEmpty {
            attachment = attachments.count == 1 ? attachments[0].text
                : attachments.map { "<\($0.name)>\n\($0.text)\n</\($0.name)>" }.joined(separator: "\n\n")
            attachmentName = attachments.map(\.name).joined(separator: ", ")
        }
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || attachment != nil else { return }
        let typed = (draft, attachments)
        if fromBox {
            draft = ""
            attachments = []
        }
        // The edit is final now: the pictures of the messages it replaced go, unless they're being sent again.
        if let editing {
            let kept = Set(images)
            AIImages.remove(editing.removed.flatMap { $0.images ?? [] }.filter { !kept.contains($0) })
            AIChatStore.shared.conversation(editing.chat)?.endEdit()
        }
        editing = nil
        if let selection { suggestions[selection] = nil }
        let conversation: AIConversation
        if let current = self.conversation {
            conversation = current
        } else {
            conversation = AIConversation(engine: engine, model: model)
            conversation.folder = newChatFolder
            AIChatStore.shared.touch(conversation)
            selection = conversation.id
        }
        guard conversation.isRunning else {
            // Refused (the chat is busy with something else): what you wrote goes back in the box instead of being lost.
            if !conversation.send(text, attachment: attachment, prompt: prompt, attachmentName: attachmentName, images: images), fromBox {
                (draft, attachments) = typed
            }
            return
        }
        // Sent while it writes: it waits its turn, and goes out when this answer is done ("Send now" stops it instead).
        queued[conversation.id, default: []].append(Queued(text: text, attachment: attachment, attachmentName: attachmentName, images: images))
    }

    /// Puts a message of yours back in the box to change and send again.
    /// Until you send, the edit can be cancelled (esc, or "Cancel" over the box) and the chat comes back as it was.
    func edit(_ message: AIMessage) {
        cancelEdit()
        guard let conversation, let removed = conversation.takeBack(message.id), let taken = removed.first else { return }
        editing = (conversation.id, removed, Draft(text: draft, attachments: attachments))
        var attachment = taken.attachment
        if let prompt = taken.prompt {
            // A ready-made task: its instructions come back to edit, not just its name.
            let task = AIAssistant.editableTask(prompt: prompt, attachment: taken.attachment)
            draft = task.draft
            if !task.keepsAttachment { attachment = nil }
        } else {
            draft = taken.text
        }
        attachments = Self.attachments(text: attachment, name: taken.attachmentName, images: taken.images ?? [])
        focusComposer += 1
    }

    func escape() {
        if finding { finding = false } else if let conversation, conversation.isRunning { conversation.stop() } else { cancelEdit() }
    }

    func cancelEdit() {
        guard let editing else { return }
        // Only once they're back in the chat; otherwise the edit stays open so they're never lost.
        if let chat = AIChatStore.shared.conversation(editing.chat), !chat.putBack(editing.removed) { return }
        self.editing = nil
        if selection == editing.chat {
            draft = editing.draft.text
            attachments = editing.draft.attachments
        }
    }

    /// Everything attached together stays under this, so a question never gets too big for the AI.
    static let attachmentLimit = 400_000

    func attach(file url: URL) {
        let name = url.lastPathComponent
        if AIImages.isImage(url) {
            attach(image: NSImage(contentsOf: url), name: name)
            return
        }
        // A big PDF takes a while to read: off the main thread, so the window doesn't stop.
        Task { @MainActor in
            guard let text = await Task.detached(priority: .userInitiated, operation: { Self.readText(url) }).value else {
                Monitor.panelActions.flash(L("\(name) eklenemiyor; metin, kod, PDF ve görsel eklenebilir",
                                             "\(name) can't be attached; text, code, PDF and image files can"))
                return
            }
            attach(text: text, name: name, symbol: url.pathExtension.lowercased() == "pdf" ? "doc.richtext" : "doc.plaintext")
        }
    }

    /// Text as a card in the box, within the limit for everything attached together.
    func attach(text: String, name: String, symbol: String) {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            Monitor.panelActions.flash(L("\(name) boş", "\(name) is empty"))
            return
        }
        let used = attachments.reduce(0) { $0 + $1.text.utf8.count }
        guard used + text.utf8.count <= Self.attachmentLimit else {
            Monitor.panelActions.flash(L("\(name) çok büyük (en fazla 400 KB metin)", "\(name) is too big (400 KB of text at most)"))
            return
        }
        attachments.append(AIAttachment(name: name, text: text, symbol: symbol))
    }

    /// An image goes in at once; the text in it is read on this Mac meanwhile (for the AIs that can't see images).
    func attach(image: NSImage?, name: String) {
        guard let image, let stored = AIImages.store(image) else {
            Monitor.panelActions.flash(L("\(name) açılamadı", "Couldn't open \(name)"))
            return
        }
        attach(stored: stored, name: name)
    }

    /// The front window of the app behind this one, as an image.
    func attachWindowBehind() {
        Task { @MainActor in
            switch await AIImages.captureFrontWindow() {
            case .success(let shot):
                attach(stored: shot.name, name: shot.label, symbol: "macwindow")
                focusComposer += 1
            case .failure(let error):
                Monitor.panelActions.flash(error.message)
            }
        }
    }

    private func attach(stored: String, name: String, symbol: String = "photo") {
        let attachment = AIAttachment(name: name, text: AIImages.describe(""), symbol: symbol, image: stored)
        attachments.append(attachment)
        Task { @MainActor in
            let text = await AIImages.text(in: stored)
            if let index = attachments.firstIndex(where: { $0.id == attachment.id }) { attachments[index].text = AIImages.describe(text) }
        }
    }

    /// A file's text: a PDF's words, or a text file in UTF-8 (or Latin-1 when it has no zero bytes). Nil for anything else.
    nonisolated static func readText(_ url: URL) -> String? {
        if url.pathExtension.lowercased() == "pdf" {
            return PDFDocument(url: url)?.string
        }
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe), data.count <= 4_000_000 else { return nil }
        if data.contains(0) { return nil }
        return String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1)
    }

    func archive(_ conversation: AIConversation) {
        let archiving = !conversation.archived
        if archiving && selection == conversation.id { newChat() }
        withAnimation(.easeOut(duration: 0.2)) { AIChatStore.shared.setArchived(conversation, archiving) }
    }

    func newFolder(moving conversation: AIConversation? = nil) {
        let folder = AIChatStore.shared.createFolder()
        if let conversation { AIChatStore.shared.move(conversation, to: folder.id) }
        showArchive = false
        query = ""
        renamingFolder = folder.id
    }

    /// The whole chat as Markdown, for copying out.
    static func markdown(_ conversation: AIConversation) -> String {
        var lines = ["# \(conversation.title)", ""]
        for message in conversation.messages where !(message.role == .assistant && message.text.isEmpty) {
            if message.role == .user {
                lines.append("**\(L("Sen", "You")):** \(message.text)")
                if let name = message.attachmentName { lines.append("_\(L("Ek", "Attached")): \(name)_") }
            } else {
                lines.append("**\(AIEngines.shared.displayName(message.model ?? "", engine: message.engine ?? conversation.engine)):**")
                lines.append(message.text)
            }
            lines.append("")
        }
        return lines.joined(separator: "\n")
    }
}

/// The chat page inside Komuta: the chats' own column (it can be hidden), a hairline, and the conversation. Komuta's
/// sidebar and bar stay around it; the bar shows `AIChatBar`.
struct AIChatContent: View {
    @Bindable var state: AIChatState
    @AppStorage("aiSidebarVisible") private var listVisible = true
    @AppStorage("aiSidebarWidth") private var listWidth = 260.0
    @AppStorage(Prefs.chatBackground) private var background = "same"
    @AppStorage("panelStyle") private var style = "material"
    private let store = AIChatStore.shared

    var body: some View {
        HStack(spacing: 0) {
            if listVisible {
                AIChatSidebar(state: state)
                    .frame(width: CGFloat(min(max(listWidth, 220), 320)))
                    .background(style == "opaque" ? Theme.track : Theme.track.opacity(0.6))
                    .transition(.move(edge: .leading).combined(with: .opacity))
                Rectangle().fill(Theme.hairline).frame(width: 1)
            }
            AIChatDetail(state: state)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                // The chat's own background setting (Settings → Appearance), when it asks for a solid one.
                .background(background == "opaque" ? Theme.surface : .clear)
        }
        .background {
            Group {
                Button("") { state.newChat() }.keyboardShortcut("n", modifiers: .command)
                Button("") { toggleList() }.keyboardShortcut("l", modifiers: [.command, .option])
                Button("") { state.newFolder() }.keyboardShortcut("n", modifiers: [.command, .shift])
                Button("") { if state.conversation != nil { state.startFind() } }.keyboardShortcut("f", modifiers: .command)
                Button("") { state.findStep(1) }.keyboardShortcut("g", modifiers: .command)
                Button("") { state.findStep(-1) }.keyboardShortcut("g", modifiers: [.command, .shift])
                Button("") { state.copyLastAnswer() }.keyboardShortcut("c", modifiers: [.command, .shift])
                Button("") { state.toggleSide() }.keyboardShortcut("s", modifiers: [.command, .option])
                Button("") { state.limitsOpen.toggle() }.keyboardShortcut("u", modifiers: [.command, .option])
                Button("") { state.focusSearch += 1 }.keyboardShortcut("k", modifiers: .command)
                Button("") { state.quoteSelection() }.keyboardShortcut("'", modifiers: [.command, .shift])
                ForEach(1..<10) { number in
                    Button("") { state.jump(to: number) }.keyboardShortcut(KeyEquivalent(Character("\(number)")), modifiers: .command)
                }
                Button("") { if let chat = state.conversation { state.pendingDelete = chat } }
                    .keyboardShortcut(.delete, modifiers: [.command, .shift])
            }
            .hidden()
        }
        .confirmationDialog(L("Sohbet silinsin mi?", "Delete this chat?"), isPresented: Binding(
            get: { state.pendingDelete != nil }, set: { if !$0 { state.pendingDelete = nil } })) {
            Button(L("Sil", "Delete"), role: .destructive) {
                if let chat = state.pendingDelete {
                    if state.selection == chat.id { state.newChat() }
                    store.delete(chat)
                }
                state.pendingDelete = nil
            }
        } message: {
            Text(L("\"\(state.pendingDelete?.title ?? "")\" kalıcı olarak silinir. Saklamak istersen arşivle.",
                   "\"\(state.pendingDelete?.title ?? "")\" will be deleted for good. Archive it to keep it."))
        }
        .confirmationDialog(L("Klasör silinsin mi?", "Delete this folder?"), isPresented: Binding(
            get: { state.pendingFolderDelete != nil }, set: { if !$0 { state.pendingFolderDelete = nil } })) {
            Button(L("Klasörü sil", "Delete folder"), role: .destructive) {
                if let folder = state.pendingFolderDelete {
                    withAnimation(.easeOut(duration: 0.2)) { store.deleteFolder(folder.id) }
                    // A new chat started in it goes in the list instead of a folder that's gone (where it couldn't be seen).
                    if state.newChatFolder == folder.id { state.newChatFolder = nil }
                }
                state.pendingFolderDelete = nil
            }
        } message: {
            Text(L("Klasör gider, içindeki sohbetler listede kalır.", "The folder goes; its chats stay in the list."))
        }
        .sheet(item: $state.instructionsFolder) { folder in
            FolderInstructionsSheet(folder: folder) { state.instructionsFolder = nil }
        }
    }

    private func toggleList() {
        withAnimation(.easeInOut(duration: 0.22)) { listVisible.toggle() }
    }
}

/// Komuta's bar on the chat page: the chats' column and a new chat, then the chat's place, name and actions.
struct AIChatBar: View {
    @Bindable var state: AIChatState
    @AppStorage("aiSidebarVisible") private var listVisible = true

    var body: some View {
        HStack(spacing: Theme.Spacing.s) {
            HStack(spacing: BarButton.spacing) {
                BarButton(symbol: "sidebar.squares.left", help: L("Sohbet listesi (⌥⌘L)", "Chat list (⌥⌘L)"), active: listVisible) {
                    withAnimation(.easeInOut(duration: 0.22)) { listVisible.toggle() }
                }
                BarButton(symbol: "square.and.pencil", help: L("Yeni sohbet (⌘N)", "New chat (⌘N)")) { state.newChat() }
            }
            Rectangle().fill(Theme.hairline).frame(width: 1, height: Theme.menuRow - Theme.Spacing.xs)
            AIChatTitleBar(state: state)
        }
    }
}

/// The chat's place and name, Claude-style: "Folder / Title ⌄" opens the chat's menu; click the title to rename.
struct AIChatTitleBar: View {
    @Bindable var state: AIChatState
    @State private var name = ""
    @FocusState private var editing: Bool

    var body: some View {
        let conversation = state.conversation
        HStack(spacing: Theme.Spacing.s) {
            if let folderID = conversation?.folder ?? (conversation == nil ? state.newChatFolder : nil),
               let folder = AIChatStore.shared.folders.first(where: { $0.id == folderID }) {
                Label(folder.name, systemImage: "folder")
                    .font(Theme.body).foregroundStyle(Theme.textMuted).lineLimit(1)
                Text(verbatim: "/").font(Theme.body).foregroundStyle(Theme.textMuted.opacity(0.6))
            }
            if let conversation, state.renaming == conversation.id {
                InlineRenameField(text: $name, font: Theme.nsFont(size: 13, weight: .semibold),
                                  commit: { commit(conversation) }, cancel: { state.renaming = nil })
                    .framed()
                    .frame(maxWidth: 360)
                    .onAppear { name = conversation.title }
            } else if let conversation, !conversation.messages.isEmpty {
                Menu {
                    AIChatActions(conversation: conversation, state: state)
                } label: {
                    Text(verbatim: conversation.title).font(Theme.bodyStrong).lineLimit(1).foregroundStyle(Theme.text)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.visible)
                .tint(Theme.text)
                .fixedSize()
                .contentTransition(.opacity)
                .help(L("Sohbet menüsü", "Chat menu"))
            } else {
                Text(L("Yeni sohbet", "New chat")).font(Theme.bodyStrong).foregroundStyle(Theme.text)
            }
            Spacer(minLength: 0)
            // Like Claude's top right: share, pin and the chat's menu.
            if let conversation, !conversation.messages.isEmpty {
                HStack(spacing: BarButton.spacing) {
                    if conversation.isRunning {
                        AIBrandMark(engine: conversation.engine, size: 14, animating: true)
                            .frame(width: BarButton.size.width, height: BarButton.size.height)
                            .help(L("\(conversation.engine.shortName) yazıyor", "\(conversation.engine.shortName) is writing"))
                    }
                    BarButton(symbol: "bubble.left.and.text.bubble.right", help: L("Yan sohbet (⌥⌘S)", "Side chat (⌥⌘S)"),
                              active: state.sideOpen) { state.toggleSide() }
                    BarMenu(symbol: "square.and.arrow.up", help: L("Paylaş", "Share")) { ShareActions(conversation: conversation) }
                    BarButton(symbol: conversation.pinned ? "pin.fill" : "pin",
                              help: conversation.pinned ? L("Sabitlemeyi kaldır", "Unpin") : L("Sabitle", "Pin"), active: conversation.pinned) {
                        withAnimation(.easeOut(duration: 0.2)) { AIChatStore.shared.setPinned(conversation, !conversation.pinned) }
                    }
                    BarMenu(symbol: "ellipsis", help: L("Daha fazla", "More")) { AIChatActions(conversation: conversation, state: state) }
                }
            }
            // Last and always there, so it stays in one place whether a chat is open or not.
            AILimitsButton(state: state)
        }
    }

    private func commit(_ conversation: AIConversation) {
        conversation.rename(name)
        state.renaming = nil
    }
}

/// Copy the chat, save it as a note or to a Markdown file.
struct ShareActions: View {
    let conversation: AIConversation

    var body: some View {
        let markdown = AIChatState.markdown(conversation)
        Button(L("Markdown olarak kopyala", "Copy as Markdown"), systemImage: "doc.on.doc") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(markdown, forType: .string)
            Monitor.panelActions.flash(L("Sohbet kopyalandı", "Chat copied"))
        }
        if let answer = conversation.lastAnswer?.text, !answer.isEmpty {
            Button(L("Son cevabı kopyala", "Copy the last answer"), systemImage: "text.quote") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(answer, forType: .string)
            }
        }
        Divider()
        Button(L("Not olarak kaydet", "Save as note"), systemImage: "note.text.badge.plus") {
            if Prefs.string(Prefs.notesApp) == "apple" { AppleNotes.create(markdown) } else { NoteWindow.open(NoteStore.shared.create(markdown)) }
        }
        Button(L("Dosyaya kaydet…", "Save to a file…"), systemImage: "square.and.arrow.down") {
            let panel = NSSavePanel()
            panel.nameFieldStringValue = conversation.title.replacingOccurrences(of: "/", with: "-") + ".md"
            panel.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText]
            guard panel.runModal() == .OK, let url = panel.url else { return }
            try? markdown.write(to: url, atomically: true, encoding: .utf8)
        }
    }
}
