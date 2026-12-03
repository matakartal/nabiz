// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import QuickLookThumbnailing
import SwiftUI
import UniformTypeIdentifiers

/// The launcher: one field for apps, commands, maths, snippets, quicklinks and the clipboard. ⌃⌥Space opens it,
/// ⌃⌥V opens it on the clipboard history. It floats over everything without taking focus from the app in front,
/// so pasting lands where the cursor was.
@MainActor
final class LauncherPanel {
    static let shared = LauncherPanel()
    let model = LauncherModel()
    private var panel: KeyPanel?
    private var keyMonitor: Any?
    private var clickMonitor: Any?

    var isVisible: Bool { panel?.isVisible == true }

    func toggle(_ mode: LauncherModel.Mode = .all) {
        if isVisible && model.mode == mode { close() } else { show(mode) }
    }

    func show(_ mode: LauncherModel.Mode = .all, text: String = "") {
        RateStore.shared.refreshIfNeeded()
        AppIndex.shared.refreshIfNeeded()
        Extensions.shared.refreshIfNeeded()
        AIEngines.shared.refreshIfNeeded()
        // Accessibility may have been granted since the setting was turned on.
        SnippetExpander.shared.update()
        if !isVisible {
            // An answer still being written keeps going; it's in the chat history.
            model.ai = nil
            // Read before the launcher takes the keyboard, while the app in front still has its selection.
            // Needed for AI, and for a snippet with {selection}.
            let wanted = Prefs.bool(Prefs.aiAsk) || LauncherStore.shared.snippets.contains { $0.text.contains("{selection}") }
            model.selectedText = wanted ? SelectedText.read() : nil
        }
        model.reset(mode: mode, text: text)
        model.startWatching()
        model.cameFromLauncher = false
        model.close = { [weak self] in self?.close() }
        if isVisible { return }
        let panel = self.panel ?? KeyPanel()
        self.panel = panel
        panel.onClose = { [weak self] in
            self?.removeKeys()
            self?.model.stopWatching()
            FileSearch.shared.stop()
            // Let the view tree and its images go while the launcher is closed.
            DispatchQueue.main.async {
                guard let panel = self?.panel, !panel.isVisible else { return }
                panel.contentView = nil
                Thumbnails.clear()
            }
        }
        // A fresh view each time: focused field, top of the list.
        let host = NSHostingView(rootView: LauncherView(model: model))
        let size = NSSize(width: Theme.launcherWidth, height: Theme.launcherHeight)
        host.frame = NSRect(origin: .zero, size: size)
        panel.contentView = host
        panel.useMenuMaterial()
        panel.setContentSize(size)
        if let screen = (NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main)?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: screen.midX - size.width / 2, y: screen.maxY - screen.height * 0.2 - size.height))
        }
        panel.present()
        installKeys()
        installRightClick()
    }

    func close() { panel?.orderOut(nil) }

    /// Runs a row from its own global shortcut, without opening the launcher (unless the row lives in it).
    func run(itemID: String) {
        AppIndex.shared.refreshIfNeeded()
        Extensions.shared.refreshIfNeeded()
        if itemID == "cmd:clipboard" { show(.clipboard); return }
        if !isVisible { model.close = {} }
        guard let item = model.item(id: itemID) else {
            Monitor.panelActions.flash(L("Kısayolun hedefi bulunamadı", "That shortcut's target is gone"))
            return
        }
        // These run inside the launcher (an AI answer, a pasted link).
        if itemID == "cmd:download" || itemID.hasPrefix("aicmd:") { show(.all) }
        // A search link or a script with values asks for them in the field.
        let asks = itemID.hasPrefix("link:") && LauncherStore.shared.quicklinks.contains { "link:\($0.keyword)" == itemID && $0.takesQuery }
            || itemID.hasPrefix("script:") && Extensions.shared.scripts.contains { "script:\($0.path)" == itemID && !$0.arguments.isEmpty }
        if asks { show(.all) }
        item.primary()
    }

    /// Arrows, Return and the ⌘ shortcuts, read before the text field sees them. The app has no Edit menu while
    /// another app is in front, so ⌘C, ⌘V, ⌘X, ⌘A and ⌘Z are passed to the field here too.
    private func installKeys() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let keyCode = event.keyCode, flags = event.modifierFlags, key = event.charactersIgnoringModifiers?.lowercased()
            let window = event.window.map(ObjectIdentifier.init)
            let handled = MainActor.assumeIsolated {
                guard let self, let panel = self.panel, window == ObjectIdentifier(panel) else { return false }
                return self.handle(keyCode: keyCode, flags: flags, key: key)
            }
            return handled ? nil : event
        }
    }

    private func removeKeys() {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
        if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
        clickMonitor = nil
    }

    /// A right-click on a row opens what ⌘K does for it (the pointer has already picked the row). The field keeps its
    /// own menu (paste, spelling).
    private func installRightClick() {
        guard clickMonitor == nil else { return }
        clickMonitor = NSEvent.addLocalMonitorForEvents(matching: .rightMouseDown) { [weak self] event in
            let y = event.locationInWindow.y
            let window = event.window.map(ObjectIdentifier.init)
            let handled = MainActor.assumeIsolated { () -> Bool in
                guard let self, let panel = self.panel, window == ObjectIdentifier(panel),
                      y > Theme.launcherFooter, y < Theme.launcherHeight - Theme.launcherField,
                      self.model.mode != .ai, self.model.scriptOutput == nil, self.model.selected != nil else { return false }
                if !self.model.paletteOpen { self.model.togglePalette() }
                return true
            }
            return handled ? nil : event
        }
    }

    private func handle(keyCode: UInt16, flags: NSEvent.ModifierFlags, key: String?) -> Bool {
        let command = flags.contains(.command)
        let shift = flags.contains(.shift)
        // A script's output on screen: ↩ copies it, Esc goes back to the list; typing goes back too (in the model).
        if model.scriptOutput != nil {
            switch Int(keyCode) {
            case 36, 76: model.copyScriptOutput()
            case 53: model.scriptOutput = nil
            default:
                if command && key == "w" { close(); return true }
                return command ? edit(key) : false
            }
            return true
        }
        if command && key == "k" {
            model.togglePalette()
            return true
        }
        // Esc stops a script or shortcut that is still running.
        if keyCode == 53, Extensions.shared.running != nil {
            Extensions.shared.cancelRunning()
            return true
        }
        if model.paletteOpen {
            switch Int(keyCode) {
            case 125: model.movePalette(1)
            case 126: model.movePalette(-1)
            case 36, 76: model.runPaletteAction()
            case 53: model.paletteOpen = false
            default: return command ? edit(key) : false
            }
            return true
        }
        if model.mode == .ai, model.ai != nil {
            switch Int(keyCode) {
            case 36, 76: command ? model.aiPaste() : model.aiReturn()
            case 53: model.aiEscape()
            case 125, 126: break
            default:
                guard command else { return false }
                switch key {
                case "w": close()
                case "o": model.openInWindow()
                case "r": model.ai?.regenerate()
                case "n":
                    model.ai = nil
                    model.text = ""
                default: return edit(key)
                }
            }
            return true
        }
        switch Int(keyCode) {
        case 125 where command && flags.contains(.option): model.moveFavoriteSelected(1)
        case 126 where command && flags.contains(.option): model.moveFavoriteSelected(-1)
        case 125: model.move(1)
        case 126: model.move(-1)
        // Each pattern needs its own `where`: Swift applies one only to the pattern right before it.
        case 36 where shift && !command && model.mode == .clipboard,
             76 where shift && !command && model.mode == .clipboard: model.pastePlainSelected()
        case 36, 76: command ? model.runSecondary() : model.runPrimary()
        case 48: return model.tab()
        case 51 where !command && model.argument != nil && model.text.isEmpty: model.leaveArgument(keepKeyword: true)
        case 53 where model.argument != nil:
            if model.text.isEmpty { model.leaveArgument() } else { model.text = "" }
        case 53:
            if (model.mode == .clipboard && model.cameFromLauncher || model.mode == .ai) && model.text.isEmpty {
                model.reset(mode: .all)
            } else if model.text.isEmpty { close() } else { model.text = "" }
        // Only in the clipboard list: elsewhere ⌘⌫ and ⌘P belong to the field and the rows (a recent copy shown
        // among the results isn't removed or pinned by a stray shortcut).
        case 51 where command && model.mode == .clipboard && model.selected?.clip != nil: model.deleteSelected()
        case 35 where command && model.mode == .clipboard && model.selected?.clip != nil: model.togglePinSelected()
        case 3 where command && shift: model.toggleFavoriteSelected()
        default:
            guard command else { return false }
            if key == "w" { close(); return true }
            if model.mode == .clipboard, let number = key.flatMap(Int.init), (1...9).contains(number), !shift {
                model.pasteClip(number: number)
                return true
            }
            return edit(key)
        }
        return true
    }

    /// ⌘C, ⌘V, ⌘X, ⌘A and ⌘Z for whichever field has the cursor.
    private func edit(_ key: String?) -> Bool {
        let edits: [String: Selector] = [
            "c": #selector(NSText.copy(_:)), "v": #selector(NSText.paste(_:)), "x": #selector(NSText.cut(_:)),
            "a": #selector(NSText.selectAll(_:)), "z": Selector(("undo:")),
        ]
        guard let key, let action = edits[key] else { return false }
        NSApp.sendAction(action, to: nil, from: nil)
        return true
    }
}

