// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import Charts
import SwiftUI

@MainActor
enum HistoryWindow {
    private static var window: NSWindow?

    static func show() {
        if window == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: HistoryView()))
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
            window.titlebarAppearsTransparent = true
            window.isReleasedWhenClosed = false
            window.backgroundColor = .clear
            window.isOpaque = false
            window.setContentSize(NSSize(width: 680, height: ClaudeUsageStore.isOn ? 700 : 560))
            window.center()
            self.window = window
        }
        window?.title = L("Nabız · Geçmiş", "Nabız · History")
        if let front = NSWorkspace.shared.frontmostApplication, front != NSRunningApplication.current {
            NSRunningApplication.current.activate(from: front, options: [])
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
}

/// CPU, RAM, GPU and the main AI limit, all in the accent (orange and red stay for warnings), over the last hour, day or week.
struct HistoryView: View {
    enum Span: String, CaseIterable, Identifiable {
        case hour, day, week
        var id: String { rawValue }

        var seconds: TimeInterval {
            switch self {
            case .hour: 3600
            case .day: 86_400
            case .week: 7 * 86_400
            }
        }

        /// Points per chart: one a minute for the hour, every 5 minutes for the day, every 30 for the week.
        var buckets: Int {
            switch self {
            case .hour: 60
            case .day: 288
            case .week: 336
            }
        }

        var title: String {
            switch self {
            case .hour: L("1 saat", "1 hour")
            case .day: L("24 saat", "24 hours")
            case .week: L("7 gün", "7 days")
            }
        }
    }

    @State private var span: Span = .day
    @AppStorage(Prefs.language) private var language = "system"
    private let history = UsageHistory.shared

    var body: some View {
        // Scrolls when the window is too short for every chart (the Claude Code one adds a fifth).
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: Theme.Spacing.l) {
                HStack {
                    Text(L("Geçmiş", "History")).font(Theme.title).foregroundStyle(Theme.text)
                    Spacer()
                    Picker("", selection: $span) {
                        ForEach(Span.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                }
                TimelineView(.periodic(from: .now, by: 60)) { context in
                    VStack(spacing: Theme.Spacing.l) {
                        chart(L("İşlemci", "CPU"), .cpu, Theme.accent, now: context.date)
                        chart(L("Bellek", "Memory"), .memory, Theme.accent, now: context.date)
                        chart(L("Grafik", "GPU"), .gpu, Theme.accent, now: context.date)
                        if !history.points(.ai, span: span.seconds, buckets: span.buckets, now: context.date).isEmpty {
                            chart(L("AI limiti (kullanılan)", "AI limit (used)"), .ai, Theme.accent, now: context.date)
                        }
                    }
                }
                if ClaudeUsageStore.isOn { ClaudeCostChart() }
                Text(L("Dakikada bir ölçülür, son 7 gün Mac'inde saklanır. Boş aralıklar Mac'in uykuda olduğu zamanlardır.",
                       "Measured every minute and kept on your Mac for 7 days. Gaps are when the Mac was asleep.")
                     + (ClaudeUsageStore.isOn
                        ? L(" Claude Code çubukları, bu Mac'teki Claude Code kayıtlarından günlük toplamlardır.",
                            " Claude Code bars are daily totals from Claude Code's transcripts on this Mac.") : ""))
                    .font(Theme.small).foregroundStyle(Theme.textMuted)
            }
            .padding(Theme.Spacing.xl)
            .padding(.top, Theme.Spacing.l)
        }
        .scrollIndicators(.never)
        .frame(minWidth: 560, minHeight: 480)
        .background(MenuMaterial().ignoresSafeArea())
        .appearanceRoot(opaqueFill: Theme.surface)
    }

    private func chart(_ title: String, _ series: UsageHistory.Series, _ color: Color, now: Date) -> some View {
        let points = history.points(series, span: span.seconds, buckets: span.buckets, now: now)
        let average = points.isEmpty ? nil : points.map(\.value).reduce(0, +) / Double(points.count)
        let peak = points.map(\.value).max()
        return VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: title).font(Theme.bodyStrong).foregroundStyle(Theme.text)
                Spacer()
                if let average, let peak {
                    Text(L("ort. \(Format.percent(average / 100)) · en yüksek \(Format.percent(peak / 100))",
                           "avg \(Format.percent(average / 100)) · peak \(Format.percent(peak / 100))"))
                        .font(Theme.small).monospacedDigit().foregroundStyle(Theme.textMuted)
                }
            }
            if points.isEmpty {
                Text(L("Henüz veri yok; birkaç dakika içinde dolmaya başlar.", "No data yet; it fills in within a few minutes."))
                    .font(Theme.small).foregroundStyle(Theme.textMuted)
                    .frame(maxWidth: .infinity, minHeight: Theme.historyChart, alignment: .center)
            } else {
                Chart(points) { point in
                    AreaMark(x: .value("t", point.date), y: .value("%", point.value), series: .value("s", point.segment),
                             stacking: .unstacked)
                        .foregroundStyle(color.opacity(0.18))
                        .interpolationMethod(.monotone)
                    LineMark(x: .value("t", point.date), y: .value("%", point.value), series: .value("s", point.segment))
                        .foregroundStyle(color)
                        .interpolationMethod(.monotone)
                }
                .chartYScale(domain: 0...100)
                .chartYAxis {
                    AxisMarks(values: [0, 50, 100]) { value in
                        AxisGridLine().foregroundStyle(Theme.hairline)
                        AxisValueLabel { Text(verbatim: "\(value.as(Int.self) ?? 0)%").font(Theme.small) }
                    }
                }
                // Aligned labels keep the last one inside the chart instead of cut at the edge.
                .chartXAxis { AxisMarks(preset: .aligned) }
                .chartXScale(domain: now.addingTimeInterval(-span.seconds)...now)
                .frame(height: Theme.historyChart)
            }
        }
    }
}

