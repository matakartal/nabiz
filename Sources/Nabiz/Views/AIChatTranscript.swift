// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import SwiftUI
import PDFKit
import UniformTypeIdentifiers

/// The messages of a chat: yours in bubbles on the right (copy and edit on hover), the AI's as formatted text with
/// its mark, model, time, copy and "write again" underneath. Follows the answer while you're at the bottom; a ↓ button
/// brings you back when you've scrolled up. Shared by the window and the launcher.
struct AITranscriptView: View {
    let conversation: AIConversation
    var state: AIChatState?
    var compact = false
    @State private var atBottom = true
    @State private var viewport: CGFloat = 0
    /// The question you're reading now (the last one whose top has scrolled past the upper third).
    @State private var current: UUID?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var questions: [AIMessage] { conversation.messages.filter { $0.role == .user } }
    private var showsNavigator: Bool { !compact && questions.count > 1 }

    var body: some View {
        let size: CGFloat = compact ? Theme.chatCompactText : Theme.chatText
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: compact ? Theme.Spacing.l : Theme.Spacing.xl + 4) {
                    ForEach(conversation.messages) { message in
                        if message.role == .user {
                            UserBubble(message: message, size: size, edit: state.map { state in { state.edit(message) } })
                                .background(GeometryReader { geometry in
                                    Color.clear.preference(key: MessageOffsets.self,
                                                           value: [message.id: geometry.frame(in: .named("transcript")).minY])
                                })
                                .background { findMark(message.id) }
                                .id(message.id)
                                .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .bottom)))
                        } else {
                            AIAnswer(message: message, conversation: conversation, size: size, compact: compact,
                                     isLast: message.id == conversation.messages.last?.id,
                                     fork: state.map { state in { state.fork(at: message) } },
                                     quote: state.map { state in { state.quoteSelection(fallback: message.text) } })
                                .background { findMark(message.id) }
                                .id(message.id)
                                .transition(.opacity)
                        }
                        if message.id == conversation.summarizedID, let summary = conversation.summary {
                            SummaryDivider(summary: summary, size: size)
                        }
                    }
                    if conversation.compacting {
                        AIThinkingLabel(engine: conversation.engine, text: L("Sohbet özetleniyor…", "Summarizing the chat…"), size: size * 0.9)
                    }
                    Color.clear.frame(height: 1).id("bottom")
                        .background(GeometryReader { geometry in
                            Color.clear.preference(key: BottomOffset.self, value: geometry.frame(in: .named("transcript")).minY)
                        })
                }
                .frame(maxWidth: compact ? .infinity : 740, alignment: .leading)
                // Room for the navigator on the left (and the same on the right, so the column stays centred).
                .padding(.horizontal, compact ? Theme.Spacing.l : (showsNavigator ? 48 : Theme.Spacing.xl))
                .padding(.vertical, compact ? Theme.Spacing.m : Theme.Spacing.l)
                .frame(maxWidth: .infinity)
                .animation(.easeOut(duration: 0.25), value: conversation.messages.count)
            }
            .coordinateSpace(name: "transcript")
            // The navigator replaces the scroll bar in the window; the launcher keeps the system one.
            .scrollIndicators(compact ? .automatic : .never)
            .background(GeometryReader { geometry in
                Color.clear
                    .onAppear { viewport = geometry.size.height }
                    .onChange(of: geometry.size.height) { _, height in viewport = height }
            })
            .onPreferenceChange(BottomOffset.self) { offset in
                let bottom = offset <= viewport + 60
                if bottom != atBottom { atBottom = bottom }
            }
            .onPreferenceChange(MessageOffsets.self) { offsets in
                guard showsNavigator else { return }
                var pick = questions.first?.id
                if atBottom {
                    pick = questions.last?.id
                } else {
                    for question in questions { if let top = offsets[question.id], top <= viewport * 0.33 { pick = question.id } }
                }
                if pick != current { current = pick }
            }
            .onAppear { proxy.scrollTo("bottom", anchor: .bottom) }
            .onChange(of: conversation.id) { _, _ in proxy.scrollTo("bottom", anchor: .bottom) }
            .onChange(of: state?.findTarget) { _, target in
                guard let target else { return }
                withAnimation(.easeOut(duration: 0.25)) { proxy.scrollTo(target, anchor: .center) }
            }
            .onChange(of: conversation.messages.count) { _, _ in
                withAnimation(.easeOut(duration: 0.25)) { proxy.scrollTo("bottom", anchor: .bottom) }
            }
            .onChange(of: conversation.messages.last?.text.count) { _, _ in
                // Follow the answer only while you're at the bottom; scrolling up to read stops it.
                if conversation.isRunning && atBottom { proxy.scrollTo("bottom", anchor: .bottom) }
            }
            .onChange(of: conversation.messages.last?.streaming) { _, streaming in
                // The answer ended: its error and "Try again", or its buttons, show in full while you're at the bottom.
                if streaming == false && atBottom { proxy.scrollTo("bottom", anchor: .bottom) }
            }
            .overlay(alignment: .leading) {
                if showsNavigator {
                    ChatNavigator(questions: questions, current: current ?? questions.last?.id, height: viewport) { id in
                        jump(to: id, proxy)
                    }
                    .padding(.leading, Theme.Spacing.m)
                    .transition(.opacity)
                }
            }
            .overlay(alignment: .bottom) {
                if !atBottom {
                    Button { withAnimation(.easeOut(duration: 0.3)) { proxy.scrollTo("bottom", anchor: .bottom) } } label: {
                        Image(systemName: "arrow.down")
                            .font(Theme.body.weight(.semibold))
                            .foregroundStyle(Theme.text)
                            .frame(width: 30, height: 30)
                            .background(.regularMaterial, in: Circle())
                            .overlay { Circle().strokeBorder(Theme.hairline) }
                    }
                    .buttonStyle(.plain)
                    .padding(.bottom, Theme.Spacing.s)
                    .transition(.opacity.combined(with: .scale(scale: 0.8)))
                    .help(L("En alta in", "Jump to the latest"))
                }
            }
            .background {
                if showsNavigator {
                    // ⌥⌘↑ / ⌥⌘↓: previous / next question (⌘↑ alone moves the caret in the composer).
                    Group {
                        Button("") { step(-1, proxy) }.keyboardShortcut(.upArrow, modifiers: [.command, .option])
                        Button("") { step(1, proxy) }.keyboardShortcut(.downArrow, modifiers: [.command, .option])
                    }
                    .hidden()
                }
            }
            .animation(.easeOut(duration: 0.18), value: atBottom)
        }
    }

    /// A soft highlight behind the message find is showing.
    @ViewBuilder private func findMark(_ id: UUID) -> some View {
        if let state, state.findTarget == id {
            // Find's own yellow, as in Safari and Notes.
            RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
                .fill(Color.yellow.opacity(0.16))
                .overlay { RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).strokeBorder(Color.yellow.opacity(0.55)) } // nabiz-ui: ignore find's own yellow, as in Safari
                .padding(-Theme.Spacing.s)
                .transition(.opacity)
        }
    }

    private func jump(to id: UUID, _ proxy: ScrollViewProxy) {
        current = id
        withAnimation(.easeOut(duration: 0.3)) { proxy.scrollTo(id, anchor: UnitPoint(x: 0.5, y: 0.03)) }
    }

    private func step(_ by: Int, _ proxy: ScrollViewProxy) {
        let list = questions
        guard let index = list.firstIndex(where: { $0.id == (current ?? list.last?.id) }) else { return }
        let next = index + by
        if next >= list.count {
            withAnimation(.easeOut(duration: 0.3)) { proxy.scrollTo("bottom", anchor: .bottom) }
        } else if next >= 0 {
            jump(to: list[next].id, proxy)
        }
    }
}

