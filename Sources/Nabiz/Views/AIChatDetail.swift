// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import SwiftUI
import PDFKit
import UniformTypeIdentifiers

/// The open chat (or a new one): the messages and the message box.
struct AIChatDetail: View {
    @Bindable var state: AIChatState

    var body: some View {
        let conversation = state.conversation
        let engine = conversation?.engine ?? state.engine
        // The side chat sits beside the chat (never over it), which narrows to make room, down to a readable width.
        GeometryReader { geometry in
        let sideWidth = max(260, min(360, geometry.size.width - 440))
        HStack(spacing: 0) {
        VStack(spacing: 0) {
            if let conversation, !conversation.messages.isEmpty {
                if state.finding {
                    // Above the chat, not over it, so the match it shows is never hidden behind it.
                    HStack {
                        Spacer(minLength: 0)
                        FindBar(state: state)
                    }
                    .padding(.top, Theme.Spacing.s)
                    .padding(.trailing, Theme.Spacing.l)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
                AITranscriptView(conversation: conversation, state: state)
            } else {
                AIWelcome(engine: engine, state: state)
            }
            AIComposer(state: state)
                .frame(maxWidth: 780)
                .padding(.horizontal, Theme.Spacing.xl)
                .padding(.bottom, Theme.Spacing.m)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
            if state.sideOpen, conversation != nil {
                SideChatPanel(state: state, width: sideWidth)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        }
        .animation(.easeOut(duration: 0.15), value: state.finding)
        .overlay {
            if state.dropping {
                RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
                    .strokeBorder(Theme.accent.opacity(0.7), style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                    .background(Theme.accent.opacity(0.05), in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
                    .overlay {
                        Label(L("Eklemek için bırak", "Drop to attach"), systemImage: "paperclip")
                            .font(Theme.scaled(Theme.chatText - 1, weight: .medium))
                            .foregroundStyle(Theme.text)
                            .padding(.horizontal, Theme.Spacing.l)
                            .frame(height: 36)
                            .background(.regularMaterial, in: Capsule())
                    }
                    .padding(Theme.Spacing.m)
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.12), value: state.dropping)

        // esc while reading (not only in the box): stop the answer, or cancel an edit.
        .onExitCommand { state.escape() }
        .onDrop(of: [.fileURL], isTargeted: $state.dropping) { providers in
            for provider in providers {
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    guard let url else { return }
                    Task { @MainActor in state.attach(file: url) }
                }
            }
            return true
        }
    }
}

/// ⌘F: find words in the open chat. ↩ the match above, ⇧↩ below, esc closes.
struct FindBar: View {
    @Bindable var state: AIChatState
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: Theme.Spacing.xs) {
            Image(systemName: "magnifyingglass").font(Theme.body).foregroundStyle(Theme.textMuted)
                .frame(width: 16)
            TextField(L("Sohbette ara", "Find in chat"), text: $state.findQuery)
                .textFieldStyle(.plain)
                .font(Theme.body)
                .frame(width: 170)
                .focused($focused)
                .onSubmit { state.findStep(NSEvent.modifierFlags.contains(.shift) ? 1 : -1) }
                .onExitCommand { state.finding = false }
            Text(verbatim: count)
                .font(Theme.small).monospacedDigit()
                .foregroundStyle(Theme.textMuted)
                .fixedSize()
            Rectangle().fill(Theme.hairline).frame(width: 1, height: 16).padding(.horizontal, 2)
            step("chevron.up", L("Önceki (↩)", "Previous (↩)"), -1)
            step("chevron.down", L("Sonraki (⇧↩)", "Next (⇧↩)"), 1)
            Button { state.finding = false } label: {
                Image(systemName: "xmark").font(Theme.small.weight(.medium)).foregroundStyle(Theme.textMuted)
                    .frame(width: 22, height: 22).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(L("Kapat (esc)", "Close (esc)"))
        }
        .padding(.leading, Theme.Spacing.s + 2)
        .padding(.trailing, Theme.Spacing.xs)
        .frame(height: 34)
        .background(.regularMaterial, in: Capsule())
        .overlay { Capsule().strokeBorder(Theme.hairline) }
        .onAppear { focused = true; state.updateFind() }
        .onChange(of: state.focusFind) { _, _ in focused = true }
        .onChange(of: state.findQuery) { _, _ in state.updateFind() }
        .onChange(of: state.conversation?.messages.count) { _, _ in state.updateFind() }
    }

    private var count: String {
        if state.findQuery.trimmingCharacters(in: .whitespaces).isEmpty { return "" }
        if state.findMatches.isEmpty { return L("Sonuç yok", "No results") }
        return "\(state.findIndex + 1)/\(state.findMatches.count)"
    }

    private func step(_ symbol: String, _ help: String, _ by: Int) -> some View {
        Button { state.findStep(by) } label: {
            Image(systemName: symbol).font(Theme.small.weight(.medium))
                .foregroundStyle(state.findMatches.isEmpty ? Theme.textMuted.opacity(0.5) : Theme.text)
                .frame(width: 22, height: 22).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(state.findMatches.isEmpty)
        .help(help)
    }
}

/// The empty chat: the AI's mark, a greeting and a few ways to start.
struct AIWelcome: View {
    let engine: AIEngine
    @Bindable var state: AIChatState

    var body: some View {
        VStack(spacing: Theme.Spacing.l) {
            Spacer()
            AIBrandMark(engine: engine, size: 48)
            Text(verbatim: greeting)
                .font(Theme.scaled(Theme.chatText * 1.73, weight: .semibold))
                .foregroundStyle(Theme.text)
            Text(L("\(engine.shortName) ile sohbet et", "Chat with \(engine.shortName)") + subtitle)
                .font(Theme.body).foregroundStyle(Theme.textMuted)
            FlowChips(chips: chips)
                .frame(maxWidth: 640)
            Spacer()
        }
        .frame(maxWidth: .infinity)
        .padding(Theme.Spacing.xl)
    }

    private var subtitle: String {
        engine == .onDevice ? L(" · ücretsiz, bu Mac'te, internetsiz", " · free, on this Mac, offline") : ""
    }

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        let name = NSFullUserName().split(separator: " ").first.map(String.init) ?? ""
        let hello = switch hour {
        case 5..<12: L("Günaydın", "Good morning")
        case 12..<18: L("İyi günler", "Good afternoon")
        default: L("İyi akşamlar", "Good evening")
        }
        return name.isEmpty ? hello : "\(hello), \(name)"
    }

    private var chips: [StarterChip] {
        var list: [StarterChip] = []
        if let copied = ClipboardHistory.shared.items.first(where: { $0.text != nil && $0.kind == .text })?.text,
           !SecretText.looksSecret(copied), copied.utf8.count <= AIChatState.attachmentLimit {
            list.append(StarterChip(title: L("Panodakini özetle", "Summarise what I copied"), symbol: "text.append") {
                state.send(AITextTask.summarize.title, attachment: copied, prompt: AITextTask.summarize.prompt(copied),
                           attachmentName: L("Kopyalanan metin", "Copied text"))
            })
        }
        list.append(StarterChip(title: L("Basitçe açıkla", "Explain simply"), symbol: "lightbulb") { fill(L("Bana basitçe açıkla: ", "Explain simply: ")) })
        list.append(StarterChip(title: L("E-posta yaz", "Write an email"), symbol: "envelope") { fill(L("Kısa ve kibar bir e-posta yaz: ", "Write a short, polite email: ")) })
        list.append(StarterChip(title: L("Kodu incele", "Review code"), symbol: "chevron.left.forwardslash.chevron.right") {
            fill(L("Bu kodu incele, hataları ve iyileştirmeleri söyle:\n", "Review this code and point out bugs and improvements:\n"))
        })
        list.append(StarterChip(title: L("Fikir üret", "Brainstorm"), symbol: "sparkles") { fill(L("Şunun için 5 fikir ver: ", "Give me 5 ideas for: ")) })
        return list
    }

    /// Starters that need your words only fill the message box.
    private func fill(_ text: String) {
        state.draft = text
        state.focusComposer += 1
    }
}

struct StarterChip: Identifiable {
    let id = UUID()
    let title: String
    let symbol: String
    let action: () -> Void
}

/// Starter chips that wrap onto a second line when the window is narrow.
struct FlowChips: View {
    let chips: [StarterChip]

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Theme.Spacing.s) { ForEach(chips) { ChipButton(chip: $0) } }
            VStack(spacing: Theme.Spacing.s) {
                HStack(spacing: Theme.Spacing.s) { ForEach(chips.prefix(3)) { ChipButton(chip: $0) } }
                HStack(spacing: Theme.Spacing.s) { ForEach(chips.dropFirst(3)) { ChipButton(chip: $0) } }
            }
        }
    }
}

struct ChipButton: View {
    let chip: StarterChip
    @State private var hovering = false

    var body: some View {
        Button(action: chip.action) {
            Label(chip.title, systemImage: chip.symbol)
                .font(Theme.small)
                .foregroundStyle(Theme.text)
                .padding(.horizontal, Theme.Spacing.m)
                .padding(.vertical, Theme.Spacing.s)
                .background(hovering ? Theme.hover : Theme.track, in: Capsule())
                .overlay { Capsule().strokeBorder(Theme.hairline) }
                .fixedSize()
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}
