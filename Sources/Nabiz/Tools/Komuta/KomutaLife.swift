// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import SwiftUI

// MARK: - Journal

struct KomutaJournalPage: View {
    private let store = LifeStore.shared
    @State private var day = Calendar.current.startOfDay(for: Date())
    @State private var draft = JournalDay()
    /// Weeks of the grid that fit: kept as a count, so resizing redraws the grid only when it changes.
    @State private var weeks = 8

    var body: some View {
        let key = HabitDays.key(day)
        let isToday = Calendar.current.isDateInToday(day)
        KomutaScroll {
            ShellPageHeader(symbol: KomutaPage.journal.symbol, title: KomutaPage.journal.title, subtitle: subtitle)
            if !store.journal.isEmpty { tiles }
            KomutaCard(dayTitle) {
                HStack(spacing: Theme.Spacing.s) {
                    ForEach(1...5, id: \.self) { mood in
                        MoodButton(mood: mood, selected: draft.mood == mood) {
                            draft.mood = draft.mood == mood ? 0 : mood
                            store.setJournal(draft, on: key)
                        }
                    }
                    Text(verbatim: draft.mood > 0 ? MoodButton.title(draft.mood) : L("Nasıl hissettin?", "How did it feel?"))
                        .font(Theme.small).foregroundStyle(draft.mood > 0 ? Theme.text : Theme.textMuted)
                        .padding(.leading, Theme.Spacing.xs)
                    Spacer(minLength: 0)
                    if !isToday {
                        Button(L("Bugün", "Today")) { day = Calendar.current.startOfDay(for: Date()) }
                    }
                    BarButton(symbol: "chevron.left", help: L("Önceki gün", "Previous day")) { step(-1) }
                    BarButton(symbol: "chevron.right", help: L("Sonraki gün", "Next day")) { step(1) }
                        .disabled(isToday)
                        .opacity(isToday ? 0.4 : 1)
                }
                .padding(.horizontal, Theme.menuInset)
                .padding(.vertical, Theme.Spacing.xs)
                TextField(isToday ? L("Bugün nasıldı? Tek satır yeter.", "How was today? One line is enough.")
                                  : L("O gün nasıldı?", "How was that day?"), text: $draft.text, axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(Theme.body)
                    .lineLimit(2...8)
                    .padding(.horizontal, Theme.menuInset)
                    .padding(.vertical, Theme.Spacing.s)
                    .onChange(of: draft.text) { store.setJournal(draft, on: key) }
            }
            .background {
                // ⌘← and ⌘→ step through the days, as in the calendar.
                Group {
                    Button("") { step(-1) }.keyboardShortcut(.leftArrow, modifiers: .command)
                    Button("") { step(1) }.keyboardShortcut(.rightArrow, modifiers: .command)
                }
                .hidden()
            }
            KomutaCard(L("Son bir yıl", "The last year"), summary: yearSummary) {
                JournalGrid(journal: store.journal, weeks: weeks, picked: day) { picked in day = picked }
                    .fixedSize()
                .frame(maxWidth: .infinity)
                .padding(.horizontal, Theme.Spacing.m)
                .padding(.vertical, Theme.Spacing.s)
            }
            .onGeometryChange(for: Int.self) { HabitGrid.weeks(fitting: $0.size.width) } action: { weeks = $0 }
            let recent = store.journal.filter { !$0.value.text.isEmpty }.sorted { $0.key > $1.key }.prefix(14)
            if !recent.isEmpty {
                KomutaCard(L("Son yazdıkların", "What you wrote lately")) {
                    ForEach(Array(recent), id: \.key) { entry in
                        PanelRow(icon: .symbol(MoodButton.symbol(entry.value.mood)), title: entry.value.text, hoverable: true,
                                 action: { if let date = Self.date(entry.key) { day = date } }) { _ in
                            Value(Self.date(entry.key)?.formatted(.dateTime.day().month(.abbreviated).locale(Format.locale)) ?? entry.key)
                        }
                        .help(entry.value.text)
                    }
                }
            }
        }
        .onAppear { draft = store.journal[key] ?? JournalDay() }
        .onChange(of: day) { draft = store.journal[HabitDays.key(day)] ?? JournalDay() }
    }

    /// The streak, this month's days, how this month felt on average, and every day written.
    private var tiles: some View {
        let stats = JournalStats(store.journal)
        return KomutaTiles {
            StatTile(label: L("Seri", "Streak"), value: L("\(store.journalStreak()) gün", "\(store.journalStreak()) days"),
                     detail: L("en uzun \(stats.longest) gün", "longest \(stats.longest) days")) {}
            StatTile(label: L("Bu ay", "This month"), value: "\(stats.thisMonth)/\(stats.daysSoFar)",
                     detail: L("gün yazdın", "days written")) {}
            StatTile(label: L("Ruh hâli", "Mood"), value: stats.averageMood.map { MoodButton.title(Int($0.rounded())) } ?? "–",
                     detail: L("son 30 günün ortalaması", "average of the last 30 days")) {}
            StatTile(label: L("Hepsi", "All"), value: L("\(store.journal.count) gün", "\(store.journal.count) days"),
                     detail: stats.first.map { L("\($0) tarihinden beri", "since \($0)") } ?? "") {}
        }
    }

    private var yearSummary: String {
        let year = Calendar.current.date(byAdding: .year, value: -1, to: Date()).map { HabitDays.key($0) } ?? ""
        let count = store.journal.keys.filter { $0 > year }.count
        return L("\(count) gün yazdın", "\(count) days written")
    }

    /// A day back or forward; never past today.
    private func step(_ days: Int) {
        guard let next = Calendar.current.date(byAdding: .day, value: days, to: day),
              next <= Calendar.current.startOfDay(for: Date()) else { return }
        day = next
    }

    private var subtitle: String {
        let streak = store.journalStreak()
        return streak > 0 ? L("\(streak) gün üst üste yazdın · hepsi bu Mac'te, şifreli", "\(streak) days in a row · all on this Mac, encrypted")
            : L("Günde bir satır ve nasıl hissettiğin · bu Mac'te, şifreli", "A line a day and how it felt · on this Mac, encrypted")
    }

    private var dayTitle: String {
        if Calendar.current.isDateInToday(day) { return L("Bugün", "Today") }
        if Calendar.current.isDateInYesterday(day) { return L("Dün", "Yesterday") }
        return day.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Format.locale))
    }

    static func date(_ key: String) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return Calendar.current.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }
}