struct LauncherView: View {
    @Bindable var model: LauncherModel
    enum Field { case search, palette }
    @FocusState private var focus: Field?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let rates = RateStore.shared
    private let clipboard = ClipboardHistory.shared

    var body: some View {
        // Reading these makes the list follow new rates, copies and file results while it is open.
        let _ = (rates.table, rates.failed, clipboard.items.count, FileSearch.shared.results.count, FileSearch.shared.searching)
        let sections = model.sections
        let items = sections.filter { !model.isFolded($0.id) }.flatMap(\.items)
        let selectedID = model.resolvedSelection(items)
        VStack(spacing: 0) {
            field
            if model.mode == .ai, let chat = model.ai {
                AIProgressLine(running: chat.isRunning, color: chat.engine.brand.tint)
            } else {
                Rectangle().fill(Theme.hairline).frame(height: 1)
            }
            if model.mode == .ai, let chat = model.ai {
                AITranscriptView(conversation: chat, compact: true)
            } else if let output = model.scriptOutput {
                ScriptOutputView(output: output)
            } else {
                // One list whose width changes, so moving onto a file or note keeps its scroll position.
                let selected = items.first { $0.id == selectedID }
                let previewing = model.mode == .clipboard || selected?.preview != nil
                HStack(spacing: 0) {
                    list(sections, selectedID: selectedID, items: items, narrow: previewing)
                        .frame(width: previewing ? Theme.launcherList : Theme.launcherWidth)
                    if model.mode == .clipboard {
                        Rectangle().fill(Theme.hairline).frame(width: 1)
                        ClipPreview(clip: selected?.clip)
                    } else if let preview = selected?.preview {
                        Rectangle().fill(Theme.hairline).frame(width: 1)
                        ItemPreview(preview: preview)
                    }
                }
            }
            Rectangle().fill(Theme.hairline).frame(height: 1)
            if model.mode == .ai, let chat = model.ai {
                aiFooter(chat)
            } else if let output = model.scriptOutput {
                outputFooter(output)
            } else {
                footer(items.first { $0.id == selectedID })
            }
        }
        .frame(width: Theme.launcherWidth, height: Theme.launcherHeight)
        .appearanceRoot(backgroundKey: Prefs.launcherBackground)

        .overlay(alignment: .bottomTrailing) {
            if model.paletteOpen {
                ActionPalette(model: model, focus: $focus)
                    .padding(.trailing, Theme.Spacing.s)
                    .padding(.bottom, Theme.launcherFooter + Theme.Spacing.s)
            }
        }
        .onAppear { focus = .search }
        .onChange(of: model.paletteOpen) { _, open in focus = open ? .palette : .search }
    }

