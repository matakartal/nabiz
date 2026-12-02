// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import SwiftUI
import PDFKit
import UniformTypeIdentifiers

/// The message box, like the apps': files and long pastes become cards above the text, ↩ sends, ⌥↩ adds a line,
/// ↑ in an empty box edits your last message, esc stops. At the bottom: add (+), the AI and model, how hard it
/// thinks, and the send button in the AI's colours, which turns into stop while it writes. Frosted like the window.
struct AIComposer: View {
    @Bindable var state: AIChatState
    @FocusState private var focused: Bool
    @AppStorage("panelStyle") private var style = "material"

    var body: some View {
        let conversation = state.conversation
        let engine = conversation?.engine ?? state.engine
        let brand = engine.brand
        let running = conversation?.isRunning == true
        let shape = RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
        VStack(spacing: Theme.Spacing.s) {
            if let limit = AIChatStore.shared.liveLimits[engine], limit.status != .allowed,
               limit.status == .warning || (limit.resetsAt ?? .distantFuture) > Date() {
                LimitBanner(engine: engine, limit: limit, state: state)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
            VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                if let editing = state.editing, editing.chat == conversation?.id {
                    HStack(spacing: Theme.Spacing.s) {
                        Image(systemName: "pencil").font(Theme.small.weight(.semibold))
                        Text(L("Mesajını düzenliyorsun; gönderince bu noktadan devam eder",
                               "Editing your message; sending continues from here"))
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        Button(L("Vazgeç", "Cancel")) { withAnimation(.easeOut(duration: 0.15)) { state.cancelEdit() } }
                            .buttonStyle(TextButtonStyle(font: Theme.body.weight(.medium), color: Theme.accent))
                            .help("esc")
                    }
                    .font(Theme.body)
                    .foregroundStyle(Theme.textMuted)
                    .padding(.horizontal, 2)
                    .transition(.opacity)
                }
                if !state.attachments.isEmpty {
                    ScrollView(.horizontal) {
                        HStack(spacing: Theme.Spacing.s) {
                            ForEach(state.attachments) { attachment in
                                AttachmentCard(attachment: attachment) {
                                    withAnimation(.easeOut(duration: 0.15)) { state.attachments.removeAll { $0.id == attachment.id } }
                                    // Never a picture a message of this chat still shows.
                                    if let image = attachment.image, state.editing == nil, state.conversation?.uses(image: image) != true {
                                        AIImages.remove([image])
                                    }
                                }
                            }
                        }
                        .padding(.top, 6)
                        .padding(.trailing, 6)
                    }
                    .scrollIndicators(.never)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
                if let conversation, let waiting = state.queued[conversation.id], !waiting.isEmpty {
                    QueuedList(items: waiting, state: state, running: running)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
                let suggestion = conversation.flatMap { state.suggestions[$0.id] }
                TextField(running ? L("\(engine.shortName) yazıyor… ↩ sıraya ekler", "\(engine.shortName) is writing… ↩ queues it")
                          : suggestion.map { "\($0.count > 90 ? $0.prefix(88) + "…" : $0)   ⇥" } ?? L("\(engine.shortName)'a yaz…", "Message \(engine.shortName)…"),
                          text: $state.draft, axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(Theme.scaled(Theme.chatText))
                    .lineLimit(1...12)
                    .lineSpacing(3)
                    .tint(brand.multicolor ? brand.colors[1] : brand.tint)
                    .focused($focused)
                    .onSubmit { state.send() }
                    .onExitCommand { state.escape() }
                    .onKeyPress(.tab) {
                        // Tab takes the suggestion into the box, to send as it is or change.
                        guard state.draft.isEmpty, let conversation, let next = state.suggestions[conversation.id] else { return .ignored }
                        state.draft = next
                        state.suggestions[conversation.id] = nil
                        return .handled
                    }
                    .onKeyPress(.upArrow) {
                        guard state.draft.isEmpty, let conversation, let last = conversation.lastQuestion, !conversation.isRunning else { return .ignored }
                        state.edit(last)
                        return .handled
                    }
                    .onChange(of: state.draft) { old, new in takeLongPaste(old, new) }
                    .padding(.horizontal, 2)
                    .padding(.top, 2)
                HStack(spacing: Theme.Spacing.s) {
                    AddMenu(state: state)
                    AIModelMenu(engine: Binding(get: { conversation?.engine ?? state.engine }, set: { engine in
                        let model = engine.chosenModel
                        if let conversation { conversation.use(engine, model: model) } else { state.engine = engine; state.model = model }
                    }), model: Binding(get: { conversation?.model ?? state.model }, set: { model in
                        if let conversation { conversation.use(conversation.engine, model: model) } else { state.model = model }
                    }), pill: true)
                    NabizDataToggle(engine: engine)
                    if let conversation, let usage = conversation.usage, usage.fraction != nil {
                        ContextMeter(usage: usage, engine: engine, conversation: conversation)
                    }
                    Spacer(minLength: 0)
                    if state.draft.count > 1_000 {
                        Text(verbatim: state.draft.count.formatted()).font(Theme.small).monospacedDigit().foregroundStyle(Theme.textMuted)
                    }
                    AISendButton(engine: engine, running: running && !state.canSend, enabled: state.canSend) {
                        // While it writes: the stop button, or ↑ to queue what you've typed.
                        if running && !state.canSend { conversation?.stop() } else { state.send() }
                    }
                }
            }
            .padding(Theme.Spacing.m)
            .background {
                if style == "opaque" { shape.fill(Theme.surfaceRaised) } else { shape.fill(.regularMaterial) }
            }
            .overlay {
                if focused && !running {
                    // The AI's own colours: Apple's and Gemini's gradient, Claude's coral, Codex's blue.
                    shape.strokeBorder(brand.multicolor ? AnyShapeStyle(brand.ring) : AnyShapeStyle(brand.tint), lineWidth: 1.2)
                        .opacity(brand.multicolor ? 0.75 : 0.5)
                } else {
                    shape.strokeBorder(Theme.hairline)
                }
            }
            .overlay { AIGlow(engine: engine, active: running, cornerRadius: Theme.radius) }
            .animation(.easeOut(duration: 0.18), value: focused)
            .animation(.easeOut(duration: 0.18), value: state.attachments)
            .contentShape(Rectangle())
            .onTapGesture { focused = true }
            Text(footnote(engine))
                .font(Theme.small)
                .foregroundStyle(Theme.textMuted.opacity(0.8))
                .lineLimit(1)
        }
        .onAppear { focused = true }
        .onChange(of: state.focusComposer) { _, _ in focused = true }
    }

    private func footnote(_ engine: AIEngine) -> String {
        let keys = L("↩ gönder · ⌥↩ yeni satır · ↑ son mesajı düzenle", "↩ send · ⌥↩ new line · ↑ edit last message")
        let note = engine == .onDevice ? L("Cihaz içi: metin bu Mac'ten çıkmaz", "On-device: text never leaves this Mac")
                                       : L("AI hata yapabilir; önemli bilgileri kontrol et", "AI can make mistakes; check what matters")
        return keys + "   ·   " + note
    }

    /// A long paste becomes a card, like the apps do, so the box stays readable.
    private func takeLongPaste(_ old: String, _ new: String) {
        guard new.count - old.count > 1_500,
              let pasted = Self.longPaste(old: old, new: new, copied: NSPasteboard.general.string(forType: .string)) else { return }
        state.attachments.append(AIAttachment(name: L("Yapıştırılan metin", "Pasted text"), text: pasted, symbol: "doc.on.clipboard"))
        state.draft = old
    }

    /// The long text a change put in the box, when it was pasted: what came in is what's on the clipboard. The box
    /// also fills from elsewhere (a long message taken back to edit, a chat's unsent words when you go back to it, a
    /// quote), and that stays as text to change.
    static func longPaste(old: String, new: String, copied: String?) -> String? {
        guard new.count - old.count > 1_500, let copied else { return nil }
        let prefix = zip(old, new).prefix { $0 == $1 }.count
        let suffix = zip(old.reversed(), new.reversed()).prefix { $0 == $1 }.count
        let start = new.index(new.startIndex, offsetBy: prefix)
        let end = new.index(new.endIndex, offsetBy: -min(suffix, new.count - prefix))
        guard start < end else { return nil }
        let pasted = String(new[start..<end])
        let lines = { (text: String) in text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n") }
        // Pasted over a selection, the edges it shares with what was there aren't counted (and a smart paste may add a
        // space around it): a part of the clipboard.
        return lines(copied).contains(lines(pasted).trimmingCharacters(in: .whitespacesAndNewlines)) ? pasted : nil
    }
}

/// An attached file or paste in the box: its name, size and a ×.
struct AttachmentCard: View {
    let attachment: AIAttachment
    let remove: () -> Void
    @State private var hovering = false

    var body: some View {
        HStack(spacing: Theme.Spacing.s) {
            if let image = attachment.image, let picture = NSImage(contentsOf: AIImages.url(image)) {
                Image(nsImage: picture)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 30, height: 30)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous))
            } else {
                Image(systemName: attachment.symbol)
                    .font(Theme.scaled(Theme.chatText - 1))
                    .foregroundStyle(Theme.textMuted)
                    .frame(width: 30, height: 30)
                    .background(Theme.track, in: RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous))
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: attachment.name).font(Theme.small.weight(.medium)).foregroundStyle(Theme.text).lineLimit(1)
                Text(attachment.image != nil ? L("Görsel", "Image")
                     : L("\(attachment.text.split(whereSeparator: \.isNewline).count) satır", "\(attachment.text.split(whereSeparator: \.isNewline).count) lines"))
                    .font(Theme.small).foregroundStyle(Theme.textMuted)
            }
            .frame(maxWidth: 160, alignment: .leading)
        }
        .padding(Theme.Spacing.xs + 2)
        .padding(.trailing, Theme.Spacing.s)
        .background(Theme.field.opacity(0.6), in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).strokeBorder(Theme.hairline) }
        .overlay(alignment: .topTrailing) {
            if hovering {
                Button(action: remove) {
                    Image(systemName: "xmark.circle.fill").font(Theme.scaled(Theme.chatText - 1)).foregroundStyle(Theme.textMuted)
                        .background(Circle().fill(Theme.surfaceRaised))
                }
                .buttonStyle(.plain)
                .offset(x: 5, y: -5)
                .help(L("Kaldır", "Remove"))
            }
        }
        .onHover { hovering = $0 }
        .help(attachment.image != nil ? attachment.name : String(attachment.text.prefix(300)))
    }
}

