// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import SwiftUI

/// Live Claude Code sessions: the ones waiting for you first, then the working ones, then the idle ones. Tapping one
/// brings its app forward.
struct ClaudeSessionSection: View {
    /// More than this and the rest fold under a "+N more" row.
    static let limit = 8
    @State private var showAll = false
    @AppStorage(Prefs.claudeUsage) private var usageOn = true

    /// The closed header: "2 waiting" when one needs you, else "3 working · $42 today".
    static func summary(_ sessions: [ClaudeSession], today: ClaudeUsageTotal?) -> (text: String, attention: Bool) {
        let base = ClaudeSessions.summary(sessions)
        guard !base.attention, let today else { return base }
        let cost = L("bugün \(ClaudeUsage.dollars(today.cost))", "\(ClaudeUsage.dollars(today.cost)) today")
        return (sessions.isEmpty ? cost : "\(base.text) · \(cost)", false)
    }

    var body: some View {
        if usageOn, let today = ClaudeUsageStore.shared.shownToday { ClaudeUsageRows(today: today) }
        let sessions = ClaudeSessionStore.shared.sessions
        let hidden = showAll ? 0 : max(sessions.count - Self.limit, 0)
        ForEach(sessions.prefix(sessions.count - hidden)) { ClaudeSessionRow(session: $0) }
        if hidden > 0 {
            PanelRow(icon: .symbol("ellipsis"), title: L("+\(hidden) daha", "+\(hidden) more"), titleColor: Theme.textMuted,
                     action: { showAll = true }) { _ in EmptyView() }
        }
    }
}

/// "● Ultra paket farkı  nabiz · Work      Needs you": one line; "Show" on hover.
private struct ClaudeSessionRow: View {
    let session: ClaudeSession

    var body: some View {
        let store = ClaudeSessionStore.shared
        let canShow = store.canShow(session)
        PanelRow(icon: .dot(dot), title: ClaudeSessions.title(session), subtitle: store.subtitle(session),
                 action: canShow ? { store.show(session) } : nil) { hovering in
            if hovering && canShow {
                InlineButton(L("Göster", "Show")) { store.show(session) }
            } else {
                Value(ClaudeSessions.statusText(session), color: session.status == .waiting ? Theme.warning.mark : Theme.textMuted)
            }
        }
        .help(tooltip)
    }

    private var dot: Color {
        switch session.status {
        case .waiting: Theme.warning.fill
        case .busy: Theme.accent
        case .idle: Theme.textMuted
        }
    }

    /// The full folder, where it runs and when it started.
    private var tooltip: String {
        var lines = [(session.cwd as NSString).abbreviatingWithTildeInPath]
        var origin = ClaudeSessions.entrypointName(session.entrypoint)
        if let started = session.startedAt {
            origin += " · " + L("\(Format.duration(Date().timeIntervalSince(started))) önce başladı",
                                "started \(Format.duration(Date().timeIntervalSince(started))) ago")
        }
        lines.append(origin)
        if session.configDir != ClaudeSessions.defaultDir {
            lines.append((session.configDir as NSString).abbreviatingWithTildeInPath)
        }
        if ClaudeUsageStore.isOn, let used = ClaudeUsageStore.shared.session(session.sessionID) {
            let text = "\(ClaudeUsage.tokensText(used.tokens.total)) · \(ClaudeUsage.dollars(used.cost))"
            lines.append(L("Bu oturum: \(text)", "This session: \(text)"))
        }
        return lines.joined(separator: "\n")
    }
}

/// "Today  18.4M tokens      $42.10" and "Last 7 days  most in nabiz      $310": what Claude Code used, at API prices.
/// The tooltips break it down by model, day and project.
private struct ClaudeUsageRows: View {
    let today: ClaudeUsageTotal

    var body: some View {
        let store = ClaudeUsageStore.shared
        PanelRow(icon: .symbol("chart.bar"), title: L("Bugün", "Today"), subtitle: ClaudeUsage.tokensText(today.tokens.total)) { _ in
            Value(ClaudeUsage.dollars(today.cost))
        }
        .help(todayHelp(store))
        let week = store.week
        let top = ClaudeUsage.grouped(store.records, from: ClaudeUsageStore.daysAgo(6)) { $0.project }.first
        PanelRow(icon: .symbol("calendar"), title: L("Son 7 gün", "Last 7 days"),
                 subtitle: top.map { L("en çok \($0.name)", "most in \($0.name)") }) { _ in
            if store.complete { Value(ClaudeUsage.dollars(week.cost)) } else { ProgressView().controlSize(.mini) }
        }
        .help(store.complete ? weekHelp(store) : L("Son 30 gün okunuyor…", "Reading the last 30 days…"))
    }

    private static let note = L("API liste fiyatıyla: aynı kullanım Claude API'de bu kadar tutardı. Abonelik bunu ayrıca ödemez.",
                                "At API list prices: what the same use would cost on the Claude API. A subscription doesn't pay this on top.")

    private func line(_ name: String, _ total: ClaudeUsageTotal) -> String {
        "\(name): \(ClaudeUsage.tokensText(total.tokens.total)) · \(ClaudeUsage.dollars(total.cost))"
    }

    private func todayHelp(_ store: ClaudeUsageStore) -> String {
        let start = Calendar.current.startOfDay(for: Date())
        var lines = [Self.note]
        lines += ClaudeUsage.grouped(store.records, from: start) { ClaudeUsage.modelName($0.model) }.prefix(4).map { line($0.name, $0.total) }
        let hour = ClaudeUsage.total(store.records, from: Date().addingTimeInterval(-3600))
        if hour.tokens.total > 0 { lines.append(line(L("Son 1 saat", "Last hour"), hour)) }
        if let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: start) {
            let total = ClaudeUsage.total(store.records, from: yesterday, to: start)
            if total.tokens.total > 0 { lines.append(line(L("Dün", "Yesterday"), total)) }
        }
        return lines.joined(separator: "\n")
    }

    private func weekHelp(_ store: ClaudeUsageStore) -> String {
        let style = Date.FormatStyle().weekday(.abbreviated).day().month(.abbreviated).locale(Format.locale)
        var lines = ClaudeUsage.byDay(store.records, count: 7).reversed().map { day in
            "\(day.day.formatted(style)): \(ClaudeUsage.dollars(day.total.cost))"
        }
        let projects = ClaudeUsage.grouped(store.records, from: ClaudeUsageStore.daysAgo(6)) { $0.project }.prefix(5)
        if !projects.isEmpty {
            lines.append(L("Projeler: ", "Projects: ") + projects.map { "\($0.name) \(ClaudeUsage.dollars($0.total.cost))" }.joined(separator: " · "))
        }
        let month = ClaudeUsage.total(store.records, from: ClaudeUsageStore.daysAgo(ClaudeUsage.days - 1))
        lines.append(line(L("Son 30 gün", "Last 30 days"), month))
        return lines.joined(separator: "\n")
    }
}