    private var field: some View {
        HStack(spacing: Theme.Spacing.m) {
            Group {
                if model.mode == .ai {
                    AIBrandMark(engine: aiEngine ?? .auto, size: Theme.launcherIcon + 2, animating: model.ai?.isRunning == true)
                } else {
                    Image(systemName: model.mode == .clipboard ? "doc.on.clipboard" : "magnifyingglass")
                        .font(Theme.input).foregroundStyle(Theme.textMuted)
                }
            }
            .frame(width: Theme.launcherIcon)
            if let argument = model.argument {
                // The quicklink or script the text goes to; Backspace on an empty field takes it away.
                Text(verbatim: argument.title)
                    .font(Theme.bodyStrong).foregroundStyle(Theme.text)
                    .padding(.horizontal, Theme.Spacing.s)
                    .padding(.vertical, Theme.Spacing.xs)
                    .background(Theme.track, in: Capsule())
                    .fixedSize()
            }
            TextField(showsHints ? "" : placeholder, text: $model.text)
                .overlay(alignment: .leading) {
                    if showsHints { LauncherTypingHint(fallback: placeholder).allowsHitTesting(false) }
                }
                .textFieldStyle(.plain)
                .font(Theme.input)
                .foregroundStyle(Theme.text)
                .focused($focus, equals: .search)
            if model.mode == .clipboard {
                HStack(spacing: Theme.Spacing.xs) {
                    ForEach(ClipFilter.allCases, id: \.self) { filter in
                        Button { model.nextClipFilter(to: filter) } label: {
                            Text(verbatim: filter.title)
                                .font(Theme.small)
                                .lineLimit(1)
                                .fixedSize()
                                .foregroundStyle(model.clipFilter == filter ? Theme.text : Theme.textMuted)
                                .padding(.horizontal, Theme.Spacing.s)
                                .padding(.vertical, Theme.Spacing.xs)
                                .background(model.clipFilter == filter ? Theme.track : .clear, in: Capsule())
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .focusable(false)
                    }
                }
                .layoutPriority(1)
                Text(verbatim: "\(clipboard.items.count)").font(Theme.small).monospacedDigit().foregroundStyle(Theme.textMuted)
                    .lineLimit(1).fixedSize()
            }
        }
        .padding(.horizontal, Theme.Spacing.l)
        .frame(height: Theme.launcherField)
    }

    /// An empty main search types out examples of what it understands, so they are learned by watching.
    private var showsHints: Bool { model.mode == .all && model.argument == nil && model.text.isEmpty }

    private var placeholder: String {
        if let argument = model.argument { return argument.placeholder }
        return switch model.mode {
        case .clipboard: L("Panoda ara", "Search the clipboard")
        case .ai:
            if model.ai != nil { L("Devamını sor…", "Ask a follow-up…") } else if let aiEngine { L("\(aiEngine.shortNameDative) sor…", "Ask \(aiEngine.shortName)…") } else { L("AI'a sor…", "Ask AI…") }
        case .all: Prefs.bool(Prefs.aiAsk) ? L("Uygulama, komut, hesap — ya da AI'a sor", "Apps, commands, maths — or ask AI")
            : L("Uygulama, komut, hesap ya da arama", "Apps, commands, maths or search")
        }
    }

    private var aiEngine: AIEngine? {
        model.ai?.engine ?? AIEngines.shared.resolve(AIEngine.chosen)
    }

    private func aiFooter(_ chat: AIConversation) -> some View {
        HStack(spacing: Theme.Spacing.l) {
            AIModelMenu(engine: Binding(get: { chat.engine }, set: { chat.use($0, model: $0.chosenModel) }),
                        model: Binding(get: { chat.model }, set: { chat.use(chat.engine, model: $0) }))
            Spacer()
            if chat.isRunning {
                if model.queuedFollowUps[chat.id] != nil {
                    Text(L("Cevap bitince gönderilecek", "Sends when this answer ends")).foregroundStyle(Theme.textMuted)
                } else if !model.text.trimmingCharacters(in: .whitespaces).isEmpty {
                    KeyHint(keys: "↩", title: L("Sıraya al", "Queue"), strong: true)
                }
                KeyHint(keys: "esc", title: L("Durdur", "Stop"), strong: false)
            } else if !model.text.trimmingCharacters(in: .whitespaces).isEmpty {
                KeyHint(keys: "↩", title: L("Gönder", "Send"), strong: true)
            } else if chat.lastAnswer?.text.isEmpty == false {
                KeyHint(keys: "↩", title: L("Kopyala", "Copy"), strong: true)
                KeyHint(keys: "⌘↩", title: L("Yapıştır", "Paste"), strong: false)
            }
            KeyHint(keys: "⌘O", title: L("Pencere", "Window"), strong: false)
            Rectangle().fill(Theme.hairline).frame(width: 1, height: Theme.Spacing.l)
            moreActions
        }
        .font(Theme.small)
        .padding(.horizontal, Theme.Spacing.l)
        .frame(height: Theme.launcherFooter)
    }

    private func list(_ sections: [LauncherSection], selectedID: String?, items: [LauncherItem], narrow: Bool) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if sections.isEmpty { empty }
                    ForEach(sections) { section in
                        let folded = model.isFolded(section.id)
                        Button { withAnimation(reduceMotion ? nil : .easeOut(duration: 0.15)) { model.toggleSection(section.id) } } label: {
                            HStack(spacing: Theme.Spacing.xs) {
                                Image(systemName: "chevron.right")
                                    .font(Theme.small.weight(.semibold))
                                    .rotationEffect(.degrees(folded ? 0 : 90))
                                Text(verbatim: section.title).lineLimit(1)
                                if folded {
                                    Text(verbatim: "\(section.items.count)").monospacedDigit()
                                }
                                Spacer(minLength: 0)
                            }
                            .font(Theme.smallStrong).foregroundStyle(Theme.textMuted)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .focusable(false)
                        .help(folded ? L("Bölümü aç", "Show this section") : L("Bölümü kapat", "Hide this section"))
                        .accessibilityLabel(section.title)
                        .accessibilityValue(folded ? L("Kapalı", "Collapsed") : L("Açık", "Expanded"))
                        .padding(.horizontal, Theme.Spacing.l)
                        .padding(.top, Theme.Spacing.s)
                        .padding(.bottom, Theme.Spacing.xs)
                        .id("section-" + section.id)
                        ForEach(folded ? [] : section.items) { item in
                            Button {
                                model.selectedID = item.id
                                model.runPrimary()
                            } label: {
                                LauncherRow(item: item, selected: item.id == selectedID, compact: narrow)
                            }
                            .buttonStyle(.plain)
                            .focusable(false)
                            .id(item.id)
                            .onContinuousHover { phase in
                                // Only a real pointer move selects: rows sliding under a still pointer while
                                // scrolling with the arrow keys must not steal the selection.
                                guard case .active = phase, model.pointerMoved() else { return }
                                model.selectedID = item.id
                            }
                        }
                    }
                }
                .padding(.vertical, Theme.Spacing.xs)
            }
            .scrollIndicators(.never)
            .onChange(of: selectedID) { _, id in
                guard let id else { return }
                // The first row of a section brings its title along, so the title is never left half cut.
                if let section = sections.first(where: { $0.items.first?.id == id }) {
                    proxy.scrollTo("section-" + section.id)
                } else {
                    proxy.scrollTo(id)
                }
            }
        }
    }

    private var empty: some View {
        VStack(spacing: Theme.Spacing.s) {
            Image(systemName: model.mode == .clipboard ? "doc.on.clipboard" : "magnifyingglass")
                .font(Theme.title).foregroundStyle(Theme.textMuted)
            Text(model.mode == .clipboard && clipboard.items.isEmpty
                 ? (Prefs.bool(Prefs.clipboardEnabled) ? L("Henüz kopyalanan bir şey yok.", "Nothing copied yet.")
                                                       : L("Pano geçmişi kapalı. Ayarlar → Pano'dan açabilirsin.", "Clipboard history is off. Turn it on in Settings → Clipboard."))
                 : model.text.trimmingCharacters(in: .whitespaces).hasPrefix("/") ? L("Dosya bulunamadı", "No files found")
                 : L("Sonuç yok", "No results"))
                .font(Theme.small).foregroundStyle(Theme.textMuted)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, Theme.Spacing.xxl)
    }

    /// Under a script's output: whose it is and how it ended, and copying it.
    private func outputFooter(_ output: ScriptOutput) -> some View {
        HStack(spacing: Theme.Spacing.l) {
            Text(verbatim: output.title).foregroundStyle(Theme.text).lineLimit(1)
            Text(output.status == 0 ? L("bitti", "finished") : L("hata verdi (çıkış \(output.status))", "failed (exit \(output.status))"))
                .foregroundStyle(output.status == 0 ? Theme.textMuted : Theme.danger)
                .monospacedDigit().lineLimit(1)
            Spacer()
            Button(L("Kopyala", "Copy")) { model.copyScriptOutput() }
                .buttonStyle(TextButtonStyle(font: Theme.small, color: Theme.accent))
                .disabled(output.text.isEmpty)
            KeyHint(keys: "↩", title: L("Kopyala", "Copy"), strong: true)
            Rectangle().fill(Theme.hairline).frame(width: 1, height: Theme.Spacing.l)
            KeyHint(keys: "esc", title: L("Geri", "Back"), strong: false)
        }
        .font(Theme.small)
        .padding(.horizontal, Theme.Spacing.l)
        .frame(height: Theme.launcherFooter)
    }

    private func footer(_ item: LauncherItem?) -> some View {
        HStack(spacing: Theme.Spacing.l) {
            if let running = Extensions.shared.running {
                HStack(spacing: Theme.Spacing.s) {
                    ProgressView().controlSize(.mini)
                    Text(L("\(running) çalışıyor…", "Running \(running)…")).foregroundStyle(Theme.textMuted).lineLimit(1)
                }
                Spacer()
                KeyHint(keys: "esc", title: L("Durdur", "Stop"), strong: true)
            } else {
                footerContent(item)
            }
        }
        .font(Theme.small)
        .padding(.horizontal, Theme.Spacing.l)
        .frame(height: Theme.launcherFooter)
    }

    @ViewBuilder private func footerContent(_ item: LauncherItem?) -> some View {
        if model.mode == .clipboard && Prefs.bool(Prefs.autoPaste) && !Paster.isTrusted {
            Button(L("Yapıştırmak için izin ver", "Allow pasting")) { Paster.requestTrust() }
                .buttonStyle(TextButtonStyle(font: Theme.small, color: Theme.accent))
        } else {
            hints
        }
        Spacer(minLength: Theme.Spacing.s)
        if let item {
            HStack(spacing: Theme.Spacing.l) {
                if model.mode == .clipboard, item.clip?.kind == .text || item.clip?.kind == .link, Paster.canPaste {
                    KeyHint(keys: "⇧↩", title: L("Düz metin", "Plain text"))
                }
                Button { model.runPrimary() } label: { KeyHint(keys: "↩", title: item.primaryTitle, strong: true) }
                    .buttonStyle(.plain).focusable(false)
                Rectangle().fill(Theme.hairline).frame(width: 1, height: Theme.Spacing.l)
                moreActions
            }
            .fixedSize()
        }
    }

    /// What can be typed or pressed right now, each key in its box before what it does. Without room for the words,
    /// the keys alone (named on hover).
    @ViewBuilder private var hints: some View {
        if let argument = model.argument {
            HStack(spacing: Theme.Spacing.m) {
                if case .script = argument.target, !argument.isLast {
                    KeyLead(keys: "⇥", title: L("Sonraki", "Next"))
                    KeyLead(keys: "esc", title: L("Geri", "Back"))
                } else {
                    KeyLead(keys: "⌫", title: L("Geri", "Back"))
                    KeyLead(keys: "esc", title: L("Temizle", "Clear"))
                }
            }
        } else if model.mode == .clipboard {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Theme.Spacing.m) {
                    KeyLead(keys: "⇥", title: L("Tür değiştir", "Change type"))
                    KeyLead(keys: "⌘1–9", title: L("Hızlı yapıştır", "Quick paste"))
                }
                KeyLead(keys: "⌘1–9", title: L("Hızlı yapıştır", "Quick paste"))
                Color.clear.frame(width: 0)
            }
        } else {
            ViewThatFits(in: .horizontal) {
                prefixHints(titled: true)
                prefixHints(titled: false)
            }
        }
    }

    /// ⌘K, spelled out and clickable: everything else the highlighted row can do.
    private var moreActions: some View {
        Button { model.togglePalette() } label: {
            KeyHint(keys: "⌘K", title: L("Diğer işlemler", "More actions"), strong: model.paletteOpen)
        }
        .buttonStyle(.plain)
        .focusable(false)
        .help(L("Seçili satırla yapabileceğin her şey: kısayol ata, favorilere ekle, Finder'da göster… Sağ tık da açar.",
                "Everything the selected row can do: set a shortcut, add to favourites, show in Finder… A right-click opens it too."))
    }

    /// "=" maths, ">" commands, "/" files, ":" emoji, "?" AI: a click types the sign, the one in use stands out.
    private func prefixHints(titled: Bool) -> some View {
        let typed = model.text.trimmingCharacters(in: .whitespaces)
        return HStack(spacing: titled ? Theme.Spacing.m : Theme.Spacing.s) {
            ForEach(Self.prefixes, id: \.sign) { prefix in
                Button { model.text = prefix.sign } label: {
                    KeyLead(keys: prefix.sign, title: titled ? prefix.title : nil, strong: typed.hasPrefix(prefix.sign))
                }
                .buttonStyle(.plain)
                .focusable(false)
                .help(prefix.help)
            }
        }
    }

    private static var prefixes: [(sign: String, title: String, help: String)] {
        [("=", L("Hesap", "Maths"), L("Başa = yaz: yalnız hesap ve çeviri", "Type = first: maths and conversions only")),
         (">", L("Komutlar", "Commands"), L("Başa > yaz: yalnız komutlar, türlerine göre", "Type > first: commands only, by kind")),
         ("/", L("Dosyalar", "Files"), L("Başa / yaz: yalnız dosyalar", "Type / first: files only")),
         (":", "Emoji", L("Başa : yaz: emoji ara", "Type : first: find an emoji"))]
            + (Prefs.bool(Prefs.aiAsk) ? [("?", L("AI'a sor", "Ask AI"), L("Başa ? yaz: soruyu AI'a sor", "Type ? first: ask AI"))] : [])
    }
}

