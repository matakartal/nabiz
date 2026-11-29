// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import SwiftUI
import UserNotifications

/// A week at a glance — the seven days up to today, or any seven before them — worked out from what Komuta already
/// keeps: habits, the journal, meetings, spending, companies' work and decisions, and (for the latest week) the Mac
/// and Claude Code. Nothing is stored for it.
struct KomutaWeeklyPage: View {
    @State private var anchor = Date()
    private let calendar = Calendar.current

    private enum Card: Hashable { case habits, journal, meetings, money, companies, mac }

    var body: some View {
        // The seven days ending on `anchor`, so Sunday evening's report is the week just ending, whichever day weeks start on.
        let last = calendar.startOfDay(for: anchor)
        let days = (0..<7).reversed().compactMap { calendar.date(byAdding: .day, value: -$0, to: last) }
        let summary = WeekSummary(days: days, calendar: calendar)
        KomutaScroll {
            HStack(alignment: .center, spacing: Theme.Spacing.m) {
                ShellPageHeader(symbol: KomutaPage.weekly.symbol, title: KomutaPage.weekly.title, subtitle: range(days))
                HStack(spacing: BarButton.spacing) {
                    BarButton(symbol: "chevron.left", help: L("Önceki hafta", "Previous week")) { step(-1) }
                    BarButton(symbol: "chevron.right", help: L("Sonraki hafta", "Next week")) { step(1) }
                        .disabled(summary.isCurrent).opacity(summary.isCurrent ? 0.35 : 1)
                }
            }
            KomutaTiles {
                StatTile(label: L("Alışkanlıklar", "Habits"), value: summary.habitShare.map(Format.percent) ?? "—",
                         detail: L("\(summary.habitDone) / \(summary.habitPossible) gün", "\(summary.habitDone) of \(summary.habitPossible) days")) {}
                StatTile(label: L("Toplantı", "Meetings"), value: "\(summary.meetings.count)",
                         detail: summary.meetingTime > 0 ? CalendarLayout.duration(summary.meetingTime) : "") {}
                StatTile(label: L("Harcama", "Spent"), value: Format.money(summary.spent, LifeStore.shared.currency),
                         detail: summary.spentChange.map { L("geçen haftaya göre \($0)", "\($0) on last week") } ?? "") {}
                StatTile(label: L("Günlük", "Journal"), value: L("\(summary.journalDays) gün", "\(summary.journalDays) days"),
                         detail: summary.averageMood.map { L("ortalama ruh hâli \(Format.number($0, maxDigits: 1))/5", "average mood \(Format.number($0, maxDigits: 1))/5") } ?? "") {}
            }
            KomutaMasonry(items: cards(summary), most: 3) { card in
                switch card {
                case .habits: habitsCard(summary)
                case .journal: journalCard(summary)
                case .meetings: meetingsCard(summary)
                case .money: moneyCard(summary)
                case .companies: companiesCard(summary)
                case .mac: macCard
                }
            }
        }
    }

    private func cards(_ summary: WeekSummary) -> [Card] {
        var list: [Card] = []
        if !HabitStore.shared.habits.isEmpty { list.append(.habits) }
        if summary.journalDays > 0 { list.append(.journal) }
        if !summary.meetings.isEmpty { list.append(.meetings) }
        if summary.spent > 0 || summary.income > 0 { list.append(.money) }
        if !summary.tasksDone.isEmpty || !summary.decisions.isEmpty || !summary.nextWeek.isEmpty { list.append(.companies) }
        if summary.isCurrent { list.append(.mac) }
        return list
    }

    private func step(_ weeks: Int) {
        let next = calendar.date(byAdding: .day, value: 7 * weeks, to: anchor) ?? anchor
        anchor = min(next, Date())
    }

    private func range(_ days: [Date]) -> String {
        guard let first = days.first, let last = days.last else { return "" }
        let locale = Format.locale
        return "\(first.formatted(.dateTime.day().month(.abbreviated).locale(locale))) – \(last.formatted(.dateTime.day().month(.abbreviated).year().locale(locale)))"
    }

    // MARK: Cards

    private func habitsCard(_ summary: WeekSummary) -> some View {
        KomutaCard(L("Alışkanlıklar", "Habits")) {
            ForEach(HabitStore.shared.habits) { habit in
                let done = summary.days.filter { habit.done(on: $0) }.count
                PanelRow(icon: .symbol(habit.symbol), title: habit.title) { _ in
                    HStack(spacing: Theme.Spacing.s) {
                        HStack(spacing: Theme.dayGap) {
                            ForEach(summary.days, id: \.self) { day in
                                DaySquare(level: habit.done(on: day) ? 4 : day > Date() ? -1 : 0, size: Theme.dayCellSmall)
                            }
                        }
                        Value("\(done)/7", color: done >= 5 ? Theme.accent : Theme.textMuted)
                    }
                }
            }
        }
    }