/// Where a long chat was summarized: from here on the AI gets the summary instead of the messages above.
struct SummaryDivider: View {
    let summary: String
    let size: CGFloat
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            HStack(spacing: Theme.Spacing.s) {
                Rectangle().fill(Theme.hairline).frame(height: 1)
                Button { withAnimation(.easeOut(duration: 0.2)) { open.toggle() } } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "rectangle.compress.vertical")
                        Text(L("Buraya kadarı özetlendi", "Summarized up to here"))
                        Image(systemName: open ? "chevron.up" : "chevron.down").font(Theme.scaled(size * 0.6))
                    }
                    .font(Theme.scaled(size * 0.78))
                    .foregroundStyle(Theme.textMuted)
                    .fixedSize()
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(L("AI bundan sonra yukarıdaki mesajlar yerine bu özeti görür", "From here the AI sees this summary instead of the messages above"))
                Rectangle().fill(Theme.hairline).frame(height: 1)
            }
            if open {
                MarkdownView(text: summary, size: size * 0.88, tint: Theme.accent)
                    .padding(size * 0.8)
                    .background(Theme.track, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
                    .transition(.opacity)
            }
        }
    }
}

/// Questions on the side (⌥⌘S): sees the main chat, answers apart, never goes in it. "Add to chat" quotes an answer
/// into the main box.
struct SideChatPanel: View {
    @Bindable var state: AIChatState
    let width: CGFloat
    @FocusState private var focused: Bool