/// ⌘K: what can be done with the selected row, searchable, run with ↩.
private struct ActionPalette: View {
    @Bindable var model: LauncherModel
    var focus: FocusState<LauncherView.Field?>.Binding

    var body: some View {
        let actions = model.paletteActions
        let selectedID = actions.isEmpty ? nil : actions[min(model.paletteSelection, actions.count - 1)].id
        let headers = Set(actions.indices.filter { $0 == 0 || actions[$0].group != actions[$0 - 1].group })
        let height = min(CGFloat(actions.count) * Theme.paletteRow + CGFloat(headers.count) * Theme.menuLine + Theme.Spacing.s,
                         Theme.paletteMaxList)
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(actions.enumerated()), id: \.element.id) { index, action in
                            if headers.contains(index) {
                                Text(verbatim: action.group).font(Theme.smallStrong).foregroundStyle(Theme.textMuted)
                                    .lineLimit(1).truncationMode(.tail)
                                    .padding(.horizontal, Theme.Spacing.s)
                                    .frame(height: Theme.menuLine, alignment: .bottom)
                            }
                            Button { model.runPaletteAction(action) } label: {
                                PaletteRow(action: action, selected: action.id == selectedID)
                            }
                            .buttonStyle(.plain)
                            .focusable(false)
                            .id(action.id)
                            .onContinuousHover { phase in
                                guard case .active = phase, model.pointerMoved() else { return }
                                model.paletteSelection = index
                            }
                        }
                        if actions.isEmpty {
                            Text(L("Eylem yok", "No actions")).font(Theme.small).foregroundStyle(Theme.textMuted)
                                .frame(maxWidth: .infinity).frame(height: Theme.paletteRow)
                        }
                    }
                    .padding(Theme.Spacing.xs)
                }
                .scrollIndicators(.never)
                .frame(height: max(height, Theme.paletteRow + Theme.Spacing.s))
                .onChange(of: selectedID) { _, id in if let id { proxy.scrollTo(id) } }
            }
            // What the highlighted action does, when its name alone doesn't say.
            if let detail = actions.first(where: { $0.id == selectedID })?.detail {
                Text(verbatim: detail).font(Theme.small).foregroundStyle(Theme.textMuted).lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, Theme.Spacing.m)
                    .padding(.bottom, Theme.Spacing.s)
            }
            Rectangle().fill(Theme.hairline).frame(height: 1)
            TextField(L("İşlem ara", "Search actions"), text: $model.paletteQuery)
                .textFieldStyle(.plain)
                .font(Theme.body)
                .focused(focus, equals: .palette)
                .padding(.horizontal, Theme.Spacing.m)
                .frame(height: Theme.launcherFooter + Theme.Spacing.xs)
        }
        .frame(width: Theme.paletteWidth)
        .background {
            if Prefs.string(Prefs.panelStyle) == "opaque" { Theme.surfaceRaised } else { MenuMaterial(blending: .withinWindow) }
        }
        .clipShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).strokeBorder(Theme.hairline))
        .shadow(color: .black.opacity(0.25), radius: Theme.Spacing.m, y: Theme.Spacing.xs)
    }
}

