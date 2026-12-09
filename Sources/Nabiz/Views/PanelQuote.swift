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
    @AppStorage(Prefs.showReading) private var showReading = true
    @State private var open = false
    @State private var hovering = false
    @Environment(\.panelOpen) private var panelOpen
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let reading = ReadingStore.shared

    var body: some View {
        let quote = showQuote ? DailyQuote.today(sources) : nil
        // A book read today leaves the panel until tomorrow; Settings can hide the rows altogether.
        let plans = showReading ? reading.active.filter { !$0.readToday }.compactMap(\.book) : []
        if quote != nil || !plans.isEmpty {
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
        ForEach(plans) { readingRow($0) }
        if !plans.isEmpty {
            Color.clear.frame(height: 0).task(id: panelOpen) { if panelOpen { await reading.refresh() } }
        }
    }

    /// One line per book you're reading: "İncil  Matta 5–7          Day 12 of 30"; opens it, Done on hover.
    @ViewBuilder
    private func readingRow(_ family: BookID.Family) -> some View {
        if BookStore.shared.isInstalled(family.reading) {
            installedRow(family)
        } else {
            // The plan is there but its book isn't (removed, or a backup from another Mac): say so, and lead to it.
            PanelRow(icon: .symbol("book.pages"), title: family.title, subtitle: L("kitabı indir", "download the book"),
                     action: {
                         actions.close()
                         SettingsWindow.show(.quote, anchor: "quote.books")
                     }) { _ in Value(reading.progress(family)) }
        }
    }

    private func installedRow(_ family: BookID.Family) -> some View {
        PanelRow(icon: .symbol("book.pages"), title: family.title, subtitle: reading.label(family),
                 action: {
                     actions.close()
                     ReaderWindow.show(.today(family))
                 }) { hovering in
            if hovering {
                InlineButton(L("Okudum", "Done")) { reading.markRead(family) }
            } else {
                Value(reading.progress(family))
            }
        }
        .help(L("Bugünkü okuma", "Today's reading"))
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
