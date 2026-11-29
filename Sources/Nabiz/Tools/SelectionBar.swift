// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import Carbon.HIToolbox
import SwiftUI

/// A small bar over text selected with the mouse in any app: open it when it's a link, copy, search the web, the answer
/// when it's a sum, translate or ask AI, and change its case in place. Off by default; needs Accessibility. The text is
/// read through Accessibility only after a drag or a double click, and kept only while the bar is up. Password fields,
/// password managers and the apps the clipboard skips never show it.
@MainActor
final class SelectionBar {
    static let shared = SelectionBar()

    private var monitor: Any?
    private var dismissMonitor: Any?
    private var appObserver: NSObjectProtocol?
    private var panel: BarPanel?
    private var downAt = NSPoint.zero
    private var pending: Task<Void, Never>?
    /// The selected text while the bar is up.
    private(set) var text = ""

    func update() {
        let on = Prefs.bool(Prefs.selectionBar) && AXIsProcessTrusted()
        if on && monitor == nil { start() } else if !on && monitor != nil { stop() }
    }

    private func start() {
        monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .leftMouseUp]) { event in
            let type = event.type, clicks = event.clickCount, location = NSEvent.mouseLocation
            MainActor.assumeIsolated { SelectionBar.shared.mouse(type, at: location, clicks: clicks) }
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        hide()
    }

    private func mouse(_ type: NSEvent.EventType, at point: NSPoint, clicks: Int) {
        pending?.cancel()
        if type == .leftMouseDown {
            downAt = point
            hide()
            return
        }
        // A plain click only moves the cursor; a drag or a double or triple click selects.
        guard hypot(point.x - downAt.x, point.y - downAt.y) > 8 || clicks >= 2 else { return }
        pending = Task { [weak self] in
            // Let the app finish selecting first.
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            self?.showIfSelected(near: point)
        }
    }

    private func showIfSelected(near point: NSPoint) {
        guard let app = NSWorkspace.shared.frontmostApplication, app.processIdentifier != ProcessInfo.processInfo.processIdentifier,
              !IsSecureEventInputEnabled(), !SnippetExpander.frontIsExcluded(),
              let text = Self.selection(pid: app.processIdentifier, under: point) else { return }
        self.text = text
        show(at: point)
    }

    /// The selected text of the focused element, when that element is under the pointer (so dragging a window or a
    /// file while something else stays selected doesn't bring the bar up) and isn't a password field.
    private static func selection(pid: pid_t, under point: NSPoint) -> String? {
        let app = AXUIElementCreateApplication(pid)
        // A hung app gets a fifth of a second, not the six-second default.
        AXUIElementSetMessagingTimeout(app, 0.2)
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else { return nil }
        let element = unsafeDowncast(focused, to: AXUIElement.self)
        AXUIElementSetMessagingTimeout(element, 0.2)
        var subrole: CFTypeRef?
        AXUIElementCopyAttributeValue(element, kAXSubroleAttribute as CFString, &subrole)
        guard subrole as? String != kAXSecureTextFieldSubrole as String else { return nil }
        if let frame = WindowMover.frame(of: element) {
            let pointer = WindowMover.flip(CGRect(origin: point, size: .zero)).origin
            guard frame.insetBy(dx: -8, dy: -8).contains(pointer) else { return nil }
        }
        var selected: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXSelectedTextAttribute as CFString, &selected) == .success,
              let text = selected as? String, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return String(text.prefix(20_000))
    }

    // MARK: The bar

    private func show(at point: NSPoint) {
        let panel = panel ?? BarPanel()
        self.panel = panel
        panel.show(SelectionBarView(text: text, actions: SelectionActions.for(text)), near: point)
        guard dismissMonitor == nil else { return }
        // Typing, scrolling or a right click elsewhere means the selection is done with.
        dismissMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.keyDown, .scrollWheel, .rightMouseDown, .otherMouseDown]) { _ in
            MainActor.assumeIsolated { SelectionBar.shared.hide() }
        }
        appObserver = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification,
                                                                        object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { SelectionBar.shared.hide() }
        }
    }

    func hide() {
        panel?.orderOut(nil)
        text = ""
        if let dismissMonitor { NSEvent.removeMonitor(dismissMonitor) }
        dismissMonitor = nil
        if let appObserver { NSWorkspace.shared.notificationCenter.removeObserver(appObserver) }
        appObserver = nil
    }

    // MARK: Actions

    func run(_ action: SelectionActions.Action) {
        let text = self.text
        hide()
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch action {
        case .open(let url):
            NSWorkspace.shared.open(url)
        case .copy:
            copy(text)
        case .note:
            let source = Self.source()
            if Prefs.string(Prefs.notesApp) == "apple" {
                AppleNotes.create(NoteStore.clipping(trimmed, from: source, at: Date()))
            } else {
                let title = NoteStore.shared.clip(trimmed, from: source)
                Monitor.panelActions.flash(L("\(title) notuna eklendi", "Added to \(title)"))
            }
        case .answer(let result):
            copy(result.copy)
        case .search:
            if let url = LauncherStore.shared.webSearch?.url(for: trimmed) { NSWorkspace.shared.open(url) }
        case .translate:
            LauncherPanel.shared.show(.ai)
            LauncherPanel.shared.model.runAI(TranslateQuery.task(for: trimmed), on: trimmed)
        case .ask:
            // The launcher reads the selection again as it opens and offers what AI can do with it.
            LauncherPanel.shared.show(.ai)
        case .transform(let transform):
            guard let changed = transform.apply(text) else { return }
            if Paster.canPaste {
                // Pasted over the selection, which the app in front still has.
                Paster.paste(changed, delay: .milliseconds(60))
            } else {
                copy(changed)
            }
        }
    }

    /// Where the text came from: the app, and the page's address in a browser or the window's title elsewhere.
    private static func source() -> String? {
        guard let app = NSWorkspace.shared.frontmostApplication else { return nil }
        let name = app.localizedName ?? ""
        let element = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(element, 0.2)
        func value(_ of: AXUIElement, _ attribute: String) -> CFTypeRef? {
            var value: CFTypeRef?
            return AXUIElementCopyAttributeValue(of, attribute as CFString, &value) == .success ? value : nil
        }
        // A web page's address sits on the web area holding the selection, a few levels up.
        var current = value(element, kAXFocusedUIElementAttribute)
        for _ in 0..<12 {
            guard let node = current, CFGetTypeID(node) == AXUIElementGetTypeID() else { break }
            let axNode = unsafeDowncast(node, to: AXUIElement.self)
            if let url = value(axNode, kAXURLAttribute) as? URL, ["http", "https"].contains(url.scheme ?? "") {
                return [name, url.absoluteString].filter { !$0.isEmpty }.joined(separator: " · ")
            }
            current = value(axNode, kAXParentAttribute)
        }
        if let window = value(element, kAXFocusedWindowAttribute), CFGetTypeID(window) == AXUIElementGetTypeID(),
           let title = value(unsafeDowncast(window, to: AXUIElement.self), kAXTitleAttribute) as? String,
           !title.isEmpty, title != name {
            return [name, title].filter { !$0.isEmpty }.joined(separator: " · ")
        }
        return name.isEmpty ? nil : name
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        Monitor.panelActions.flash(L("Kopyalandı", "Copied"))
    }
}