private struct PaletteRow: View {
    let action: LauncherAction
    let selected: Bool

    var body: some View {
        HStack(spacing: Theme.Spacing.s) {
            Image(systemName: action.symbol).font(Theme.small)
                .foregroundStyle(action.destructive ? Theme.danger : selected ? Theme.accent : Theme.textMuted)
                .frame(width: Theme.menuIcon)
            Text(verbatim: action.title).font(Theme.body).foregroundStyle(action.destructive ? Theme.danger : Theme.text).lineLimit(1)
            Spacer(minLength: Theme.Spacing.s)
            if let shortcut = action.shortcut {
                Text(verbatim: shortcut).font(Theme.small).foregroundStyle(Theme.textMuted)
            }
        }
        .padding(.horizontal, Theme.Spacing.s)
        .frame(height: Theme.paletteRow)
        .background(selected ? Theme.hover : .clear, in: RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous))
        .contentShape(Rectangle())
    }
}

/// A key in its box, then what it does: for things to type or press, read left to right.
private struct KeyLead: View {
    let keys: String
    var title: String?
    var strong = false

    var body: some View {
        HStack(spacing: Theme.Spacing.xs) {
            Text(verbatim: keys)
                .font(Theme.small).monospaced().foregroundStyle(strong ? Theme.text : Theme.textMuted)
                .padding(.horizontal, Theme.Spacing.xs)
                .background(strong ? Theme.hover : Theme.track, in: RoundedRectangle(cornerRadius: Theme.fieldRadius / 2, style: .continuous))
            if let title {
                Text(verbatim: title).font(strong ? Theme.smallStrong : Theme.small)
                    .foregroundStyle(strong ? Theme.text : Theme.textMuted).lineLimit(1).fixedSize()
            }
        }
        .contentShape(Rectangle())
    }
}

