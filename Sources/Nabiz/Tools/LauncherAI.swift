// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit

/// Asking AI from the launcher: "?" (or ⌃⌥A) switches to it; ↩ asks; the chat then shows in place, and ⌘O moves it
/// to the AI window. Selected or copied text gets ready-made tasks; recent chats can be picked up again.
extension LauncherModel {
    func aiSections(_ question: String) -> [LauncherSection] {
        var sections: [LauncherSection] = []
        let window = windowItem(question)
        if !question.isEmpty || window != nil {
            sections.append(LauncherSection(id: "ai", title: "AI", items: (question.isEmpty ? [] : [askItem(question)]) + [window].compactMap { $0 }))
        }
        if let selectedText {
            sections.append(LauncherSection(id: "selection", title: L("Seçili metin", "Selected text"),
                                            items: filtered(aiTaskItems(selectedText, source: "sel"), question)))
        } else if let clip = ClipboardHistory.shared.items.first(where: { $0.text != nil && $0.kind == .text }), let text = clip.text,
                  !SecretText.looksSecret(text) {
            sections.append(LauncherSection(id: "copied", title: L("Son kopyalanan", "Last copied"),
                                            items: filtered(aiTaskItems(text, source: "clip"), question)))
        }
        let store = AIChatStore.shared
        store.loadIfNeeded()
        let chats = store.conversations.filter { chat in
            !chat.messages.isEmpty && (question.isEmpty || Fuzzy.contains(question, chat.title))
        }
        var chatItems = chats.prefix(question.isEmpty ? 5 : 3).map(chatItem)
        if question.isEmpty {
            chatItems.append(LauncherItem(id: "ai:window", icon: .symbol("macwindow"), title: L("AI sohbet penceresini aç", "Open the AI chat window"),
                                          primaryTitle: L("Aç", "Open"), primary: { [weak self] in
                                              self?.close()
                                              AIChatWindow.show()
                                          }, remember: false))
        }
        sections.append(LauncherSection(id: "chats", title: L("Sohbetler", "Chats"), items: chatItems))
        return sections.filter { !$0.items.isEmpty }
    }

    private func filtered(_ items: [LauncherItem], _ query: String) -> [LauncherItem] {
        query.isEmpty ? items : items.filter { Fuzzy.score(query, $0.title) != nil }
    }

    func askItem(_ question: String) -> LauncherItem {
        let engine = AIEngines.shared.resolve(AIEngine.chosen)
        return LauncherItem(id: "ai:ask", icon: .symbol("sparkles"), title: question,
                            subtitle: engine.map { L("\($0.shortNameDative) sor", "Ask \($0.shortName)") },
                            accessory: engine.map { AIEngines.shared.displayName($0.chosenModel, engine: $0) },
                            primaryTitle: L("Sor", "Ask"),
                            primary: { [weak self] in self?.ask(question) },
                            secondaryTitle: L("Pencerede sor", "Ask in the window"),
                            secondary: { [weak self] in
                                self?.close()
                                AIChatWindow.state.newChat()
                                AIChatWindow.show()
                                AIChatWindow.state.send(question)
                            },
                            remember: false)
    }

    /// "Ask about this window": the window you were in goes along as a picture, with your question or a plain "what's
    /// this". Only for the AIs that look at images themselves (reading only its text would miss the point).
    func windowItem(_ question: String) -> LauncherItem? {
        guard let engine = AIEngines.shared.resolve(ai?.engine ?? AIEngine.chosen), engine.seesImages,
              let front = Self.frontWindow() else { return nil }
        return LauncherItem(id: "ai:window-shot", icon: .symbol("macwindow"), title: L("Bu pencereyi sor", "Ask about this window"),
                            subtitle: AIImages.windowLabel(app: front.app, title: front.title),
                            accessory: engine.shortName, primaryTitle: L("Sor", "Ask"),
                            primary: { [weak self] in self?.askAboutWindow(question) },
                            remember: false)
    }

    /// The window behind the launcher, looked up at most once a second while you type.
    private static var lastFront: (at: Date, window: (id: CGWindowID, app: String, title: String?)?)?

    private static func frontWindow() -> (id: CGWindowID, app: String, title: String?)? {
        if let lastFront, Date().timeIntervalSince(lastFront.at) < 1 { return lastFront.window }
        let window = AIImages.frontWindow()
        lastFront = (Date(), window)
        return window
    }