/// What the bar offers for a piece of text. Kept apart from the bar so it can be tested.
@MainActor
enum SelectionActions {
    enum Action: Equatable {
        case open(URL), copy, note, answer(Calculator.Result), search, translate, ask, transform(TextTransform)
    }

    /// Case changes and tidying that make sense here; the rest stay in the launcher.
    static let transforms: [TextTransform] = [.upper, .lower, .capitalized, .trimmed, .oneLine, .json, .base64Decode, .urlDecode,
                                              .jwt, .unixDate, .camel, .snake, .kebab]

    static func `for`(_ text: String, aiOn: Bool = Prefs.bool(Prefs.aiAsk)) -> [Action] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var actions: [Action] = []
        if let url = link(trimmed) { actions.append(.open(url)) }
        actions += [.copy, .note]
        if let result = answer(trimmed) { actions.append(.answer(result)) }
        actions.append(.search)
        // Nothing that looks like a password goes to AI.
        if aiOn && !SecretText.looksSecret(trimmed) { actions += [.translate, .ask] }
        actions += transforms.filter { transform in transform.apply(text).map { $0 != text && !$0.isEmpty } ?? false }.map(Action.transform)
        return actions
    }

    /// The text is one web address or e-mail address, and nothing else.
    static func link(_ text: String) -> URL? {
        guard !text.isEmpty, !text.contains(where: \.isWhitespace), text.count < 2000,
              let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = detector.firstMatch(in: text, range: range), match.range == range, let url = match.url,
              ["http", "https", "mailto"].contains(url.scheme?.lowercased() ?? "") else { return nil }
        return url
    }

    /// A sum, a conversion or a date sum, worked out; not for a lone number, which would only repeat itself.
    static func answer(_ text: String) -> Calculator.Result? {
        guard text.count <= 120, !text.contains("\n"), Double(text.replacingOccurrences(of: ",", with: ".")) == nil,
              let result = Calculator.evaluate(text), result.copy != text else { return nil }
        return result
    }
}