struct MessageOffsets: PreferenceKey {
    static let defaultValue: [UUID: CGFloat] = [:]
    static func reduce(value: inout [UUID: CGFloat], nextValue: () -> [UUID: CGFloat]) {
        value.merge(nextValue()) { $1 }
    }
}

/// Quick travel through a long chat, in place of the scroll bar: a short line per question, the one you're reading
/// longer and darker. Hover for the questions themselves; click one to jump to it.
struct ChatNavigator: View {
    let questions: [AIMessage]
    let current: UUID?
    let height: CGFloat
    let jump: (UUID) -> Void
    @State private var open = false
    @State private var hovered: UUID?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Room per line: roomy for a few questions, tighter for many, never taller than about half the view.
    private var step: CGFloat {
        guard !questions.isEmpty else { return 8 }
        return max(3, min(8, (height * 0.5) / CGFloat(questions.count)))
    }

    var body: some View {
        HStack(alignment: .center, spacing: Theme.Spacing.xs) {
            lines
            if open {
                list.transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(x: -6)))
            }
        }
        .onHover { over in withAnimation(.easeOut(duration: 0.15)) { open = over } }
    }

    private var lines: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(questions) { question in
                let active = question.id == current
                let lit = active || hovered == question.id
                Button { jump(question.id) } label: {
                    Capsule()
                        .fill(lit ? Theme.text : Theme.textMuted.opacity(0.45))
                        .frame(width: active ? 14 : 8, height: 2)
                        .frame(width: 18, height: step, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { over in hovered = over ? question.id : (hovered == question.id ? nil : hovered) }
            }
        }
        .padding(.vertical, Theme.Spacing.s)
        .padding(.horizontal, Theme.Spacing.xs)
        .contentShape(Rectangle())
        .animation(.easeOut(duration: 0.15), value: current)
    }

    private var list: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 1) {
                    ForEach(questions) { question in
                        NavigatorRow(title: Self.title(of: question), active: question.id == current,
                                     hovered: hovered == question.id) { jump(question.id) }
                            .onHover { over in hovered = over ? question.id : (hovered == question.id ? nil : hovered) }
                            .id(question.id)
                    }
                }
                .padding(Theme.Spacing.xs)
            }
            .scrollIndicators(.never)
            .frame(width: 260)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxHeight: max(120, height * 0.7))
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).strokeBorder(Theme.hairline) }
            .onAppear { if let current { proxy.scrollTo(current, anchor: .center) } }
        }
    }

    /// A question's first line; an attachment's name when it was only an attachment.
    static func title(of message: AIMessage) -> String {
        let line = message.text.split(whereSeparator: \.isNewline).first.map(String.init)?
            .trimmingCharacters(in: .whitespaces) ?? ""
        if !line.isEmpty { return line }
        return message.attachmentName ?? L("Ek", "Attachment")
    }
}