    private func journalCard(_ summary: WeekSummary) -> some View {
        KomutaCard(L("Günlük", "Journal")) {
            ForEach(summary.days, id: \.self) { day in
                if let entry = LifeStore.shared.journal[HabitDays.key(day)] {
                    PanelRow(icon: .symbol(Self.moodSymbol(entry.mood)), title: entry.text.isEmpty ? "—" : entry.text) { _ in
                        Value(day.formatted(.dateTime.weekday(.abbreviated).locale(Format.locale)))
                    }
                    .help(entry.text)
                }
            }
        }
    }

    private func meetingsCard(_ summary: WeekSummary) -> some View {
        KomutaCard(L("Toplantılar", "Meetings"), summary: CalendarLayout.duration(summary.meetingTime)) {
            ForEach(summary.days, id: \.self) { day in
                let list = summary.meetings.filter { calendar.isDate($0.start, inSameDayAs: day) }
                if !list.isEmpty {
                    PanelRow(icon: .symbol("calendar"), title: day.formatted(.dateTime.weekday(.wide).locale(Format.locale)),
                             subtitle: list.prefix(3).map(\.title).joined(separator: ", ")) { _ in
                        Value("\(list.count)")
                    }
                }
            }
            if let busiest = summary.busiestDay {
                PanelRow(icon: .symbol("flame"), title: L("En yoğun gün", "Busiest day"), titleColor: Theme.textMuted) { _ in
                    Value(busiest.formatted(.dateTime.weekday(.wide).locale(Format.locale)))
                }
            }
        }
    }

    private func moneyCard(_ summary: WeekSummary) -> some View {
        let currency = LifeStore.shared.currency
        return KomutaCard(L("Para", "Money"), summary: Format.money(summary.spent, currency)) {
            ForEach(summary.byCategory.prefix(5), id: \.name) { item in
                PanelRow(icon: .none, title: item.name) { _ in Value(Format.money(item.amount, currency)) }
            }
            if summary.income > 0 {
                PanelRow(icon: .none, title: L("Gelir", "Income")) { _ in Value("+" + Format.money(summary.income, currency), color: Theme.accent) }
            }
        }
    }

    private func companiesCard(_ summary: WeekSummary) -> some View {
        KomutaCard(L("Şirketler", "Companies")) {
            ForEach(summary.tasksDone.prefix(6), id: \.title) { item in
                PanelRow(icon: .symbol("checkmark.circle"), title: item.title, subtitle: item.company) { _ in EmptyView() }
            }
            ForEach(summary.decisions.prefix(4), id: \.title) { item in
                PanelRow(icon: .symbol("checkmark.seal"), title: item.title, subtitle: item.company) { _ in EmptyView() }
            }
            ForEach(summary.nextWeek.prefix(4)) { notice in
                PanelRow(icon: .dot(Theme.warning.fill), title: notice.title,
                         subtitle: CompanyStore.shared.company(notice.company)?.name) { _ in
                    Value(CompanyDates.text(notice.due), color: Theme.warning.mark)
                }
            }
        }
    }

    private var macCard: some View {
        let history = UsageHistory.shared
        let week: TimeInterval = 7 * 86_400
        let cpu = average(history.points(.cpu, span: week, buckets: 168))
        let memory = average(history.points(.memory, span: week, buckets: 168))
        return KomutaCard(L("Mac ve yapay zekâ", "The Mac and AI")) {
            if let cpu { PanelRow(icon: .symbol("cpu"), title: L("Ortalama işlemci", "Average CPU")) { _ in Value(Format.percent(cpu / 100)) } }
            if let memory { PanelRow(icon: .symbol("memorychip"), title: L("Ortalama bellek", "Average memory")) { _ in Value(Format.percent(memory / 100)) } }
            if ClaudeUsageStore.isOn {
                PanelRow(icon: .symbol("sparkles"), title: L("Claude Code, 7 gün", "Claude Code, 7 days")) { _ in
                    Value(Format.money(ClaudeUsageStore.shared.week.cost, "USD"))
                }
            }
        }
    }

    private func average(_ points: [UsageHistory.Point]) -> Double? {
        points.isEmpty ? nil : points.map(\.value).reduce(0, +) / Double(points.count)
    }

    static func moodSymbol(_ mood: Int) -> String {
        ["circle.dashed", "cloud.bolt.rain", "cloud.rain", "cloud", "cloud.sun", "sun.max"][min(max(mood, 0), 5)]
    }
}