    func askAboutWindow(_ question: String) {
        let question = question.trimmingCharacters(in: .whitespacesAndNewlines)
        // A message can't be added while an answer is still coming; the picture would be lost.
        guard !(mode == .ai && ai?.isRunning == true) else {
            Monitor.panelActions.flash(L("Önce cevap bitsin", "Wait for the answer to finish"))
            return
        }
        Task { @MainActor [weak self] in
            switch await AIImages.captureFrontWindow() {
            case .success(let shot):
                guard let self else { AIImages.remove([shot.name]); return }
                self.ask(question.isEmpty ? L("Bu pencerede ne var? Kısaca anlat.", "What's in this window? Explain briefly.") : question,
                         images: [shot.name])
            case .failure(let error):
                Monitor.panelActions.flash(error.message)
            }
        }
    }

    func aiTaskItems(_ text: String, source: String) -> [LauncherItem] {
        let preview = text.split(whereSeparator: \.isNewline).first.map { String($0.prefix(60)) } ?? ""
        return AITextTask.allCases.map { task in
            LauncherItem(id: "ai:\(source):\(task.rawValue)", icon: .symbol(task.symbol), title: task.title, subtitle: preview,
                         accessory: "AI", primaryTitle: L("Çalıştır", "Run"),
                         primary: { [weak self] in self?.runAI(task, on: text) },
                         remember: false)
        }
    }

    private func chatItem(_ chat: AIConversation) -> LauncherItem {
        LauncherItem(id: "ai:chat:\(chat.id)", icon: .symbol("bubble.left.and.bubble.right"), title: chat.title,
                     subtitle: chat.engine.shortName,
                     accessory: chat.updated.formatted(.relative(presentation: .numeric, unitsStyle: .abbreviated).locale(Format.locale)),
                     primaryTitle: L("Devam et", "Continue"),
                     primary: { [weak self] in self?.open(chat) },
                     secondaryTitle: L("Pencerede aç", "Open in the window"),
                     secondary: { [weak self] in
                         self?.close()
                         AIChatWindow.show(chat)
                     },
                     remember: false)
    }

    // MARK: Running

    /// A new chat with this question, or the next message in the open one.
    func ask(_ question: String, attachment: String? = nil, prompt: String? = nil, images: [String] = []) {
        let engines = AIEngines.shared
        // The CLIs are still being looked for (first open): wait for that instead of picking the wrong one, however
        // long it takes (a slow login shell can take longer than a few seconds), so the question is never dropped.
        guard engines.searched else {
            Task { [weak self] in
                guard await engines.ready() else { return }
                self?.ask(question, attachment: attachment, prompt: prompt, images: images)
            }
            return
        }
        if mode == .ai, let chat = ai {
            // A chat being summarized or edited (or just deleted) takes nothing: the words stay in the box.
            if chat.send(question, attachment: attachment, prompt: prompt, images: images) {
                text = ""
            } else {
                AIImages.remove(images)
                Monitor.panelActions.flash(L("Bu sohbet şu an mesaj almıyor; biraz sonra gönder", "This chat can't take a message right now; send it in a moment"))
            }
            return
        }
        guard let engine = engines.resolve(AIEngine.chosen) else {
            Monitor.panelActions.flash(engines.problem(AIEngine.chosen) ?? L("Kurulu bir AI yok", "No AI is set up"))
            return
        }
        let chat = AIConversation(engine: engine)
        AIChatStore.shared.touch(chat)
        open(chat)
        chat.send(question, attachment: attachment, prompt: prompt, images: images)
    }

    func open(_ chat: AIConversation) {
        chat.unread = false
        paletteOpen = false
        mode = .ai
        ai = chat
        text = ""
    }

    func runAI(_ task: AITextTask, on text: String) {
        ai = nil
        mode = .ai
        ask(task.title, attachment: text, prompt: task.prompt(text))
    }

    /// ↩: a typed message is sent; otherwise the last answer is copied.
    func aiReturn() {
        let message = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !message.isEmpty {
            if let chat = ai, chat.isRunning {
                queue(message, after: chat)
                return
            }
            ask(message)
        } else if let answer = ai?.lastAnswer?.text, !answer.isEmpty, ai?.isRunning == false {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(answer, forType: .string)
            close()
            Monitor.panelActions.flash(L("Cevap kopyalandı", "Answer copied"))
        }
    }