    var body: some View {
        let side = state.side
        let main = state.conversation
        let engine = side?.engine ?? main?.engine ?? .onDevice
        HStack(spacing: 0) {
            Rectangle().fill(Theme.hairline).frame(width: 1)
            VStack(spacing: 0) {
                HStack(spacing: Theme.Spacing.s) {
                    Image(systemName: "bubble.left.and.text.bubble.right").foregroundStyle(Theme.textMuted)
                    Text(L("Yan sohbet", "Side chat")).font(Theme.bodyStrong)
                    Spacer(minLength: 0)
                    if side != nil {
                        RowButton(symbol: "arrow.counterclockwise", help: L("Baştan başla", "Start over")) { state.resetSide() }
                    }
                    RowButton(symbol: "xmark", help: L("Kapat (⌥⌘S)", "Close (⌥⌘S)")) { state.toggleSide() }
                }
                .padding(.horizontal, Theme.Spacing.m)
                .frame(height: 40)
                Rectangle().fill(Theme.hairline).frame(height: 1)
                if let side, !side.messages.isEmpty {
                    AITranscriptView(conversation: side, compact: true)
                    if let answer = side.lastAnswer, !answer.text.isEmpty, !side.isRunning {
                        Button {
                            state.quote(answer.text)
                        } label: {
                            Label(L("Ana sohbete ekle", "Add to the main chat"), systemImage: "arrow.uturn.left")
                        }
                        .buttonStyle(TextButtonStyle(font: Theme.body.weight(.medium), color: Theme.accent))
                        .help(L("Son cevabı ana sohbetin mesaj kutusuna alıntılar", "Quotes the last answer into the main chat's box"))
                        .padding(.vertical, Theme.Spacing.xs)
                    }
                } else {
                    VStack(spacing: Theme.Spacing.s) {
                        Spacer()
                        Image(systemName: "bubble.left.and.text.bubble.right").font(Theme.scaled(Theme.chatText * 1.73)).foregroundStyle(Theme.textMuted.opacity(0.6))
                        Text(L("Ana sohbeti bozmadan bir şey sor: bir terimi açıklat, bir cevabı kontrol ettir, başka bir yol iste. Yan sohbet ana sohbeti görür ama ona eklenmez.",
                               "Ask something without derailing the main chat: explain a term, check an answer, try another way. The side chat sees the main chat but isn't added to it."))
                            .font(Theme.small).foregroundStyle(Theme.textMuted).multilineTextAlignment(.center)
                            .padding(.horizontal, Theme.Spacing.l)
                        Spacer()
                    }
                }
                HStack(alignment: .bottom, spacing: Theme.Spacing.s) {
                    TextField(L("Yan soru…", "Side question…"), text: $state.sideDraft, axis: .vertical)
                        .textFieldStyle(.plain)
                        .font(Theme.body)
                        .lineLimit(1...6)
                        .focused($focused)
                        .onSubmit { state.sendSide() }
                        .onExitCommand { if side?.isRunning == true { side?.stop() } else { state.toggleSide() } }
                    AISendButton(engine: engine, running: side?.isRunning == true,
                                 enabled: !state.sideDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) {
                        if side?.isRunning == true { side?.stop() } else { state.sendSide() }
                    }
                }
                .padding(Theme.Spacing.s + 2)
                .background(Theme.field.opacity(0.7), in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).strokeBorder(Theme.hairline) }
                .padding(Theme.Spacing.s)
            }
            .frame(width: width)
        }
        .onAppear { focused = true }
    }
}