/// The numbers behind a week's report.
@MainActor
struct WeekSummary {
    let days: [Date]
    let isCurrent: Bool
    let habitDone: Int
    let habitPossible: Int
    let meetings: [CalendarEvent]
    let meetingTime: TimeInterval
    let busiestDay: Date?
    let spent: Double
    let income: Double
    let spentChange: String?
    let byCategory: [(name: String, amount: Double)]
    let journalDays: Int
    let averageMood: Double?
    let tasksDone: [(title: String, company: String)]
    let decisions: [(title: String, company: String)]
    let nextWeek: [CompanyNotice]

    var habitShare: Double? { habitPossible > 0 ? Double(habitDone) / Double(habitPossible) : nil }

    init(days: [Date], calendar: Calendar, now: Date = Date()) {
        self.days = days
        let start = days.first ?? now
        let end = calendar.date(byAdding: .day, value: 1, to: days.last ?? now) ?? now
        isCurrent = now >= start && now < end
        let inWeek: (Date) -> Bool = { $0 >= start && $0 < end }
        // Habits: days so far in the week (all seven for a past week).
        let counted = days.filter { $0 <= now }
        let habits = HabitStore.shared.habits
        habitPossible = habits.count * counted.count
        habitDone = habits.reduce(0) { total, habit in total + counted.filter { habit.done(on: $0) }.count }
        // Meetings: timed events from the calendar, when it's on.
        let agenda = CalendarAgenda.shared
        let events = Prefs.bool(Prefs.calendarEnabled) && agenda.authorized ? agenda.events(from: start, to: end).filter { !$0.allDay } : []
        meetings = events
        meetingTime = events.reduce(0) { $0 + $1.end.timeIntervalSince($1.start) }
        busiestDay = days.max { a, b in
            events.filter { calendar.isDate($0.start, inSameDayAs: a) }.count < events.filter { calendar.isDate($0.start, inSameDayAs: b) }.count
        }.flatMap { day in events.contains { calendar.isDate($0.start, inSameDayAs: day) } ? day : nil }
        // Money: this week against the one before.
        let life = LifeStore.shared
        let week = life.entries.filter { inWeek($0.date) }
        spent = week.filter { !$0.income }.reduce(0) { $0 + $1.amount }
        income = week.filter(\.income).reduce(0) { $0 + $1.amount }
        let previousStart = calendar.date(byAdding: .day, value: -7, to: start) ?? start
        let before = life.entries.filter { !$0.income && $0.date >= previousStart && $0.date < start }.reduce(0) { $0 + $1.amount }
        spentChange = before > 0 && spent > 0 ? (spent >= before ? "+" : "−") + Format.percent(abs(spent - before) / before) : nil
        var totals: [String: Double] = [:]
        for entry in week where !entry.income { totals[entry.category, default: 0] += entry.amount }
        byCategory = totals.map { (name: $0.key, amount: $0.value) }.sorted { $0.amount > $1.amount }
        // Journal.
        let entries = days.compactMap { life.journal[HabitDays.key($0)] }
        journalDays = entries.count
        let moods = entries.map(\.mood).filter { $0 > 0 }
        averageMood = moods.isEmpty ? nil : Double(moods.reduce(0, +)) / Double(moods.count)
        // Companies: work finished and decisions made this week, and what's due the next.
        let companies = CompanyStore.shared.companies
        tasksDone = companies.flatMap { company in company.tasks.compactMap { task in task.done.flatMap { inWeek($0) ? (task.title, company.name) : nil } } }
        decisions = companies.flatMap { company in company.decisions.filter { inWeek($0.date) }.map { ($0.text, company.name) } }
        nextWeek = isCurrent ? companies.flatMap { $0.notices(now: now, days: 7) }.sorted { $0.due < $1.due } : []
    }
}

/// A note on Sunday evening that the week's report is ready, when turned on in Settings → Komuta.
@MainActor
enum KomutaWeeklyReminder {
    private static let id = "komuta-weekly"

    static func update() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [id])
        guard Prefs.bool(Prefs.komutaWeekly) else { return }
        Notifier.shared.requestPermission(keepSetting: true)
        let content = UNMutableNotificationContent()
        content.title = L("Haftalık rapor", "Weekly report")
        content.body = L("Haftan hazır: alışkanlıklar, toplantılar, harcama ve şirketler. Komuta → Haftalık rapor.",
                         "Your week is ready: habits, meetings, spending and companies. Komuta → Weekly report.")
        // Sunday at 7 in the evening (weekday 1 is Sunday whatever the first day of the week is).
        let trigger = UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: 19, minute: 0, weekday: 1), repeats: true)
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }
}