    /// Keeps a follow-up typed during an answer and sends it to that same chat when the answer ends, even if the
    /// launcher has moved on to another chat or closed meanwhile.
    private func queue(_ message: String, after chat: AIConversation) {
        let id = chat.id
        let waiting = queuedFollowUps[id] != nil
        queuedFollowUps[id] = queuedFollowUps[id].map { $0 + "\n" + message } ?? message
        text = ""
        guard !waiting else { return }
        Task { [weak self] in
            // The answer, and a summary started meanwhile, end by themselves.
            while chat.isRunning || chat.compacting { try? await Task.sleep(for: .milliseconds(150)) }
            guard let self, let next = self.queuedFollowUps.removeValue(forKey: id) else { return }
            guard !chat.send(next) else { return }
            // Refused (the chat is being edited, or was deleted): the words go back in the box instead of being lost.
            self.text = self.text.isEmpty ? next : self.text + "\n" + next
            Monitor.panelActions.flash(L("Mesaj gönderilmedi; kutuya geri kondu", "The message wasn't sent; it's back in the box"))
        }
    }

    /// ⌘↩: the answer goes where the cursor was.
    func aiPaste() {
        guard let chat = ai, !chat.isRunning, let answer = chat.lastAnswer?.text, !answer.isEmpty else { return }
        paste(text: answer)
    }

    /// Escape: stop a running answer, then clear the box, then go back to the list.
    func aiEscape() {
        if let chat = ai, chat.isRunning {
            // Stopping drops a waiting follow-up too, and puts it back in the box to edit.
            if let queued = queuedFollowUps.removeValue(forKey: chat.id), text.isEmpty { text = queued }
            chat.stop()
        } else if !text.isEmpty {
            text = ""
        } else {
            ai = nil
        }
    }

    func openInWindow() {
        guard let chat = ai else { return }
        close()
        AIChatWindow.show(chat)
    }

    func aiActions() -> [LauncherAction] {
        guard let chat = ai else { return [] }
        var list: [LauncherAction] = []
        let main = L("Cevap", "Answer")
        let answer = chat.lastAnswer?.text ?? ""
        if !chat.isRunning && !answer.isEmpty {
            list.append(LauncherAction(id: "aiCopy", title: L("Cevabı kopyala", "Copy the answer"), symbol: "doc.on.doc", shortcut: "↩", group: main) { [weak self] in
                self?.text = ""
                self?.aiReturn()
            })
            list.append(LauncherAction(id: "aiPaste", title: L("Yapıştır", "Paste"), symbol: "doc.on.clipboard", shortcut: "⌘↩", group: main) { [weak self] in
                self?.aiPaste()
            })
        }
        list.append(LauncherAction(id: "aiWindow", title: L("Pencerede aç", "Open in the window"), symbol: "macwindow", shortcut: "⌘O", group: main) { [weak self] in
            self?.openInWindow()
        })
        if chat.isRunning {
            list.append(LauncherAction(id: "aiStop", title: L("Durdur", "Stop"), symbol: "stop.circle", shortcut: "esc", group: main) { chat.stop() })
        } else {
            list.append(LauncherAction(id: "aiAgain", title: L("Yeniden yaz", "Write again"), symbol: "arrow.clockwise", shortcut: "⌘R", group: main) {
                chat.regenerate()
            })
        }
        if !answer.isEmpty {
            list.append(LauncherAction(id: "aiNote", title: L("Not olarak kaydet", "Save as note"), symbol: "note.text.badge.plus", group: main) { [weak self] in
                self?.close()
                if Prefs.string(Prefs.notesApp) == "apple" { AppleNotes.create(answer) } else { NoteWindow.open(NoteStore.shared.create(answer)) }
            })
        }
        list.append(LauncherAction(id: "aiNew", title: L("Yeni sohbet", "New chat"), symbol: "square.and.pencil", shortcut: "⌘N", group: main) { [weak self] in
            self?.ai = nil
            self?.text = ""
        })
        let engines = AIEngines.shared
        let again = L("Başka AI ile yeniden yaz", "Write again with another AI")
        for engine in AIEngine.order where engine != chat.engine && engines.isAvailable(engine) {
            list.append(LauncherAction(id: "aiWith-\(engine.rawValue)", title: engine.title, symbol: "sparkles", group: again) {
                chat.use(engine, model: engine.chosenModel)
                chat.regenerate()
            })
        }
        let models = L("Model", "Model")
        for option in engines.models(for: chat.engine) where option.id != chat.model {
            list.append(LauncherAction(id: "aiModel-\(option.id)", title: option.title, symbol: "cpu", group: models) {
                chat.use(chat.engine, model: option.id)
                chat.engine.setChosenModel(option.id)
            })
        }
        list.append(LauncherAction(id: "aiSettings", title: L("AI ayarları", "AI settings"), symbol: "gearshape", group: models) { [weak self] in
            self?.close()
            SettingsWindow.show(.ai)
        })
        return list
    }
}
