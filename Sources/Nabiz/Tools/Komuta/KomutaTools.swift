// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import SwiftUI

/// Komuta's tools: the menu bar's tool grid as a page, in groups, one row in the sidebar under To-dos.
@MainActor
enum KomutaTools {
    /// Tools that ask "how long" or "which" first: their choices open under the tool rather than running it.
    static let withChoices: Set<ToolKind> = [.keepAwake, .timer, .pomodoro, .focus, .screenshot, .sleepTimer]

    /// The page's groups, each a card.
    enum Group: CaseIterable, Hashable {
        case time, screen, text, mac, developer

        var title: String {
            switch self {
            case .time: L("Odak ve zaman", "Focus and time")
            case .screen: L("Ekran", "Screen")
            case .text: L("Yazı ve pano", "Text and clipboard")
            case .mac: "Mac"
            case .developer: L("Geliştirici", "Developer")
            }
        }

        var tools: [ToolKind] {
            switch self {
            case .time: [.pomodoro, .focus, .timer, .keepAwake, .sleepTimer]
            case .screen: [.screenshot, .record, .readText, .color, .darkMode, .desktop, .displayOff]
            case .text: [.aiChat, .calculator, .clipboard, .note, .dictation, .password, .uuid, .clearClipboard]
            case .mac: [.mic, .speedTest, .ip, .download, .eject, .hiddenFiles, .activity]
            case .developer: [.cleanup, .xcode, .rust]
            }
        }
    }

    /// Copies go to the clipboard and confirmations to the menu bar; Komuta stays open.
    static let actions = PanelActions(
        copy: { text in
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
        },
        flash: { Monitor.panelActions.flash($0) },
        close: {}
    )

    /// Runs `kind`, or opens its choices on the tools page. The AI chat opens as Komuta's own page.
    static func open(_ kind: ToolKind, state: KomutaState) {
        if withChoices.contains(kind) {
            KomutaToolsState.shared.choices = kind
            state.go(.tools)
            return
        }
        if kind == .aiChat {
            state.go(.chat)
            return
        }
        guard let monitor = SettingsWindow.monitor else { return }
        Toolbox.shared.run(kind, actions: actions, monitor: monitor)
    }
}

/// Which tool's choices are open; the sidebar's search sets it when a tool it runs asks first.
@MainActor
@Observable
final class KomutaToolsState {
    static let shared = KomutaToolsState()
    var choices: ToolKind?
}

/// Every tool in groups: a click runs it, or opens its choices under it; a tool that is on is lit, with how long is left.
struct KomutaToolsPage: View {
    let state: KomutaState
    @AppStorage(Prefs.hiddenTools) private var hidden = ""
    private let toolbox = Toolbox.shared
    private let model = KomutaToolsState.shared

    var body: some View {
        let hiddenSet = Set(hidden.split(separator: ",").map(String.init))
        let groups = KomutaTools.Group.allCases.filter { group in group.tools.contains { !hiddenSet.contains($0.rawValue) } }
        KomutaScroll {
            ShellPageHeader(symbol: KomutaPage.tools.symbol, title: KomutaPage.tools.title, subtitle: KomutaPage.tools.subtitle)
            KomutaMasonry(items: groups, most: 3) { group in
                KomutaCard(group.title) {
                    ForEach(group.tools.filter { !hiddenSet.contains($0.rawValue) }, id: \.self) { kind in
                        KomutaToolRow(kind: kind, detail: toolbox.detail(kind), active: toolbox.isActive(kind),
                                      enabled: toolbox.isEnabled(kind), busy: toolbox.isBusy(kind),
                                      open: model.choices == kind) {
                            if KomutaTools.withChoices.contains(kind) {
                                withAnimation(.easeOut(duration: 0.15)) { model.choices = model.choices == kind ? nil : kind }
                            } else {
                                KomutaTools.open(kind, state: state)
                            }
                        }
                        if model.choices == kind {
                            KomutaToolChoices(kind: kind) { model.choices = nil }
                                .transition(.opacity)
                        }
                    }
                }
            }
        }
        .onAppear { toolbox.refresh() }
    }
}