struct NavigatorRow: View {
    let title: String
    let active: Bool
    let hovered: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(verbatim: title)
                .font(Theme.body.weight(active ? .medium : .regular))
                .foregroundStyle(active || hovered ? Theme.text : Theme.textMuted)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Theme.Spacing.s)
                .frame(height: 26)
                .background(hovered ? Theme.hover : (active ? Theme.hover.opacity(0.6) : .clear),
                            in: RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct BottomOffset: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

struct UserBubble: View {
    let message: AIMessage
    let size: CGFloat
    var edit: (() -> Void)?
    @State private var hovering = false

    var body: some View {
        HStack(alignment: .bottom, spacing: Theme.Spacing.s) {
            Spacer(minLength: size * 4)
            VStack(alignment: .trailing, spacing: Theme.Spacing.xs) {
                if let images = message.images, !images.isEmpty {
                    HStack(spacing: Theme.Spacing.xs) {
                        ForEach(images, id: \.self) { MessageImage(name: $0, size: size) }
                    }
                }
                // Text read from images stays out of sight; other attached text shows as a card.
                if let attachment = message.attachment, message.images?.isEmpty ?? true {
                    AttachmentChip(text: attachment, name: message.attachmentName, size: size)
                }
                if !message.text.isEmpty {
                    // Copy and edit sit right beside the message they act on, not out at the side of an attachment.
                    HStack(alignment: .bottom, spacing: Theme.Spacing.s) {
                        if hovering { actions.transition(.opacity) }
                        Text(verbatim: message.text)
                            .font(Theme.scaled(size))
                            .foregroundStyle(Theme.text)
                            .lineSpacing(size * 0.2)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, size)
                            .padding(.vertical, size * 0.62)
                            .background(Theme.field, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
                            .help(message.date.formatted(date: .abbreviated, time: .shortened))
                    }
                }
            }
        }
        .onHover { over in withAnimation(.easeOut(duration: 0.12)) { hovering = over } }
    }

    private var actions: some View {
        HStack(spacing: Theme.Spacing.xs / 2) {
            AICopyButton(text: message.text, size: size * 0.8, label: false)
                .frame(width: 24, height: 24)
            if let edit {
                Button(action: edit) {
                    Image(systemName: "pencil").font(Theme.scaled(size * 0.8)).foregroundStyle(Theme.textMuted)
                        .frame(width: 24, height: 24).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(L("Düzenle ve yeniden gönder", "Edit and send again"))
            }
        }
    }
}

/// An image you sent, small; click to open it in Preview.
struct MessageImage: View {
    let name: String
    let size: CGFloat
    @State private var picture: NSImage?

    var body: some View {
        Group {
            if let picture {
                Button { NSWorkspace.shared.open(AIImages.url(name)) } label: {
                    Image(nsImage: picture)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: picture.size.width >= picture.size.height ? size * 10 : size * 6.5, height: size * 7.5)
                        .clipShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
                        .overlay { RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).strokeBorder(Theme.hairline) }
                }
                .buttonStyle(.plain)
                .help(L("Önizleme'de aç", "Open in Preview"))
            } else {
                RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).fill(Theme.track)
                    .frame(width: size * 7.5, height: size * 7.5)
                    .overlay { Image(systemName: "photo").foregroundStyle(Theme.textMuted) }
            }
        }
        .task(id: name) { picture = NSImage(contentsOf: AIImages.url(name)) }
    }
}