/// Text you selected in the chat, read from the view holding it; or, failing that, copied and the clipboard put back.
@MainActor
enum TranscriptSelection {
    static func read() -> String? {
        guard let window = NSApp.keyWindow else { return nil }
        if let view = window.firstResponder as? NSTextView {
            // The message box: its selection isn't a quote.
            if view.isFieldEditor { return nil }
            let range = view.selectedRange()
            return range.length > 0 ? (view.string as NSString).substring(with: range) : nil
        }
        let pasteboard = NSPasteboard.general
        let saved = (pasteboard.pasteboardItems ?? []).map { item -> NSPasteboardItem in
            let copy = NSPasteboardItem()
            for type in item.types { if let data = item.data(forType: type) { copy.setData(data, forType: type) } }
            return copy
        }
        let before = pasteboard.changeCount
        guard NSApp.sendAction(#selector(NSText.copy(_:)), to: nil, from: nil), pasteboard.changeCount != before,
              let text = pasteboard.string(forType: .string) else { return nil }
        // Put back what was there, marked as a scratch copy so clipboard histories (Nabız's too) skip it.
        pasteboard.clearContents()
        if let first = saved.first { first.setData(Data(), forType: NSPasteboard.PasteboardType("org.nspasteboard.TransientType")) }
        pasteboard.writeObjects(saved)
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// Messages waiting for the answer being written; each goes out in turn. Send now stops the answer for it.
struct QueuedList: View {
    let items: [AIChatState.Queued]
    let state: AIChatState
    let running: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(items) { item in
                HStack(spacing: Theme.Spacing.s) {
                    Image(systemName: "clock").font(Theme.small).foregroundStyle(Theme.textMuted).frame(width: 16)
                    Text(verbatim: item.text.isEmpty ? (item.attachmentName ?? L("Ek", "Attachment")) : item.text)
                        .font(Theme.body).foregroundStyle(Theme.text).lineLimit(1).truncationMode(.tail)
                    Spacer(minLength: Theme.Spacing.s)
                    Button(L("Şimdi gönder", "Send now")) { state.sendNow(item) }
                        .buttonStyle(TextButtonStyle(font: Theme.small.weight(.medium), color: Theme.accent))
                        .help(running ? L("Yazılan cevabı durdurup bunu gönderir", "Stops the answer being written and sends this")
                                      : L("Bunu şimdi gönderir", "Sends this now"))
                    RowButton(symbol: "pencil", help: L("Düzenle", "Edit")) { state.editQueued(item) }
                    RowButton(symbol: "xmark", help: L("Sıradan çıkar", "Remove")) { state.removeQueued(item) }
                }
                .frame(height: 26)
            }
            if !running {
                // After a stop or an error the queue waits for you.
                Button(L("Sıradakileri gönder", "Send the queued messages")) {
                    if let id = state.conversation?.id { state.sendQueued(in: id) }
                }
                .buttonStyle(TextButtonStyle(font: Theme.small.weight(.medium), color: Theme.accent))
                .padding(.leading, 24)
            }
        }
        .padding(.horizontal, 2)
    }
}

/// How full the chat is for the model: a small ring; click for the numbers.
struct ContextMeter: View {
    let usage: AIUsage
    let engine: AIEngine
    let conversation: AIConversation
    @State private var open = false