private struct KeyHint: View {
    let keys: String
    let title: String
    var strong = false

    var body: some View {
        HStack(spacing: Theme.Spacing.xs) {
            Text(verbatim: title).font(strong ? Theme.smallStrong : Theme.small).foregroundStyle(strong ? Theme.text : Theme.textMuted)
            Text(verbatim: keys)
                .font(Theme.small).foregroundStyle(Theme.textMuted)
                .padding(.horizontal, Theme.Spacing.xs)
                .background(Theme.track, in: RoundedRectangle(cornerRadius: Theme.fieldRadius / 2, style: .continuous))
        }
    }
}

private struct LauncherRow: View {
    let item: LauncherItem
    let selected: Bool
    var compact = false

    var body: some View {
        HStack(spacing: Theme.Spacing.m) {
            icon.frame(width: Theme.launcherIcon, height: Theme.launcherIcon)
            Text(verbatim: item.title).font(Theme.body).foregroundStyle(Theme.text).lineLimit(1)
                .layoutPriority(1)
            if !compact, let subtitle = item.subtitle, !subtitle.isEmpty {
                Text(verbatim: subtitle).font(Theme.small).foregroundStyle(Theme.textMuted).lineLimit(1)
            }
            Spacer(minLength: Theme.Spacing.s)
            if item.clip?.pinned == true {
                Image(systemName: "pin.fill").font(Theme.small).foregroundStyle(Theme.accent)
            }
            if let accessory = item.accessory {
                Text(verbatim: accessory).font(Theme.small).foregroundStyle(Theme.textMuted).lineLimit(1).fixedSize()
            }
        }
        .padding(.horizontal, Theme.Spacing.m)
        .frame(height: Theme.launcherRow)
        .background(selected ? Theme.hover : .clear, in: RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous))
        .padding(.horizontal, Theme.Spacing.xs)
        .contentShape(Rectangle())
    }

    @ViewBuilder private var icon: some View {
        switch item.icon {
        case .symbol(let name):
            Image(systemName: name).font(Theme.body).foregroundStyle(selected ? Theme.accent : Theme.textMuted)
        case .app(let path):
            Image(nsImage: AppIndex.shared.icon(path)).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
        case .clip(let clip):
            ClipIcon(clip: clip, selected: selected)
        case .emoji(let character):
            Text(verbatim: character).font(Theme.title)
        }
    }
}

private struct ClipIcon: View {
    let clip: ClipItem
    let selected: Bool

    var body: some View {
        switch clip.kind {
        case .image:
            if let image = Thumbnails.image(for: clip) {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
                    .frame(width: Theme.launcherIcon, height: Theme.launcherIcon)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.fieldRadius / 2, style: .continuous))
            } else {
                Image(systemName: clip.symbol).foregroundStyle(Theme.textMuted)
            }
        case .color:
            Circle().fill(Color(hex: clip.text ?? "") ?? .clear).overlay(Circle().strokeBorder(Theme.hairline))
                .padding(Theme.Spacing.xs / 2)
        case .files:
            if let first = clip.files?.first {
                Image(nsImage: AppIndex.shared.icon(first)).resizable().aspectRatio(contentMode: .fit)
            }
        default:
            Image(systemName: clip.symbol).font(Theme.body).foregroundStyle(selected ? Theme.accent : Theme.textMuted)
        }
    }
}

/// The right-hand pane: the thing in full, scrollable, over a few facts about it.
private struct PreviewPane<Content: View>: View {
    let info: [(title: String, value: String)]
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                content.frame(maxWidth: .infinity, alignment: .topLeading).padding(Theme.Spacing.l)
            }
            .scrollIndicators(.never)
            Rectangle().fill(Theme.hairline).frame(height: 1)
            VStack(spacing: Theme.Spacing.xs) {
                ForEach(info.indices, id: \.self) { index in
                    HStack {
                        Text(verbatim: info[index].title).foregroundStyle(Theme.textMuted)
                        Spacer()
                        Text(verbatim: info[index].value).foregroundStyle(Theme.text).lineLimit(1).truncationMode(.middle)
                            .help(info[index].value)
                    }
                    .font(Theme.small)
                }
            }
            .padding(Theme.Spacing.l)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// The clipboard item in full: its text, picture, colour or files, and where and when it was copied.
private struct ClipPreview: View {
    let clip: ClipItem?

    var body: some View {
        if let clip {
            PreviewPane(info: info(clip)) { content(clip) }
        } else {
            Spacer().frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func info(_ clip: ClipItem) -> [(title: String, value: String)] {
        var list = [(L("Kaynak", "From"), clip.app ?? "—"),
                    (L("Zaman", "Copied"), clip.date.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened).locale(Format.locale)))]
        if let text = clip.text { list.append((L("Karakter", "Characters"), "\(text.count)")) }
        if clip.rtf != nil || clip.html != nil { list.append((L("Biçim", "Format"), L("Biçimli metin", "Formatted text"))) }
        return list
    }