/// Attached text as a card ("Pasted text"); click to read all of it.
struct AttachmentChip: View {
    let text: String
    var name: String?
    let size: CGFloat
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            Button { withAnimation(.easeOut(duration: 0.2)) { open.toggle() } } label: {
                HStack(spacing: Theme.Spacing.s) {
                    Image(systemName: "doc.plaintext").font(Theme.scaled(size)).foregroundStyle(Theme.textMuted)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: name ?? text.split(whereSeparator: \.isNewline).first.map(String.init) ?? "")
                            .font(Theme.scaled(size * 0.9, weight: .medium)).foregroundStyle(Theme.text).lineLimit(1)
                        Text(L("\(text.count.formatted()) karakter", "\(text.count.formatted()) characters"))
                            .font(Theme.scaled(size * 0.78)).foregroundStyle(Theme.textMuted)
                    }
                    Image(systemName: open ? "chevron.up" : "chevron.down").font(Theme.scaled(size * 0.7)).foregroundStyle(Theme.textMuted)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if open {
                ScrollView {
                    Text(verbatim: text).font(Theme.scaled(size * 0.88)).foregroundStyle(Theme.text).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 200)
            }
        }
        .padding(size * 0.7)
        .frame(maxWidth: 380, alignment: .leading)
        .background(Theme.track, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).strokeBorder(Theme.hairline) }
    }
}

struct AIAnswer: View {
    let message: AIMessage
    let conversation: AIConversation
    let size: CGFloat
    let compact: Bool
    let isLast: Bool
    var fork: (() -> Void)?
    var quote: (() -> Void)?
    @State private var hovering = false

    private var engine: AIEngine { message.engine ?? conversation.engine }