    var body: some View {
        let fraction = usage.fraction ?? 0
        let color: Color = fraction >= 0.9 ? Theme.danger : fraction >= 0.8 ? Theme.warning.fill : Theme.textMuted
        Button { open.toggle() } label: {
            ZStack {
                Circle().stroke(Theme.hairline, lineWidth: 2.5)
                Circle().trim(from: 0, to: max(0.02, fraction))
                    .stroke(color, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .frame(width: 15, height: 15)
            .frame(width: 26, height: 26)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(L("Sohbetin %\(Int((fraction * 100).rounded()))'i dolu · bu sohbet \(conversation.spend.line) · bugün \(AIChatStore.shared.spentToday.line)",
                "Chat is \(Int((fraction * 100).rounded()))% full · this chat \(conversation.spend.line) · today \(AIChatStore.shared.spentToday.line)"))
        .popover(isPresented: $open, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                Text(L("Sohbetin boyutu", "Chat size")).font(Theme.bodyStrong)
                Text(verbatim: "\(Self.short(usage.tokens)) / \(Self.short(usage.window ?? 0)) token · %\(Int((fraction * 100).rounded()))")
                    .font(Theme.body).monospacedDigit()
                ProgressView(value: fraction).tint(color).frame(width: 220)
                if let cost = usage.cost, cost > 0 {
                    Text(L("Bu cevap API fiyatıyla yaklaşık \(cost.formatted(.currency(code: "USD"))); aboneliğinden düşer, ayrıca ödenmez.",
                           "This answer is about \(cost.formatted(.currency(code: "USD"))) at API prices; it comes out of your plan, not billed."))
                        .font(Theme.small).foregroundStyle(Theme.textMuted).fixedSize(horizontal: false, vertical: true)
                }
                SpendRow(title: L("Bu sohbet", "This chat"), spend: conversation.spend)
                SpendRow(title: L("Bugün, tüm sohbetler", "Today, all chats"), spend: AIChatStore.shared.spentToday)
                Text(fraction >= 0.8
                     ? L("Doluyor: yeni bir sohbet açmak ya da \"Buradan yeni sohbet\" ile dallanmak daha iyi cevap verir.",
                         "Filling up: a new chat, or branching with \"New chat from here\", will answer better.")
                     : L("Uzun sohbetler her mesajda daha çok limit harcar.", "Long chats use more of your limit with every message."))
                    .font(Theme.small).foregroundStyle(Theme.textMuted).fixedSize(horizontal: false, vertical: true)
                if conversation.promptMessages.count >= 2 {
                    Button {
                        open = false
                        Task { await conversation.compact() }
                    } label: {
                        Label(L("Özetle ve sürdür", "Summarize and continue"), systemImage: "rectangle.compress.vertical")
                    }
                    .disabled(conversation.isRunning || conversation.compacting)
                    .help(L("AI şimdiye kadarkini özetler; sonraki mesajlarda tüm sohbet yerine bu özet gider. Mesajlar ekranda kalır.",
                            "The AI summarizes everything so far; from then on the summary goes instead of the whole chat. Messages stay on screen."))
                }
            }
            .padding(Theme.Spacing.m)
            .frame(width: 250, alignment: .leading)
        }
    }

    static func short(_ tokens: Int) -> String {
        tokens >= 1_000_000 ? String(format: "%.1fM", Double(tokens) / 1_000_000).replacingOccurrences(of: ".0M", with: "M")
            : tokens >= 1_000 ? "\(Int((Double(tokens) / 1_000).rounded()))K" : "\(tokens)"
    }
}

/// One line of totals in the meter's popover: what it covers, then tokens and the API-price worth.
struct SpendRow: View {
    let title: String
    let spend: AISpend

    var body: some View {
        HStack(spacing: Theme.Spacing.s) {
            Text(title).font(Theme.small).foregroundStyle(Theme.textMuted)
            Spacer(minLength: Theme.Spacing.s)
            Text(verbatim: spend.line).font(Theme.small).monospacedDigit().foregroundStyle(Theme.text)
        }
        .lineLimit(1)
        .help(spend.priced > 0
              ? L("\(spend.answers) cevap; tutar API fiyatıyla, aboneliğinden düşer, ayrıca ödenmez.",
                  "\(spend.answers) answers; the amount is at API prices, it comes out of your plan, not billed.")
              : L("\(spend.answers) cevap", "\(spend.answers) answers"))
    }
}

/// Over the box when the AI says your plan's limit is close or used up: when it frees up, and another AI to ask meanwhile.
struct LimitBanner: View {
    let engine: AIEngine
    let limit: AILiveLimit
    let state: AIChatState

    var body: some View {
        let blocked = limit.status == .rejected
        HStack(spacing: Theme.Spacing.s) {
            Image(systemName: blocked ? "hourglass" : "gauge.with.dots.needle.67percent")
                .foregroundStyle(blocked ? Theme.danger : Theme.warning.fill)
            Text(verbatim: text(blocked)).font(Theme.body).foregroundStyle(Theme.text).lineLimit(2) // nabiz-ui: ignore a notice over the message box, not a panel row
            Spacer(minLength: Theme.Spacing.s)
            let others = AIEngine.order.filter { $0 != engine && AIEngines.shared.isAvailable($0) }
            if blocked && !others.isEmpty {
                Menu(L("Başka AI ile", "Use another AI")) {
                    ForEach(others) { other in
                        Button(other.title) {
                            if let conversation = state.conversation { conversation.use(other, model: other.chosenModel) }
                            else { state.engine = other; state.model = other.chosenModel }
                        }
                    }
                }
                .menuStyle(.borderlessButton)
                .tint(Theme.accent)
                .fixedSize()
            }
        }
        .padding(.horizontal, Theme.Spacing.m)
        .padding(.vertical, Theme.Spacing.s)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).strokeBorder(Theme.hairline) }
    }