/// The journal's numbers, worked out from the days: kept apart so they can be tested with any day and calendar.
struct JournalStats {
    /// The longest run of days in a row written.
    var longest = 0
    /// Days written this month, and days of the month so far.
    var thisMonth = 0, daysSoFar = 0
    /// The mood over the last 30 days (1 hard … 5 great), counting only days with one; nil without any.
    var averageMood: Double?
    /// The first day written, as "3 Mar 2026".
    var first: String?

    init(_ journal: [String: JournalDay], today: Date = Date(), calendar: Calendar = .current) {
        let dates = journal.keys.compactMap { HabitDays.date(from: $0, calendar: calendar) }.sorted()
        var run = 0
        var last: Date?
        for date in dates {
            if let last, let next = calendar.date(byAdding: .day, value: 1, to: last), calendar.isDate(next, inSameDayAs: date) { run += 1 } else { run = 1 }
            longest = max(longest, run)
            last = date
        }
        let month = calendar.dateComponents([.year, .month], from: today)
        thisMonth = dates.filter { calendar.dateComponents([.year, .month], from: $0) == month }.count
        daysSoFar = calendar.component(.day, from: today)
        let since = calendar.date(byAdding: .day, value: -29, to: calendar.startOfDay(for: today)) ?? today
        let moods = journal.compactMap { key, day -> Int? in
            guard day.mood > 0, let date = HabitDays.date(from: key, calendar: calendar), date >= since else { return nil }
            return day.mood
        }
        averageMood = moods.isEmpty ? nil : Double(moods.reduce(0, +)) / Double(moods.count)
        first = dates.first?.formatted(.dateTime.day().month(.abbreviated).year().locale(Format.locale))
    }
}

/// "Hard ▢▢▢▢ Great" under the journal's year: what the shades mean.
private struct JournalLegend: View {
    var body: some View {
        HStack(spacing: Theme.dayGap) {
            Text(MoodButton.title(1)).font(Theme.small).foregroundStyle(Theme.textMuted)
                .padding(.trailing, Theme.Spacing.xs)
            ForEach(1...4, id: \.self) { DaySquare(level: $0) }
            Text(MoodButton.title(5)).font(Theme.small).foregroundStyle(Theme.textMuted)
                .padding(.leading, Theme.Spacing.xs)
        }
        .accessibilityHidden(true)
    }
}

/// A day's mood, 1 (hard) to 5 (great), as weather and as a word: the journal and the weekly report say it the same way.
enum JournalMood {
    static func symbol(_ mood: Int) -> String {
        switch mood {
        case 1: "cloud.bolt.rain"
        case 2: "cloud.rain"
        case 3: "cloud"
        case 4: "cloud.sun"
        case 5: "sun.max"
        default: "circle.dashed"
        }
    }

    static func title(_ mood: Int) -> String {
        switch mood {
        case 1: L("Zor", "Hard")
        case 2: L("Durgun", "Low")
        case 3: L("İdare eder", "Okay")
        case 4: L("İyi", "Good")
        default: L("Harika", "Great")
        }
    }
}

/// How a day felt, as weather: from a storm to sunshine.
private struct MoodButton: View {
    let mood: Int
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

    static func symbol(_ mood: Int) -> String { JournalMood.symbol(mood) }
    static func title(_ mood: Int) -> String { JournalMood.title(mood) }

    var body: some View {
        Button(action: action) {
            Image(systemName: Self.symbol(mood))
                .font(Theme.title)
                .foregroundStyle(selected ? Theme.accent : hovering ? Theme.text : Theme.textMuted)
                .frame(width: Theme.settingsHeaderIcon, height: Theme.settingsHeaderIcon)
                .background(selected ? Theme.hover : .clear, in: RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(Self.title(mood))
        .accessibilityLabel(Text(verbatim: Self.title(mood)))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// A year of days on the habits' grid, each square as dark as the day felt good; a click opens that day.
private struct JournalGrid: View {
    let journal: [String: JournalDay]
    let weeks: Int
    let picked: Date
    let pick: (Date) -> Void

    var body: some View {
        let calendar = Calendar.current
        DayGrid(weeks: weeks,
                level: { level(journal[HabitDays.key($0)]) },
                ring: { calendar.isDate($0, inSameDayAs: picked) ? Theme.text : calendar.isDateInToday($0) ? Theme.accent : nil },
                describe: { day in
                    let entry = journal[HabitDays.key(day)]
                    return day.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Format.locale))
                        + (entry.map { " · " + ($0.mood > 0 ? MoodButton.title($0.mood) : L("yazıldı", "written")) } ?? "")
                },
                tap: pick) {
            JournalLegend()
        }
    }

    /// Written without a mood: the lightest; then darker the better the day.
    private func level(_ entry: JournalDay?) -> Int {
        guard let entry else { return 0 }
        switch entry.mood {
        case 0, 1: return 1
        case 2, 3: return entry.mood == 2 ? 1 : 2
        case 4: return 3
        default: return 4
        }
    }
}
