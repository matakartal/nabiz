// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import SwiftUI

/// A Komuta page: scrolls, with Okuma's insets, and uses the whole width; the cards inside decide how many columns
/// that width holds.
struct KomutaScroll<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.l) { content() }
                .padding(.horizontal, Theme.komutaInset)
                .padding(.top, Theme.komutaTop)
                .padding(.bottom, Theme.Spacing.xxl)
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
                            .contentTransition(.numericText())
                            .animation(.easeOut(duration: 0.25), value: summary)
                    }
                }
                .padding(.horizontal, Theme.formInset)
            }
            VStack(spacing: 0) { content() }
                .padding(.vertical, Theme.menuHighlightInset)
                // In a row of cards the box grows to the tallest one's height, so the row reads as one band.
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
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
                    .contentTransition(.numericText())
                    .animation(.easeOut(duration: 0.25), value: value)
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

/// Cards in as many columns as fit at `Theme.komutaColumn` each (up to `most`, and never more than there are cards),
/// each card going to the next column in turn: a wide window fills across, a narrow one stacks them.
struct KomutaMasonry<Item: Hashable, Content: View>: View {
    let items: [Item]
    var most = 4
    /// The narrowest a card may get; a page of wider things (a year of days) asks for more.
    var column: CGFloat = Theme.komutaColumn
    @ViewBuilder let content: (Item) -> Content
    /// Columns that fit, kept rather than the width so a window being resized lays the cards out again only when the
    /// count changes, not on every pixel.
    @State private var fit = 0

    var body: some View {
        let count = max(1, min(most, fit, items.count))
        let rows = (items.count + count - 1) / count
        // Row by row rather than column by column: cards side by side start and end on the same line, so the page
        // reads as a grid instead of staggered columns.
        Grid(alignment: .topLeading, horizontalSpacing: Theme.Spacing.s, verticalSpacing: Theme.Spacing.l) {
            ForEach(0..<rows, id: \.self) { row in
                GridRow(alignment: .top) {
                    ForEach(0..<count, id: \.self) { column in
                        let index = row * count + column
                        if index < items.count {
                            content(items[index])
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        } else {
                            Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { fit = Int(($0 + Theme.Spacing.s) / (column + Theme.Spacing.s)) }
    }
}

/// The overview's numbers: four in a row, two by two when the window is narrow.
struct KomutaTiles<Content: View>: View {
    @ViewBuilder var content: () -> Content
    /// Four in a row: kept as a yes or no, so resizing redraws the tiles only when it flips.
    @State private var wide = false

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Theme.Spacing.s), count: wide ? 4 : 2), spacing: Theme.Spacing.s) {
            content()
        }
        .onGeometryChange(for: Bool.self) { $0.size.width >= Theme.komutaTile * 4 + Theme.Spacing.s * 3 } action: { wide = $0 }
    }
}

/// A sidebar row as a button on Settings' grid. The selection is the neutral hover fill (DESIGN §5), not the system
/// accent a native list paints it in.
struct KomutaSidebarButton: View {
    let symbol: String
    let title: String
    let selected: Bool
    var trailing: String?
    var trailingColor: Color = Theme.textMuted
    /// How far in the row's icon starts: a product sits under its company.
    var indent: CGFloat = 0
    /// A row that adds something, in the muted colour.
    var muted = false
    /// A company's or product's logo file, shown in place of the symbol.
    var logo: String?
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            ShellSidebarRow(symbol: symbol, title: title, trailing: trailing, trailingColor: trailingColor,
                            logo: logo.flatMap { KomutaLogoCache.image($0) })
                .foregroundStyle(muted ? Theme.textMuted : Theme.text)
                .padding(.leading, indent)
                .padding(.horizontal, Theme.menuHighlightInset)
                .frame(height: Theme.shellRow)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(selected ? Theme.hover : hovering ? Theme.track : .clear,
                            in: RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityAddTraits(selected ? .isSelected : [])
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