    var body: some View {
        VStack(alignment: .leading, spacing: size * 0.7) {
            if !message.thinking.isEmpty {
                ThinkingDisclosure(message: message, engine: engine, size: size)
            }
            if message.streaming && message.searching {
                AIThinkingLabel(engine: engine, text: message.readingMac == true ? MCPTools.readingLabel(message.readingTool)
                                    : L("Web'de arıyor…", "Searching the web…"), size: size)
            }
            if message.text.isEmpty && message.streaming {
                if message.thinking.isEmpty && !message.searching { AIThinkingLabel(engine: engine, size: size) }
                if !compact { AISkeleton(color: engine.brand.tint).frame(maxWidth: 480) }
            } else if !message.text.isEmpty {
                MarkdownView(text: message.text, size: size, tint: engine.brand.multicolor ? engine.brand.colors[1] : engine.brand.tint,
                             streaming: message.streaming)
            }
            if message.streaming {
                // How long it has been at it, like the apps' "Working for 12s".
                HStack(spacing: Theme.Spacing.s) {
                    if !message.text.isEmpty { AIBrandMark(engine: engine, size: size, animating: true) }
                    TimelineView(.periodic(from: message.date, by: 1)) { context in
                        let seconds = max(0, Int(context.date.timeIntervalSince(message.date)))
                        if seconds >= 3 {
                            Text(verbatim: seconds < 60 ? L("\(seconds) sn", "\(seconds)s") : L("\(seconds / 60) dk \(seconds % 60) sn", "\(seconds / 60)m \(seconds % 60)s"))
                                .font(Theme.scaled(size * 0.78)).monospacedDigit()
                                .foregroundStyle(Theme.textMuted.opacity(0.8))
                        }
                    }
                }
            }
            if let error = message.error {
                HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.s) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.danger)
                    Text(verbatim: error).foregroundStyle(Theme.text).textSelection(.enabled)
                    if isLast {
                        Button(L("Tekrar dene", "Try again")) { conversation.regenerate() }
                            .buttonStyle(TextButtonStyle(font: Theme.scaled(size * 0.9), color: Theme.accent))
                    }
                }
                .font(Theme.scaled(size * 0.9))
                .padding(size * 0.7)
                .background(Theme.track, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
            }
            if !message.streaming && message.error == nil && !message.text.isEmpty {
                // Always under the newest answer; on hover under older ones, like the apps.
                footer.opacity(isLast || hovering ? 1 : 0)
            } else if message.stopped && message.text.isEmpty {
                Text(L("Durduruldu", "Stopped")).font(Theme.scaled(size * 0.85)).foregroundStyle(Theme.textMuted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .onHover { over in withAnimation(.easeOut(duration: 0.12)) { hovering = over } }
    }

    private var footer: some View {
        HStack(spacing: Theme.Spacing.m) {
            if message.versionCount > 1 { versionSwitcher }
            AIBrandMark(engine: engine, size: size)
            Text(verbatim: details).font(Theme.scaled(size * 0.8)).foregroundStyle(Theme.textMuted).lineLimit(1)
                .help(message.date.formatted(date: .complete, time: .shortened))
            AICopyButton(text: message.text, size: size * 0.85, label: false)
            if let quote {
                Button(action: quote) {
                    Image(systemName: "text.quote").font(Theme.scaled(size * 0.85)).foregroundStyle(Theme.textMuted)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(L("Alıntıla: seçtiğin kısmı (yoksa tüm cevabı) mesaj kutusuna koyar (⇧⌘')",
                        "Quote: puts what you selected (or the whole answer) in the message box (⇧⌘')"))
            }
            if let fork, !conversation.isRunning {
                Button(action: fork) {
                    Image(systemName: "arrow.triangle.branch").font(Theme.scaled(size * 0.85)).foregroundStyle(Theme.textMuted)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(L("Buradan yeni sohbet aç (bu noktaya kadarki konuşmayla)", "New chat from here (with the conversation so far)"))
            }
            if isLast && !conversation.isRunning {
                Menu {
                    Button(L("Yeniden yaz", "Write again"), systemImage: "arrow.clockwise") { conversation.regenerate() }
                    Section(L("Başka AI ile", "With another AI")) {
                        ForEach(AIEngine.order.filter { $0 != engine && AIEngines.shared.isAvailable($0) }) { other in
                            Button(other.title) {
                                conversation.use(other, model: other.chosenModel)
                                conversation.regenerate()
                            }
                        }
                    }
                    let models = AIEngines.shared.models(for: engine).filter { $0.id != conversation.model }
                    if !models.isEmpty {
                        Section(L("Başka modelle", "With another model")) {
                            ForEach(models) { option in
                                Button(option.title) {
                                    conversation.use(engine, model: option.id)
                                    conversation.regenerate()
                                }
                            }
                        }
                    }
                } label: {
                    Image(systemName: "arrow.clockwise").font(Theme.scaled(size * 0.85)).foregroundStyle(Theme.textMuted)
                } primaryAction: {
                    conversation.regenerate()
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .tint(Theme.textMuted)
                .fixedSize()
                .help(L("Yeniden yaz (basılı tut: başka AI ya da model)", "Write again (hold: another AI or model)"))
            }
            if message.stopped { Text(L("Durduruldu", "Stopped")).font(Theme.scaled(size * 0.8)).foregroundStyle(Theme.textMuted) }
        }
    }

    /// "‹ 2/3 ›": the other versions of this answer; the one shown continues the chat.
    private var versionSwitcher: some View {
        let index = message.versionIndex ?? 0
        let count = message.versionCount
        return HStack(spacing: Theme.Spacing.xs) {
            Button { conversation.showVersion(index - 1, of: message.id) } label: {
                Image(systemName: "chevron.left").contentShape(Rectangle())
            }
            .disabled(index == 0 || conversation.isRunning)
            .help(L("Önceki sürüm", "Previous version"))
            Text(verbatim: "\(index + 1)/\(count)").monospacedDigit()
            Button { conversation.showVersion(index + 1, of: message.id) } label: {
                Image(systemName: "chevron.right").contentShape(Rectangle())
            }
            .disabled(index >= count - 1 || conversation.isRunning)
            .help(L("Sonraki sürüm", "Next version"))
        }
        .buttonStyle(.plain)
        .font(Theme.scaled(size * 0.8))
        .foregroundStyle(Theme.textMuted)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L("Cevap sürümü \(index + 1) / \(count)", "Answer version \(index + 1) of \(count)"))
    }

    private var details: String {
        var parts = [AIEngines.shared.displayName(message.model ?? "", engine: engine)]
        parts.append(Calendar.current.isDateInToday(message.date) ? message.date.formatted(date: .omitted, time: .shortened)
                                                                  : message.date.formatted(.dateTime.day().month(.abbreviated).hour().minute()))
        if let duration = message.duration {
            parts.append(duration < 60 ? L("\(max(1, Int(duration.rounded()))) sn", "\(max(1, Int(duration.rounded())))s")
                                       : L("\(Int(duration / 60)) dk", "\(Int(duration / 60))m"))
        }
        return parts.joined(separator: " · ")
    }
}

/// "Thinking…" while it reasons, then "Thought process"; open it to read the reasoning.
struct ThinkingDisclosure: View {
    let message: AIMessage
    let engine: AIEngine
    let size: CGFloat
    @State private var open = false

    var body: some View {
        let live = message.streaming && message.text.isEmpty
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            Button { withAnimation(.easeOut(duration: 0.2)) { open.toggle() } } label: {
                HStack(spacing: Theme.Spacing.s) {
                    if live {
                        AIThinkingLabel(engine: engine, text: L("Düşünüyor…", "Thinking…"), size: size * 0.92)
                    } else {
                        Image(systemName: "brain.filled.head.profile").font(Theme.scaled(size * 0.85))
                        Text(L("Düşünce süreci", "Thought process")).font(Theme.scaled(size * 0.9))
                    }
                    Image(systemName: open ? "chevron.up" : "chevron.down").font(Theme.scaled(size * 0.7))
                }
                .foregroundStyle(Theme.textMuted)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if open || live {
                HStack(spacing: size * 0.7) {
                    Capsule().fill(Theme.hairline).frame(width: 2)
                    Text(verbatim: open ? message.thinking : String(message.thinking.suffix(240)))
                        .font(Theme.scaled(size * 0.88))
                        .foregroundStyle(Theme.textMuted)
                        .lineLimit(open ? nil : 3)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}