    private func text(_ blocked: Bool) -> String {
        let reset = limit.resetsAt.map { date in
            Calendar.current.isDateInToday(date) ? date.formatted(date: .omitted, time: .shortened)
                : date.formatted(.dateTime.weekday(.abbreviated).hour().minute())
        }
        if blocked {
            return L("\(engine.shortName) \(limit.label.lowercased()) doldu", "\(engine.shortName) \(limit.label.lowercased()) used up")
                + (reset.map { L(" · \($0)'de yenilenir", " · resets \($0)") } ?? "")
        }
        let used = limit.used.map { L(" (%\(Int(($0 * 100).rounded())) kullanıldı)", " (\(Int(($0 * 100).rounded()))% used)") } ?? ""
        return L("\(engine.shortName) \(limit.label.lowercased()) dolmak üzere", "\(engine.shortName) \(limit.label.lowercased()) almost used") + used
            + (reset.map { L(" · \($0)'de yenilenir", " · resets \($0)") } ?? "")
    }
}

/// Whether the AI may read what you keep in Nabız, on or off in one click beside the model. Off, it answers like
/// anywhere else; on, it looks (and only reads) when a question is about your own things. Claude and Codex can be held to
/// reading alone, so only they get it; with another AI it says so.
struct NabizDataToggle: View {
    let engine: AIEngine
    @AppStorage(Prefs.aiReadsMac) private var on = false
    @State private var hovering = false

    var body: some View {
        let can = engine.readsMac
        let lit = on && can
        Button { on.toggle() } label: {
            HStack(spacing: Theme.Spacing.xs) {
                Image(systemName: lit ? "tray.full.fill" : "tray.full")
                Text(L("Nabız", "Nabız"))
            }
            .font(Theme.small.weight(.medium))
            .foregroundStyle(lit ? Theme.accent : Theme.textMuted)
            .padding(.horizontal, Theme.Spacing.m - 2)
            .frame(height: 28)
            .background(lit ? Theme.accent.opacity(0.15) : hovering ? Theme.hover : Theme.track, in: Capsule())
            .overlay { Capsule().strokeBorder(lit ? Theme.accent.opacity(0.5) : Theme.hairline) }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!can)
        .opacity(can ? 1 : 0.5)
        .onHover { hovering = $0 }
        .help(!can ? L("Nabız'daki bilgilerini yalnız Claude ve Codex okuyabilir", "Only Claude and Codex can read your Nabız data")
              : lit ? L("Nabız'daki bilgilerin açık: şirketlerin, notların, takvimin ve diğerleri; sorduğunda bakar, yalnızca okur. Kapatmak için tıkla.",
                        "Your Nabız data is on: companies, notes, calendar and the rest; it looks when you ask, and only reads. Click to turn off.")
              : L("Nabız'daki bilgilerin kapalı: genel bir AI gibi cevap verir. Açmak için tıkla.",
                  "Your Nabız data is off: it answers like any AI. Click to turn on."))
        .accessibilityLabel(L("Nabız'daki bilgilerim", "My Nabız data"))
        .accessibilityValue(lit ? L("Açık", "On") : L("Kapalı", "Off"))
    }
}

/// "+": web search, a text file, or what you copied.
struct AddMenu: View {
    let state: AIChatState
    @AppStorage(Prefs.aiWebSearch) private var web = true