    @ViewBuilder private func content(_ clip: ClipItem) -> some View {
        switch clip.kind {
        case .image:
            if let image = Thumbnails.preview(for: clip) {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous))
            }
        case .color:
            VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).fill(Color(hex: clip.text ?? "") ?? .clear)
                    .frame(height: Theme.launcherRow * 3)
                Text(verbatim: clip.text ?? "").font(Theme.bodyStrong).foregroundStyle(Theme.text)
            }
        case .files:
            VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                ForEach(clip.files ?? [], id: \.self) { path in
                    Text(verbatim: path).font(Theme.small).foregroundStyle(Theme.text).textSelection(.enabled)
                }
            }
        case .text, .link:
            Text(verbatim: clip.text ?? "").font(Theme.code).foregroundStyle(Theme.text)
                .textSelection(.enabled)
        }
    }
}

/// Everything a full-output script printed, scrollable and selectable.
private struct ScriptOutputView: View {
    let output: ScriptOutput

    var body: some View {
        ScrollView {
            Group {
                if output.text.isEmpty {
                    Text(L("Çıktı yok", "No output")).font(Theme.body).foregroundStyle(Theme.textMuted)
                } else {
                    Text(verbatim: output.text).font(Theme.code).foregroundStyle(Theme.text).textSelection(.enabled)
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .padding(Theme.Spacing.l)
        }
        .scrollIndicators(.never)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// A file, note or snippet in full, beside the list, like a clipboard item.
private struct ItemPreview: View {
    let preview: LauncherPreview

    var body: some View {
        switch preview {
        case .file(let url):
            FilePreview(url: url)
        case .note(let id):
            if let note = NoteStore.shared.notes.first(where: { $0.id == id }) {
                PreviewPane(info: [
                    (L("Değişti", "Changed"), note.modified.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened).locale(Format.locale))),
                    (L("Karakter", "Characters"), "\(note.text.count)"),
                ]) {
                    Text(verbatim: note.text).font(Theme.body).foregroundStyle(Theme.text).textSelection(.enabled)
                }
            }
        case .snippet(let snippet):
            let asks = snippet.arguments.enumerated().map { $1.name ?? L("Değer \($0 + 1)", "Value \($0 + 1)") }
            PreviewPane(info: [(L("Kısaltma", "Keyword"), snippet.keyword.isEmpty ? "—" : snippet.keyword)]
                + (asks.isEmpty ? [] : [(L("Sorulan", "Asks for"), asks.joined(separator: ", "))])) {
                // As written, placeholders and all, so it's clear what will be asked and filled in.
                Text(verbatim: snippet.text).font(Theme.code).foregroundStyle(Theme.text).textSelection(.enabled)
            }
        case .text(let text, let info):
            PreviewPane(info: info) {
                // Only the start of a very long answer: all of it is still copied.
                Text(verbatim: text.count > 20_000 ? String(text.prefix(20_000)) + "\n…" : text)
                    .font(Theme.code).foregroundStyle(Theme.text).textSelection(.enabled)
            }
        }
    }
}

/// A file's Quick Look picture, or the start of it when it is text, read off the main thread.
private struct FilePreview: View {
    let url: URL
    @State private var loaded: Thumbnails.FileLook?

    var body: some View {
        PreviewPane(info: info) {
            if let text = loaded?.facts.text {
                Text(verbatim: text).font(Theme.code).foregroundStyle(Theme.text).textSelection(.enabled)
            } else if let image = loaded?.image {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fit)
                    .frame(maxWidth: .infinity, maxHeight: Theme.launcherHeight / 2)
            }
        }
        .task(id: url) {
            // The last file's look must not stay up while this one loads.
            loaded = Thumbnails.kept(url)
            guard loaded == nil else { return }
            // The facts first; Quick Look can take a moment longer.
            var look = Thumbnails.FileLook(facts: await Thumbnails.facts(url))
            loaded = look
            if look.facts.text == nil {
                look.image = await Thumbnails.quickLook(url)
                guard !Task.isCancelled else { return }
                loaded = look
            }
            Thumbnails.keep(url, look)
        }
    }

    private var info: [(title: String, value: String)] {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        var list = [(L("Konum", "Where"), url.deletingLastPathComponent().path.replacingOccurrences(of: home, with: "~"))]
        if let facts = loaded?.facts {
            if let kind = facts.kind { list.insert((L("Tür", "Kind"), kind), at: 0) }
            if let size = facts.size { list.append((L("Boyut", "Size"), size)) }
            if let modified = facts.modified {
                list.append((L("Değişti", "Changed"), modified.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened).locale(Format.locale))))
            }
        }
        return list
    }
}

/// Small copies of clipboard images (64 px), decoded once; the full pictures stay on disk.
@MainActor
enum Thumbnails {
    private static var cache: [UUID: NSImage] = [:]

