// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import SwiftUI

/// A Komuta page: scrolls, with Okuma's insets, left-aligned and no wider than reads well.
struct KomutaScroll<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.l) { content() }
                .padding(.horizontal, Theme.komutaInset)
                .padding(.top, Theme.komutaTop)
                .padding(.bottom, Theme.Spacing.xxl)
                .frame(maxWidth: Theme.komutaWidth, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.never)
    }
}

/// Panel rows in a box on the window, under a heading: the panel's own grid, so a row looks and acts the same here.
struct KomutaCard<Content: View>: View {
    let title: String?
    var summary: String?
    var summaryColor: Color
    @ViewBuilder var content: () -> Content

    init(_ title: String? = nil, summary: String? = nil, summaryColor: Color = Theme.textMuted, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.summary = summary
        self.summaryColor = summaryColor
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            if let title {
                HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.s) {
                    Text(verbatim: title).font(Theme.bodyStrong).foregroundStyle(Theme.text).lineLimit(1)
                    Spacer(minLength: Theme.Spacing.s)
                    if let summary, !summary.isEmpty {
                        Text(verbatim: summary).font(Theme.small).monospacedDigit().foregroundStyle(summaryColor).lineLimit(1)
                    }
                }
                .padding(.horizontal, Theme.formInset)
            }
            VStack(spacing: 0) { content() }
                .padding(.vertical, Theme.menuHighlightInset)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.track, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).strokeBorder(Theme.hairline) }
        }
    }
}

/// One number at the top of the overview: what it is, the number, one line under it. A click opens its page.
struct StatTile: View {
    let label: String
    let value: String
    var detail = ""
    var valueColor: Color = Theme.text
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: Theme.Spacing.xs / 2) {
                Text(verbatim: label).font(Theme.small).foregroundStyle(Theme.textMuted).lineLimit(1)
                Text(verbatim: value).font(Theme.title).monospacedDigit().foregroundStyle(valueColor)
                    .lineLimit(1).minimumScaleFactor(0.8)
                // An empty detail still takes its line, so the tiles stay one height.
                Text(verbatim: detail.isEmpty ? " " : detail).font(Theme.small).foregroundStyle(Theme.textMuted).lineLimit(1)
            }
            .padding(.horizontal, Theme.Spacing.m)
            .padding(.vertical, Theme.Spacing.s)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(hovering ? Theme.hover : Theme.track, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).strokeBorder(Theme.hairline) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(detail)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

/// Cards side by side while each keeps `Theme.komutaColumn`; fewer columns, then one, as the window narrows.
struct KomutaColumns<Content: View>: View {
    let most: Int
    @ViewBuilder var content: () -> Content
    @State private var width: CGFloat = 0

    var body: some View {
        let fit = Int((width + Theme.Spacing.s) / (Theme.komutaColumn + Theme.Spacing.s))
        let count = max(1, min(most, fit))
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Theme.Spacing.s, alignment: .top), count: count),
                  alignment: .leading, spacing: Theme.Spacing.l) {
            content()
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }
}

/// A page with nothing to show yet: a symbol, what goes here, and the one thing to do about it.
struct KomutaEmpty: View {
    let symbol: String
    let title: String
    let text: String
    var button: String?
    var action: (() -> Void)?

    var body: some View {
        VStack(spacing: Theme.Spacing.m) {
            Image(systemName: symbol).font(Theme.title).foregroundStyle(Theme.textMuted)
            Text(verbatim: title).font(Theme.bodyStrong).foregroundStyle(Theme.text)
            Text(verbatim: text).font(Theme.small).foregroundStyle(Theme.textMuted).multilineTextAlignment(.center)
                .frame(maxWidth: Theme.komutaColumn * 2)
            if let button, let action {
                Button(button, action: action)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, Theme.Spacing.xxl * 2)
    }
}

/// What needs the user now, for the overview's list and the sidebar's count. For now the Mac's suggestions, which
/// already cover work not pushed, AI limits running out and the disk filling up; dates and companies join them later.
@MainActor
enum KomutaAttention {
    static func items(_ monitor: Monitor) -> [Advice] { monitor.advice }
}
