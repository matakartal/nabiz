// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import SwiftUI

/// The quote of the day: one line at the top of the panel, the same row as every other one (Copy on hover). A saying
/// unfolds in place when clicked; a verse opens the reading window, where it gets room and its source.
struct QuoteSection: View {
    let actions: PanelActions
    let showQuote: Bool
    @AppStorage(Prefs.quoteSources) private var sources = "world"
    @AppStorage(Prefs.language) private var language = "system"
    @State private var open = false
    @State private var hovering = false
    @Environment(\.panelOpen) private var panelOpen
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let reading = ReadingStore.shared

    var body: some View {
        let quote = showQuote ? DailyQuote.today(sources) : nil
        let plan = reading.plan.flatMap { $0.finished ? nil : $0 }
        if quote != nil || plan != nil {
            PanelDivider()
        }
        if let quote {
            Group {
                if open { unfolded(quote) } else { line(quote) }
            }
            .id(quote.id + language)
            .onChange(of: panelOpen) {
                // Back to one line each time the panel opens again.
                if !panelOpen { open = false; hovering = false }
            }
        }
        if plan != nil, let id = reading.book, BookStore.shared.isInstalled(id) {
            readingRow
        }
    }

    /// "Today's reading  Bakara 1–40          Day 12 of 30": opens the reading window; Done on hover.
    private var readingRow: some View {
        PanelRow(icon: .symbol("book.pages"), title: L("Bugünkü okuma", "Today's reading"), subtitle: reading.label,
                 action: {
                     actions.close()
                     ReaderWindow.show(.today)
                 }) { hovering in
            if hovering && !reading.readToday {
                InlineButton(L("Okudum", "Done")) { reading.markRead() }
            } else {
                Value(reading.readToday ? L("okundu", "read") : reading.progress)
            }
        }
        .task(id: panelOpen) { if panelOpen { await reading.refresh() } }
    }

    private func icon(_ quote: Quote) -> String { quote.source.isScripture ? "book" : "quote.opening" }

    private func copyButton(_ quote: Quote) -> some View {
        InlineButton(L("Kopyala", "Copy")) { actions.copy(quote.copyText) }
    }

    private func line(_ quote: Quote) -> some View {
        PanelRow(icon: .symbol(icon(quote)), title: quote.text, subtitle: quote.who, action: { tap(quote) }) { hovering in
            if hovering { copyButton(quote) }
        }
        .help(quote.copyText)
        .accessibilityHint(quote.source.isScripture ? L("Okuma penceresinde açar", "Opens it in the reading window")
                                                    : L("Tamamını gösterir", "Shows all of it"))
    }

    /// The whole saying, wrapped, on PanelRow's grid: same insets, hover and Copy.
    private func unfolded(_ quote: Quote) -> some View {
        HStack(alignment: .top, spacing: 0) {
            Image(systemName: icon(quote)).font(Theme.body).foregroundStyle(Theme.textMuted)
                .frame(width: Theme.menuIcon, height: Theme.menuIcon)
                .frame(width: Theme.menuTextInset - Theme.menuInset, height: Theme.menuRow, alignment: .leading)
            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                Text(verbatim: quote.text).font(Theme.body).foregroundStyle(Theme.text)
                    .fixedSize(horizontal: false, vertical: true)
                Text(verbatim: quote.who).font(Theme.small).foregroundStyle(Theme.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, (Theme.menuRow - Theme.menuLine) / 2)
            Spacer(minLength: Theme.Spacing.s)
            if hovering { copyButton(quote).frame(height: Theme.menuRow) }
        }
        .padding(.horizontal, Theme.menuInset - Theme.menuHighlightInset)
        .background(hovering ? Theme.hover : .clear, in: RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous))
        .padding(.horizontal, Theme.menuHighlightInset)
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture { tap(quote) }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { tap(quote) }
    }

    private func tap(_ quote: Quote) {
        if quote.source.isScripture {
            actions.close()
            ReaderWindow.show(.quote(quote))
        } else {
            hovering = false
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.15)) { open.toggle() }
        }
    }
}
