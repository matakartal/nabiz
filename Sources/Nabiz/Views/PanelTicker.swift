// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import SwiftUI

/// The footer's line: one reading at a time, sliding up to the next every few seconds.
/// Hovering holds it; a click does the line's one thing, or moves on. Something urgent stays put.
/// It only runs while the panel is open: a closed panel doesn't draw its content, which cancels the task.
struct PanelTicker: View {
    let monitor: Monitor
    @AppStorage(Prefs.footerRotate) private var rotate = true
    @AppStorage(Prefs.footerSeconds) private var seconds = 6
    // Read so the line redraws when a line is turned on or off in Settings.
    @AppStorage(Prefs.footerOff) private var off = ""
    @AppStorage(Prefs.footerCities) private var cities = ""
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var index = 0
    /// How many times the ticker came round, so the tip changes each time.
    @State private var rounds = 0
    @State private var hovering = false

    var body: some View {
        let items = FooterTicker.items(monitor: monitor, tipIndex: rounds)
        let item = current(items)
        Group {
            if let item {
                Button {
                    if let action = item.action { action() } else { advance(count: items.count) }
                } label: {
                    Text(verbatim: item.text)
                        .font(Theme.small)
                        .monospacedDigit()
                        .foregroundStyle(item.low ? Theme.warning.mark : hovering && item.action != nil ? Theme.text : Theme.textMuted)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(item.help.map { "\(item.text)\n\($0)" } ?? item.text)
                .id(item.id)
                .transition(reduceMotion ? .opacity : .asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity),
                                                                    removal: .move(edge: .top).combined(with: .opacity)))
                .accessibilityLabel(item.text)
                .accessibilityAction(named: L("Sonraki", "Next")) { advance(count: items.count) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: Theme.menuLine)
        .clipped()
        .onHover { hovering = $0 }
        .task(id: "\(rotate)-\(seconds)") {
            // The screenshot list is read from disk once, the first time it's wanted.
            if FooterLine.enabled.contains(.today) { ShotHistory.shared.load() }
            guard rotate else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(FooterTicker.seconds))
                guard !Task.isCancelled else { return }
                // Hovering means reading: hold the line.
                if !hovering { advance(count: FooterTicker.items(monitor: monitor, tipIndex: rounds).count) }
            }
        }
    }

    /// An urgent line wins; otherwise the one in turn.
    private func current(_ items: [TickerItem]) -> TickerItem? {
        if let urgent = items.first(where: \.urgent) { return urgent }
        guard !items.isEmpty else { return nil }
        return items[index % items.count]
    }

    private func advance(count: Int) {
        guard count > 1 else { return }
        withAnimation(reduceMotion ? .easeOut(duration: 0.15) : .easeOut(duration: 0.25)) {
            index = (index + 1) % count
            if index == 0 { rounds += 1 }
        }
    }
}