extension SelectionActions.Action {
    var title: String {
        switch self {
        case .open(let url): url.scheme == "mailto" ? L("E-posta yaz", "Write an e-mail") : L("Bağlantıyı aç", "Open the link")
        case .copy: L("Kopyala", "Copy")
        case .note: L("Nota ekle", "Add to a note")
        case .answer(let result): L("Sonucu kopyala: \(result.copy)", "Copy the result: \(result.copy)")
        case .search: L("Web'de ara", "Search the web")
        case .translate: L("Çevir", "Translate")
        case .ask: L("AI'a sor", "Ask AI")
        case .transform(let transform): transform.title
        }
    }

    var symbol: String {
        switch self {
        case .open(let url): url.scheme == "mailto" ? "envelope" : "safari"
        case .copy: "doc.on.doc"
        case .note: "note.text.badge.plus"
        case .answer: "equal"
        case .search: "magnifyingglass"
        case .translate: "character.bubble"
        case .ask: "sparkles"
        case .transform: "textformat"
        }
    }
}

private struct SelectionBarView: View {
    let text: String
    let actions: [SelectionActions.Action]

    private var buttons: [SelectionActions.Action] {
        actions.filter { if case .transform = $0 { false } else { true } }
    }

    private var transforms: [TextTransform] {
        actions.compactMap { if case .transform(let transform) = $0 { transform } else { nil } }
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(buttons.enumerated()), id: \.offset) { _, action in
                if case .answer(let result) = action {
                    SelectionButton(title: action.title) { SelectionBar.shared.run(action) } label: {
                        Text(verbatim: "= \(result.text)").font(Theme.bodyStrong).monospacedDigit().lineLimit(1)
                            .padding(.horizontal, Theme.Spacing.s)
                    }
                } else {
                    SelectionButton(title: action.title) { SelectionBar.shared.run(action) } label: {
                        Image(systemName: action.symbol).font(Theme.body).frame(width: Theme.launcherRow)
                    }
                }
            }
            if !transforms.isEmpty {
                Menu {
                    ForEach(transforms) { transform in
                        Button(transform.title) { SelectionBar.shared.run(.transform(transform)) }
                    }
                } label: {
                    Image(systemName: "textformat").font(Theme.body)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .frame(width: Theme.launcherRow, height: Theme.launcherRow)
                .help(L("Büyük harf, küçük harf ve diğerleri: seçilenin yerine yazılır", "Uppercase, lowercase and more: written over the selection"))
                .accessibilityLabel(L("Metni değiştir", "Change the text"))
            }
        }
        .padding(Theme.Spacing.xs)
        .foregroundStyle(Theme.text)
        .fixedSize()
    }
}

/// An icon button of the bar, with a hover highlight like a menu's and its name as a tooltip.
private struct SelectionButton<Label: View>: View {
    let title: String
    let action: () -> Void
    @ViewBuilder let label: () -> Label
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            label()
                .frame(minWidth: Theme.launcherRow, minHeight: Theme.launcherRow)
                .background(hovering ? Theme.hover : .clear, in: RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(title)
        .accessibilityLabel(title)
    }
}

/// A floating bar that never takes the keyboard or brings Nabız forward, so the app in front keeps its selection.
@MainActor
final class BarPanel: NSPanel {
    private let effect = NSVisualEffectView()

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .popUpMenu
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        becomesKeyOnlyIfNeeded = true
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        effect.material = .menu
        effect.blendingMode = .behindWindow
        effect.state = .active
        effect.maskImage = KeyPanel.roundedMask(Theme.radius)
        contentView = effect
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// Shows `content` just above `point` (AppKit coordinates), or below it when there's no room, on that screen.
    func show(_ content: some View, near point: NSPoint) {
        effect.subviews.forEach { $0.removeFromSuperview() }
        let hosting = FirstClickHostingView(rootView: AnyView(content.appearanceRoot(opaqueFill: .clear)))
        let size = hosting.fittingSize
        hosting.frame = NSRect(origin: .zero, size: size)
        effect.addSubview(hosting)
        let visible = (NSScreen.screens.first { $0.frame.contains(point) } ?? NSScreen.main)?.visibleFrame ?? .zero
        let gap = Theme.Spacing.m
        var origin = NSPoint(x: point.x - size.width / 2, y: point.y + gap)
        if origin.y + size.height > visible.maxY { origin.y = point.y - gap - size.height }
        origin.x = min(max(origin.x, visible.minX + gap), visible.maxX - size.width - gap)
        setFrame(NSRect(origin: origin, size: size), display: true)
        orderFrontRegardless()
        invalidateShadow()
    }
}

/// Clicks work on the first try, without the panel having to become active first.
private final class FirstClickHostingView: NSHostingView<AnyView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