/// A tool on its page: its symbol, name and what it does, with its status on the right.
private struct KomutaToolRow: View {
    let kind: ToolKind
    let detail: String?
    let active: Bool
    let enabled: Bool
    let busy: Bool
    let open: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: Theme.Spacing.s) {
                ZStack {
                    RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous)
                        .fill(active ? Theme.accent : Theme.hover)
                    if busy {
                        ProgressView().controlSize(.mini)
                    } else {
                        Image(systemName: kind.symbol).font(Theme.small.weight(.semibold))
                            .foregroundStyle(active ? Color.white : Theme.text)
                    }
                }
                .frame(width: 26, height: 26)
                VStack(alignment: .leading, spacing: Theme.Spacing.xs / 2) {
                    HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.s) {
                        Text(verbatim: kind.title).font(Theme.body).foregroundStyle(Theme.text).lineLimit(1)
                        Spacer(minLength: Theme.Spacing.xs)
                        if let detail {
                            Text(verbatim: detail).font(Theme.small).monospacedDigit().lineLimit(1)
                                .foregroundStyle(active ? Theme.accent : Theme.textMuted)
                        }
                        if KomutaTools.withChoices.contains(kind) {
                            Image(systemName: "chevron.right").font(Theme.small.weight(.semibold))
                                .foregroundStyle(Theme.textMuted)
                                .rotationEffect(.degrees(open ? 90 : 0))
                        }
                    }
                    Text(verbatim: kind.help).font(Theme.small).foregroundStyle(Theme.textMuted)
                        .lineLimit(2).fixedSize(horizontal: false, vertical: true) // nabiz-ui: ignore what a tool does, on the Tools page, not a panel row
                }
            }
            .padding(.horizontal, Theme.Spacing.s)
            .padding(.vertical, Theme.Spacing.xs + 2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(hovering && enabled ? Theme.hover : .clear, in: RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous))
            .padding(.horizontal, Theme.menuHighlightInset)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.45)
        .onHover { hovering = $0 }
        .accessibilityElement(children: .combine)
        .accessibilityValue(detail ?? "")
    }
}

/// The choices of a tool that asks first: how long, or which part of the screen.
private struct KomutaToolChoices: View {
    let kind: ToolKind
    let done: () -> Void

