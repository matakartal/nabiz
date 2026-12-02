// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import SwiftUI

/// The chat bar's way to the AI accounts' limits: a gauge with the fullest limit beside it (orange from 80%), opening
/// the limits over the chat (⌥⌘U), right where the AI that uses them is.
struct AILimitsButton: View {
    @Bindable var state: AIChatState
    @State private var hovering = false

    var body: some View {
        let featured = AILimitsStore.shared.featured
        let lit = hovering || state.limitsOpen
        Button { state.limitsOpen.toggle() } label: {
            HStack(spacing: Theme.Spacing.xs) {
                Image(systemName: "gauge.with.dots.needle.33percent").font(BarButton.symbolFont)
                if let featured {
                    // The same number as the panel and the menu bar: what's left or what's used, as chosen in Settings.
                    Text(verbatim: featured.limit.shortText)
                        .font(Theme.small).monospacedDigit()
                        .foregroundStyle(featured.limit.used >= 0.8 ? Theme.warning.mark : lit ? Theme.text : Theme.textMuted)
                }
            }
            .foregroundStyle(lit ? Theme.text : Theme.textMuted)
            .padding(.horizontal, BarButton.inset)
            .frame(minWidth: BarButton.size.width, minHeight: BarButton.size.height)
            .background(hovering ? Theme.hover : .clear, in: RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(L("Limitler ve kullanım (⌥⌘U)", "Limits and usage (⌥⌘U)"))
        .accessibilityLabel(L("Limitler ve kullanım", "Limits and usage"))
        .accessibilityValue(featured.map { $0.limit.displayText } ?? "")
        .onHover { hovering = $0 }
        .popover(isPresented: $state.limitsOpen, arrowEdge: .bottom) {
            AILimitsPopover { state.limitsOpen = false }
        }
    }
}

/// Each account's limits as the panel shows them, then Claude Code's day and sessions when there are any; taller
/// than fits, it scrolls.
private struct AILimitsPopover: View {
    let close: @MainActor @Sendable () -> Void

    var body: some View {
        ViewThatFits(in: .vertical) {
            content
            ScrollView { content }
        }
        .frame(width: Theme.menuPanelWidth)
        .frame(maxHeight: 560)
        .onAppear {
            AILimitsStore.shared.refreshIfNeeded()
            // With the panel closed nothing reads sessions or usage: without this, ended sessions and an old
            // "today" would show here as if current.
            ClaudeSessionStore.shared.refresh()
            ClaudeUsageStore.shared.refresh()
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(L("Abonelikler", "Subscriptions"))
            AISection(actions: PanelActions(close: close), showsWaysIn: false)
            if !ClaudeSessionStore.shared.sessions.isEmpty || ClaudeUsageStore.shared.shownToday != nil {
                PanelDivider()
                SectionHeader("Claude Code")
                ClaudeSessionSection()
            }
        }
        .padding(.vertical, Theme.Spacing.s)
    }
}