    var body: some View {
        let engine = state.conversation?.engine ?? state.engine
        Menu {
            if engine.searchesWeb {
                Toggle(isOn: $web) { Label(L("Web araması", "Web search"), systemImage: "globe") }
                Divider()
            }
            Button(L("Dosya ekle…", "Add a file…"), systemImage: "doc.badge.plus") { pickFile() }
            Button(L("Ekran görüntüsü ekle", "Add a screenshot"), systemImage: "camera.viewfinder") { screenshot() }
            Button(L("Arkadaki pencereyi ekle", "Add the window behind"), systemImage: "macwindow") { state.attachWindowBehind() }
            if NSPasteboard.general.availableType(from: [.fileURL]) == nil,
               NSPasteboard.general.canReadObject(forClasses: [NSImage.self], options: nil) {
                Button(L("Panodaki görseli ekle", "Add the copied image"), systemImage: "photo.on.rectangle") {
                    state.attach(image: NSImage(pasteboard: .general), name: L("Kopyalanan görsel", "Copied image"))
                    state.focusComposer += 1
                }
            }
            if let copied = NSPasteboard.general.string(forType: .string), !copied.isEmpty, !SecretText.looksSecret(copied) {
                Button(L("Panodakini ekle", "Add what I copied"), systemImage: "doc.on.clipboard") {
                    state.attach(text: copied, name: L("Kopyalanan metin", "Copied text"), symbol: "doc.on.clipboard")
                    state.focusComposer += 1
                }
            }
        } label: {
            Image(systemName: "plus")
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .tint(Theme.text)
        .fixedSize()
        .frame(width: 28, height: 28)
        .background(Theme.track, in: Circle())
        .overlay { Circle().strokeBorder(Theme.hairline) }
        .help(L("Dosya ya da metin ekle (bırakabilirsin de)", "Add a file or text (or drop one here)"))
    }

    /// Like ⌘⇧4: pick an area or a window (space), and it's attached.
    private func screenshot() {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("nabiz-ai-\(UUID().uuidString).png")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        process.arguments = ["-i", "-x", file.path]
        process.terminationHandler = { _ in
            Task { @MainActor in
                defer { try? FileManager.default.removeItem(at: file) }
                guard FileManager.default.fileExists(atPath: file.path) else { return }
                state.attach(image: NSImage(contentsOf: file), name: L("Ekran görüntüsü", "Screenshot"))
                NSApp.activate(ignoringOtherApps: true)
                state.focusComposer += 1
            }
        }
        try? process.run()
    }

    private func pickFile() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.text, .plainText, .sourceCode, .json, .xml, .commaSeparatedText, .html, .yaml, .pdf, .image]
        guard panel.runModal() == .OK else { return }
        panel.urls.forEach(state.attach(file:))
        state.focusComposer += 1
    }
}

/// How hard the AI thinks, as each provider offers it: Claude's Low…Max (Medium recommended, Max uses far more),
/// Codex's levels for the chosen model, Grok's Low…Extra. Hidden for AIs without the choice. A pill in the message
/// box, a submenu inside the model menu.
struct AIEffortMenu: View {
    let engine: AIEngine
    let model: String
    var pill = true
    @AppStorage private var chosen: String
    private let engines = AIEngines.shared

    init(engine: AIEngine, model: String, pill: Bool = true) {
        self.engine = engine
        self.model = model
        self.pill = pill
        _chosen = AppStorage(wrappedValue: "", "ai.effort.\(engine.rawValue)")
    }

    var body: some View {
        let levels = engines.efforts(for: engine, model: model)
        if !levels.isEmpty {
            let current = levels.contains { $0.id == chosen } ? chosen : (levels.first(where: \.recommended)?.id ?? "")
            let title = levels.first { $0.id == current }?.title ?? L("Otomatik", "Auto")
            Menu {
                Section(L("Yüksek seviye daha kapsamlı cevap verir ama daha uzun sürer ve limitini daha hızlı harcar.",
                          "Higher effort means more thorough answers, but takes longer and uses your limits faster.")) {
                    if !levels.contains(where: \.recommended) {
                        Toggle(L("Otomatik (\(engine.title) seçer)", "Auto (\(engine.title) decides)"), isOn: Binding(
                            get: { current.isEmpty }, set: { _ in chosen = "" }))
                    }
                    ForEach(levels) { level in
                        Toggle(isOn: Binding(get: { level.id == current }, set: { _ in chosen = level.id })) {
                            Text(verbatim: label(level))
                        }
                    }
                }
            } label: {
                if pill {
                    Label(title, systemImage: "brain.filled.head.profile")
                } else {
                    Text(L("Düşünme · \(title)", "Effort · \(title)"))
                }
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(pill ? .visible : .hidden)
            .tint(pill ? Theme.text : Theme.textMuted)
            .fixedSize()
            .font(Theme.small.weight(.medium))
            .padding(.horizontal, pill ? 10 : 0)
            .frame(height: pill ? 28 : nil)
            .background(pill ? Theme.track : .clear, in: Capsule())
            .overlay { if pill { Capsule().strokeBorder(Theme.hairline) } }
            .help(L("Düşünme seviyesi", "Thinking effort"))
        }
    }

    private func label(_ level: AIEffortLevel) -> String {
        var text = level.title
        if level.recommended { text += L(" · önerilen", " · recommended") }
        if let warning = level.warning { text += " · ⚠︎ " + warning }
        return text
    }
}

/// Send (an arrow on the AI's colours) or stop (a square with a turning ring) while it writes.
struct AISendButton: View {
    let engine: AIEngine
    let running: Bool
    let enabled: Bool
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let brand = engine.brand
        let lit = running || enabled
        Button(action: action) {
            ZStack {
                Circle().fill(lit ? AnyShapeStyle(brand.gradient) : AnyShapeStyle(Theme.field))
                Image(systemName: running ? "stop.fill" : "arrow.up")
                    .font(Theme.scaled(running ? Theme.chatText * 0.67 : Theme.chatText - 1, weight: .bold))
                    // Grok's black-and-white needs the opposite colour for its arrow.
                    .foregroundStyle(lit ? (engine == .grok ? Theme.surface : .white) : Theme.textMuted)
                if running && !reduceMotion {
                    TimelineView(.animation) { context in
                        Circle().trim(from: 0, to: 0.28)
                            .stroke(brand.multicolor ? AnyShapeStyle(brand.ring) : AnyShapeStyle(brand.tint),
                                    style: StrokeStyle(lineWidth: 2, lineCap: .round))
                            .rotationEffect(.degrees(context.date.timeIntervalSinceReferenceDate * 360))
                            .padding(-4)
                    }
                }
            }
            .frame(width: 30, height: 30)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!lit)
        .help(running ? L("Durdur (esc)", "Stop (esc)") : L("Gönder (↩)", "Send (↩)"))
        .animation(.easeOut(duration: 0.15), value: running)
        .animation(.easeOut(duration: 0.15), value: enabled)
    }
}