/// Claude Code's use per day over the last 30 days at Claude API list prices, one bar a day in the accent. Hovering a
/// bar reads that day out in the header (cost, tokens, the models that cost most) instead of a floating tooltip, so
/// nothing covers the bars next to it.
private struct ClaudeCostChart: View {
    @State private var hovered: Date?
    private let usage = ClaudeUsageStore.shared

    var body: some View {
        let days = usage.lastDays
        let used = days.contains { $0.total.tokens.total > 0 }
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            HStack(alignment: .firstTextBaseline) {
                Text(L("Claude Code, API fiyatıyla (30 gün)", "Claude Code at API prices (30 days)")).font(Theme.bodyStrong).foregroundStyle(Theme.text)
                Spacer()
                if used {
                    Text(verbatim: readout(days))
                        .font(Theme.small).monospacedDigit().foregroundStyle(Theme.textMuted)
                        .lineLimit(1).truncationMode(.tail)
                }
            }
            if !usage.complete || !used {
                Text(usage.complete
                     ? L("Son 30 günde Claude Code kullanımı yok.", "No Claude Code use in the last 30 days.")
                     : L("Claude Code kayıtları okunuyor…", "Reading Claude Code's transcripts…"))
                    .font(Theme.small).foregroundStyle(Theme.textMuted)
                    .frame(maxWidth: .infinity, minHeight: Theme.historyChart, alignment: .center)
            } else {
                chart(days)
            }
        }
        .onAppear { usage.refresh() }
    }

    private func chart(_ days: [ClaudeUsage.Day]) -> some View {
        Chart(days) { day in
            BarMark(x: .value("day", day.day, unit: .day), y: .value("$", day.total.cost))
                // While a bar is hovered the others step back, so it's clear which day the header reads out.
                .foregroundStyle(hovered == nil || hovered == day.day ? Theme.accent : Theme.accent.opacity(0.35))
        }
        .chartYAxis {
            AxisMarks(values: .automatic(desiredCount: 3)) { value in
                AxisGridLine().foregroundStyle(Theme.hairline)
                AxisValueLabel { Text(verbatim: Self.axisDollars(value.as(Double.self) ?? 0)).font(Theme.small) }
            }
        }
        .chartXAxis {
            AxisMarks(preset: .aligned, values: .stride(by: .day, count: 7)) { value in
                AxisGridLine()
                AxisTick()
                // Read from the tick rightwards, so the first date stays inside the window.
                AxisValueLabel(anchor: .topLeading) { Text(verbatim: value.as(Date.self).map(Self.dayText) ?? "").font(Theme.small) }
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geometry in
                Rectangle().fill(.clear).contentShape(Rectangle())
                    .onContinuousHover { phase in
                        switch phase {
                        case .active(let point):
                            guard let plot = proxy.plotFrame,
                                  let date: Date = proxy.value(atX: point.x - geometry[plot].origin.x) else { hovered = nil; return }
                            let day = Calendar.current.startOfDay(for: date)
                            hovered = days.contains { $0.day == day } ? day : nil
                        case .ended:
                            hovered = nil
                        }
                    }
            }
        }
        .frame(height: Theme.historyChart)
        .accessibilityLabel(L("Claude Code'un günlük maliyeti, son 30 gün", "Claude Code's daily cost, last 30 days"))
    }

    /// The hovered day ("Nov 28 · $42.10 · 18.4M tokens · Opus 5.5 $30.00, Sonnet 4.5 $12.10"), or else the
    /// month's total and daily average.
    private func readout(_ days: [ClaudeUsage.Day]) -> String {
        if let hovered, let day = days.first(where: { $0.day == hovered }) {
            var parts = [Self.dayText(day.day), ClaudeUsage.dollars(day.total.cost)]
            if day.total.tokens.total > 0 { parts.append(ClaudeUsage.tokensText(day.total.tokens.total)) }
            let models = day.models.prefix(2).map { "\($0.name) \(ClaudeUsage.dollars($0.total.cost))" }
            if !models.isEmpty { parts.append(models.joined(separator: ", ")) }
            return parts.joined(separator: " · ")
        }
        let total = days.reduce(0) { $0 + $1.total.cost }
        let average = ClaudeUsage.dollars(total / Double(max(days.count, 1)))
        return L("30 günde \(ClaudeUsage.dollars(total)) · günde ort. \(average)",
                 "\(ClaudeUsage.dollars(total)) in 30 days · avg \(average) a day")
    }

    private static func dayText(_ date: Date) -> String {
        date.formatted(.dateTime.month(.abbreviated).day().locale(Format.locale))
    }

    /// Whole dollars on the axis ("$50"); cents only below one dollar.
    private static func axisDollars(_ value: Double) -> String {
        let number = Format.number(value, maxDigits: value < 1 && value > 0 ? 2 : 0)
        return L("\(number) $", "$\(number)")
    }
}