    var body: some View {
        // Wraps onto a second line in a narrow card rather than running out of it.
        FlowLayout(spacing: Theme.Spacing.xs) {
            switch kind {
            case .timer:
                let timer = CountdownTimer.shared
                ForEach([5, 15, 25, 45, 60], id: \.self) { minutes in
                    Chip(L("\(minutes) dk", "\(minutes)m")) { timer.start(minutes: minutes); done() }
                }
                if timer.isRunning { Chip(L("Durdur", "Stop")) { timer.stop(); done() } }
            case .pomodoro:
                let pomodoro = Pomodoro.shared
                if !pomodoro.isActive {
                    Chip(L("Başlat \(pomodoro.minutes(.work)) dk", "Start \(pomodoro.minutes(.work))m")) { pomodoro.start(); done() }
                } else {
                    Chip(pomodoro.toggleTitle) { pomodoro.toggle(); done() }
                    Chip(L("Atla", "Skip")) { pomodoro.skip(); done() }
                    Chip(L("Bitir", "Stop")) { pomodoro.stop(); done() }
                }
            case .focus:
                let focus = FocusMode.shared
                Chip(L("25 dk", "25m")) { focus.start(minutes: 25); done() }
                Chip(L("1 sa", "1h")) { focus.start(minutes: 60); done() }
                Chip(L("2 sa", "2h")) { focus.start(minutes: 120); done() }
                Chip("∞") { focus.start(minutes: nil); done() }
                if focus.isOn { Chip(L("Kapat", "Off")) { focus.stop(); done() } }
            case .keepAwake:
                let awake = KeepAwake.shared
                Chip(L("15 dk", "15m")) { awake.start(minutes: 15); done() }
                Chip(L("1 sa", "1h")) { awake.start(minutes: 60); done() }
                Chip(L("2 sa", "2h")) { awake.start(minutes: 120); done() }
                Chip("∞") { awake.start(minutes: nil); done() }
                if awake.isOn { Chip(L("Kapat", "Off")) { awake.stop(); done() } }
            case .sleepTimer:
                let sleep = SleepTimer.shared
                ForEach([15, 30, 60, 90], id: \.self) { minutes in
                    Chip(L("\(minutes) dk", "\(minutes)m")) { sleep.start(minutes: minutes); done() }
                }
                if sleep.at != nil { Chip(L("İptal", "Cancel")) { sleep.cancel(); done() } }
            case .screenshot:
                ForEach([CaptureMode.area, .window, .screenFile]) { mode in
                    Chip(mode.chip) { done(); Capture.run(mode, actions: KomutaTools.actions) }
                }
                Chip(L("Kaydet", "Record")) { done(); RecControl.toggle() }
            default:
                EmptyView()
            }
        }
        .padding(.leading, Theme.menuHighlightInset + Theme.Spacing.s + 26 + Theme.Spacing.s)
        .padding(.trailing, Theme.menuHighlightInset)
        .padding(.bottom, Theme.Spacing.s)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The overview's row of everyday tools: one click runs each, or opens its choices; a tool that is on is lit with its time left.
struct KomutaQuickTools: View {
    let state: KomutaState
    @AppStorage(Prefs.hiddenTools) private var hidden = ""
    private let toolbox = Toolbox.shared

    static let kinds: [ToolKind] = [.pomodoro, .keepAwake, .screenshot, .clipboard, .note, .aiChat, .calculator, .darkMode]

    var body: some View {
        let hiddenSet = Set(hidden.split(separator: ",").map(String.init))
        let kinds = Self.kinds.filter { !hiddenSet.contains($0.rawValue) }
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Theme.Spacing.s) { buttons(kinds) }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: Theme.Spacing.s)], spacing: Theme.Spacing.s) { buttons(kinds) }
        }
        .onAppear { toolbox.refresh() }
    }

    @ViewBuilder private func buttons(_ kinds: [ToolKind]) -> some View {
        ForEach(kinds, id: \.self) { kind in
            KomutaQuickToolButton(kind: kind, detail: toolbox.detail(kind), active: toolbox.isActive(kind),
                                  enabled: toolbox.isEnabled(kind), busy: toolbox.isBusy(kind)) {
                KomutaTools.open(kind, state: state)
            }
        }
    }
}

private struct KomutaQuickToolButton: View {
    let kind: ToolKind
    let detail: String?
    let active: Bool
    let enabled: Bool
    let busy: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: Theme.Spacing.xs + 2) {
                if busy {
                    ProgressView().controlSize(.mini)
                } else {
                    Image(systemName: kind.symbol).font(Theme.small.weight(.semibold))
                }
                Text(verbatim: active ? (detail ?? kind.title) : kind.title)
                    .font(Theme.small).monospacedDigit().lineLimit(1)
            }
            .foregroundStyle(active ? Color.white : Theme.text)
            .padding(.horizontal, Theme.Spacing.s + 2)
            .padding(.vertical, Theme.Spacing.xs + 3)
            .frame(maxWidth: .infinity)
            .background(active ? Theme.accent : (hovering && enabled ? Theme.hover : Theme.hover.opacity(0.55)),
                        in: RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.45)
        .onHover { hovering = $0 }
        .help(kind.help)
        .accessibilityValue(detail ?? "")
    }
}