    static func image(for clip: ClipItem) -> NSImage? {
        if let image = cache[clip.id] { return image }
        guard let data = ClipboardHistory.shared.imageData(clip),
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 64,
              ] as CFDictionary) else { return nil }
        if cache.count > 200 { cache.removeAll() }
        let image = NSImage(cgImage: thumbnail, size: NSSize(width: thumbnail.width / 2, height: thumbnail.height / 2))
        cache[clip.id] = image
        return image
    }

    /// The preview's picture, decoded once per item (up to 1600 px) instead of on every redraw; a few are kept.
    private static var previews: [(id: UUID, image: NSImage)] = []

    static func preview(for clip: ClipItem) -> NSImage? {
        if let hit = previews.first(where: { $0.id == clip.id }) { return hit.image }
        guard let data = ClipboardHistory.shared.imageData(clip),
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let decoded = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 1600,
                  kCGImageSourceCreateThumbnailWithTransform: true,
              ] as CFDictionary) else { return nil }
        let image = NSImage(cgImage: decoded, size: NSSize(width: decoded.width, height: decoded.height))
        previews.insert((clip.id, image), at: 0)
        if previews.count > 4 { previews.removeLast() }
        return image
    }

    static func clear() {
        cache.removeAll()
        previews.removeAll()
        files.removeAll()
    }

    /// What the preview pane shows for a file.
    struct FileLook {
        var facts: FileFacts
        var image: NSImage?
    }

    /// Read off the main thread: what kind, how big, when changed, and the start of a text file.
    struct FileFacts: Sendable {
        var text: String?
        var kind: String?
        var size: String?
        var modified: Date?
    }

    /// The last few files looked at, so arrowing back and forth doesn't read them again.
    private static var files: [(path: String, look: FileLook)] = []

    static func kept(_ url: URL) -> FileLook? { files.first { $0.path == url.path }?.look }

    static func keep(_ url: URL, _ look: FileLook) {
        files.removeAll { $0.path == url.path }
        files.insert((url.path, look), at: 0)
        if files.count > 6 { files.removeLast() }
    }

    static func facts(_ url: URL) async -> FileFacts {
        await Task.detached(priority: .userInitiated) { readFile(url) }.value
    }

    static func quickLook(_ url: URL) async -> NSImage? {
        let request = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: 320, height: 320), scale: 2,
                                                   representationTypes: .all)
        return try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).nsImage
    }

    /// The first lines of a text file: a few kilobytes, never the whole file.
    nonisolated static let textLimit = 16_384

    nonisolated private static func readFile(_ url: URL) -> FileFacts {
        let values = try? url.resourceValues(forKeys: [.localizedTypeDescriptionKey, .fileSizeKey, .contentModificationDateKey,
                                                       .contentTypeKey, .isDirectoryKey])
        var facts = FileFacts(kind: values?.localizedTypeDescription, modified: values?.contentModificationDate)
        let folder = values?.isDirectory == true
        if !folder, let bytes = values?.fileSize {
            facts.size = ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
        }
        // Rich text is text too, but its raw markup is no preview: Quick Look draws it instead.
        guard !folder, let type = values?.contentType, type.conforms(to: .text), !type.conforms(to: .rtf),
              let handle = try? FileHandle(forReadingFrom: url) else { return facts }
        defer { try? handle.close() }
        facts.text = firstLines(of: (try? handle.read(upToCount: textLimit)) ?? Data(), cut: true)
        return facts
    }

    /// Up to 80 lines. When the bytes stop early (`cut`), the last line is dropped: it may end mid-character.
    nonisolated static func firstLines(of data: Data, cut: Bool) -> String {
        var lines = String(decoding: data, as: UTF8.self).split(separator: "\n", omittingEmptySubsequences: false)
        if cut, data.count >= textLimit, lines.count > 1 { lines.removeLast() }
        return lines.prefix(80).joined(separator: "\n")
    }
}

extension Color {
    /// "#1DB954" or "#FFF".
    init?(hex: String) {
        var value = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("#") { value.removeFirst() }
        if value.count == 3 { value = value.map { "\($0)\($0)" }.joined() }
        guard value.count == 6, let number = UInt32(value, radix: 16) else { return nil }
        self.init(nsColor: Theme.RGBA.hex(number).nsColor)
    }
}

/// Types an example into the empty search, holds it with what it does, deletes it, then the next one. Still text
/// with Reduce Motion.
private struct LauncherTypingHint: View {
    let fallback: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private static let examples = LauncherExamples.typed
    private static let typeStep = 0.08, holdTime = 2.0, eraseStep = 0.035, gap = 0.4

    var body: some View {
        if reduceMotion {
            label(fallback)
        } else {
            // Only when a letter comes or goes, not 28 times a second through the pauses as well.
            TimelineView(ChangeSchedule()) { context in
                let frame = Self.frame(at: context.date.timeIntervalSinceReferenceDate)
                HStack(spacing: Theme.Spacing.m) {
                    label(L("Dene: ", "Try: ") + frame.text + "▏")
                    if let does = frame.does {
                        Text(verbatim: "→ " + does).font(Theme.body).foregroundStyle(Theme.textMuted).lineLimit(1)
                            .transition(.opacity)
                    }
                }
                .animation(.easeOut(duration: 0.2), value: frame.does)
            }
        }
    }

    private func label(_ text: String) -> some View {
        Text(verbatim: text).font(Theme.input).foregroundStyle(Theme.textMuted).lineLimit(1)
    }

    /// The moments the hint changes: each letter typed or erased, and the ends of the hold and the gap.
    private struct ChangeSchedule: TimelineSchedule {
        func entries(from start: Date, mode: TimelineScheduleMode) -> AnySequence<Date> {
            AnySequence(sequence(first: start) { date in
                Date(timeIntervalSinceReferenceDate: LauncherTypingHint.nextChange(after: date.timeIntervalSinceReferenceDate))
            })
        }
    }

    /// The first moment after `time` at which `frame(at:)` gives something new.
    static func nextChange(after time: Double) -> Double {
        let cycles = examples.map { Double($0.text.count) * (typeStep + eraseStep) + holdTime + gap }
        let total = cycles.reduce(0, +)
        guard total > 0 else { return time + 1 }
        let base = time - time.truncatingRemainder(dividingBy: total)
        var t = time - base, start = 0.0
        for (example, cycle) in zip(examples, cycles) {
            guard t >= cycle else {
                let typing = Double(example.text.count) * typeStep, erasing = Double(example.text.count) * eraseStep
                let next: Double
                if t < typing { next = (floor(t / typeStep) + 1) * typeStep }
                else if t < typing + holdTime { next = typing + holdTime }
                else if t < typing + holdTime + erasing { next = typing + holdTime + (floor((t - typing - holdTime) / eraseStep) + 1) * eraseStep }
                else { next = cycle }
                // A hair past the boundary, so rounding can't land the frame on the letter before.
                return base + start + max(next, t + 0.001) + 0.002
            }
            t -= cycle
            start += cycle
        }
        return base + total
    }

    /// The visible part of the example for a moment in time, and what it does once typed in full; one cycle each.
    private static func frame(at time: Double) -> (text: String, does: String?) {
        let cycles = examples.map { Double($0.text.count) * (typeStep + eraseStep) + holdTime + gap }
        var t = time.truncatingRemainder(dividingBy: cycles.reduce(0, +))
        for (example, cycle) in zip(examples, cycles) {
            guard t >= cycle else {
                let word = example.text, typing = Double(word.count) * typeStep
                if t < typing { return (String(word.prefix(Int(t / typeStep))), nil) }
                if t < typing + holdTime { return (word, example.does) }
                return (String(word.prefix(max(0, word.count - Int((t - typing - holdTime) / eraseStep)))), nil)
            }
            t -= cycle
        }
        return ("", nil)
    }
}