/// Which AI and which model: one menu, like the apps' model picker, with how hard it thinks as a submenu. The
/// provider's own default comes first and says which model it is.
struct AIModelMenu: View {
    @Binding var engine: AIEngine
    @Binding var model: String
    /// A capsule like the apps' model button; plain text in the launcher footer.
    var pill = false
    private let engines = AIEngines.shared

    var body: some View {
        HStack(spacing: 6) {
            AIBrandMark(engine: engine, size: 15)
            Menu {
                Section("AI") {
                    ForEach(AIEngine.order) { option in
                        Toggle(option.title + (engines.problem(option).map { " — \($0)" } ?? ""), isOn: Binding(
                            get: { option == engine }, set: { _ in engine = option }))
                            .disabled(!engines.isAvailable(option))
                    }
                }
                let models = engines.models(for: engine)
                if models.count > 1 {
                    Section(L("Model", "Model")) {
                        ForEach(models) { option in
                            Toggle(option.title, isOn: Binding(get: { option.id == model }, set: { _ in
                                model = option.id
                                engine.setChosenModel(option.id)
                            }))
                        }
                    }
                }
                if !engines.efforts(for: engine, model: model).isEmpty {
                    Divider()
                    AIEffortMenu(engine: engine, model: model, pill: false).id(engine)
                }
                if let provider = AIProvider(rawValue: engine.rawValue),
                   let status = AILimitsStore.shared.statuses.first(where: { $0.provider == provider }), !status.limits.isEmpty {
                    Section(status.plan.map { "\(engine.shortName) \($0)" } ?? L("\(engine.shortName) limitleri", "\(engine.shortName) limits")) {
                        ForEach(status.limits) { limit in
                            Text(verbatim: L("\(limit.label): %\(Int((limit.used * 100).rounded())) kullanıldı", "\(limit.label): \(Int((limit.used * 100).rounded()))% used")
                                 + (limit.resetsAt.map { L(" · \(Format.countdown(until: $0)) sonra yenilenir", " · resets in \(Format.countdown(until: $0))") } ?? ""))
                        }
                    }
                }
                Divider()
                Button(L("AI ayarları…", "AI settings…")) { SettingsWindow.show(.ai) }
            } label: {
                Text(verbatim: label)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.visible)
            .tint(pill ? Theme.text : Theme.textMuted)
            .fixedSize()
        }
        .font(pill ? Theme.small.weight(.medium) : Theme.small)
        .foregroundStyle(pill ? Theme.text : Theme.textMuted)
        .padding(.horizontal, pill ? 10 : 0)
        .frame(height: pill ? 28 : nil)
        .background(pill ? Theme.track : .clear, in: Capsule())
        .overlay { if pill { Capsule().strokeBorder(Theme.hairline) } }
        .onAppear {
            engines.refreshIfNeeded()
            AILimitsStore.shared.refreshIfNeeded(maxAge: 600)
        }
    }

    /// "Claude · Opus 5.5 · Medium", like Claude's own model button; how hard it thinks is picked inside.
    private var label: String {
        _ = engines.seenVersion
        if engine == .onDevice { return engine.shortName }
        var parts = [engine.shortName]
        let name = engines.displayName(model, engine: engine)
        if name != engine.title { parts.append(name) }
        let effort = engines.effectiveEffort(for: engine, model: model)
        if let level = engines.efforts(for: engine, model: model).first(where: { $0.id == effort }) { parts.append(level.title) }
        return parts.joined(separator: " · ")
    }
}
