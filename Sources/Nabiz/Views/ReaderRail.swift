// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import SwiftUI

/// Where you are on a reading page, kept apart from the page so scrolling redraws only the rail.
@Observable
@MainActor
final class ReaderRailModel {
    /// The verses in the window, top to bottom.
    var visible: ClosedRange<ReaderVerse>?
    /// A verse the rail asked to go to, and the page it was on.
    var jump: (page: String, target: ReaderScrollTarget)?
    private var count = 0

    func go(_ verse: ReaderVerse, page: String) {
        count += 1
        jump = (page, ReaderScrollTarget(chapter: verse.chapter, verse: verse.verse, anchor: 0, nonce: count))
    }
}

/// A line for each verse down the page's left edge, standing in for the scroll bar: the verses in the window are
/// bright (the one at the top longest), marked ones in the accent, the rest faint. Click or drag along it to go to a
/// verse; its name shows beside the pointer.
struct ReaderRail: View {
    let verses: [ReaderVerse]
    let marked: Set<ReaderVerse>
    let model: ReaderRailModel
    let label: (ReaderVerse) -> String
    let go: (ReaderVerse) -> Void
    @State private var hover: Int?
    @State private var dragged: Int?

    /// Room each line takes, top to bottom.
    private static let step: CGFloat = 7

    var body: some View {
        GeometryReader { geometry in
            let rows = rows(for: geometry.size.height)
            let visible = model.visible ?? verses[0]...verses[0]
            let top = rows.firstIndex { $0.overlaps(visible.lowerBound...visible.lowerBound) }
            VStack(alignment: .leading, spacing: 0) {
                ForEach(rows.indices, id: \.self) { index in
                    let row = rows[index]
                    let seen = row.overlaps(visible)
                    Capsule()
                        .fill(seen || hover == index ? Theme.text : row.marked ? Theme.accent : Theme.textMuted.opacity(0.4))
                        .frame(width: index == top ? 18 : hover == index ? 14 : seen ? 12 : row.marked ? 9 : 6, height: 2)
                        .frame(height: Self.step, alignment: .center)
                }
            }
            .frame(width: 24, height: CGFloat(rows.count) * Self.step, alignment: .leading)
            .contentShape(Rectangle())
            .overlay(alignment: .topLeading) {
                if let hover, rows.indices.contains(hover) {
                    Text(verbatim: label(rows[hover].first))
                        .font(Theme.small).foregroundStyle(Theme.text)
                        .padding(.horizontal, Theme.Spacing.s).padding(.vertical, Theme.Spacing.xs)
                        .background(.regularMaterial, in: Capsule())
                        .fixedSize()
                        .offset(x: 28, y: CGFloat(hover) * Self.step - 10)
                        .allowsHitTesting(false)
                }
            }
            .onContinuousHover { phase in
                guard dragged == nil else { return }
                if case .active(let point) = phase { hover = index(at: point.y, rows: rows.count) } else { hover = nil }
            }
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { value in
                    let index = index(at: value.location.y, rows: rows.count)
                    hover = index
                    guard index != dragged else { return }
                    dragged = index
                    go(rows[index].first)
                }
                .onEnded { _ in
                    dragged = nil
                    hover = nil
                })
            .frame(maxHeight: .infinity, alignment: .center)
            .animation(.easeOut(duration: 0.12), value: model.visible)
            .animation(.easeOut(duration: 0.12), value: hover)
        }
        .frame(width: 24)
        .accessibilityElement()
        .accessibilityLabel(L("Ayetler", "Verses"))
        .accessibilityValue(model.visible.map { label($0.lowerBound) } ?? "")
    }

    private func index(at y: CGFloat, rows: Int) -> Int { min(max(Int(y / Self.step), 0), max(rows - 1, 0)) }

    /// A line per verse, or per few verses when a long chapter wouldn't fit the window's height.
    private func rows(for height: CGFloat) -> [Row] {
        let room = max(Int((height - 80) / Self.step), 1)
        let per = max(Int((Double(verses.count) / Double(room)).rounded(.up)), 1)
        return stride(from: 0, to: verses.count, by: per).map { start in
            let group = Array(verses[start..<min(start + per, verses.count)])
            return Row(verses: group, marked: group.contains { marked.contains($0) })
        }
    }

    private struct Row {
        let verses: [ReaderVerse]
        let marked: Bool
        var first: ReaderVerse { verses[0] }
        func overlaps(_ range: ClosedRange<ReaderVerse>) -> Bool { (verses[0]...verses[verses.count - 1]).overlaps(range) }
    }
}
