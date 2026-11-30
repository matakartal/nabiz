// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import SwiftUI

// MARK: - Goals

struct KomutaGoalsPage: View {
    private let store = LifeStore.shared
    @State private var editing: LifeGoal?

    var body: some View {
        let goals = sorted
        KomutaScroll {
            HStack(alignment: .center, spacing: Theme.Spacing.m) {
                ShellPageHeader(symbol: KomutaPage.goals.symbol, title: KomutaPage.goals.title, subtitle: KomutaPage.goals.subtitle)
                Button(L("Hedef ekle…", "Add a goal…")) { editing = LifeGoal(title: "") }
            }
            if goals.isEmpty {
                KomutaEmpty(symbol: "target", title: L("Henüz hedef yok", "No goals yet"),
                            text: L("\"Yılda 24 kitap\", \"6 aylık acil durum fonu\" ya da bir alışkanlığın 100 günü: ilerlemeyi burada görürsün.",
                                    "\"24 books this year\", \"six months of savings\" or 100 days of a habit: see how far you've got here."),
                            button: L("Hedef ekle…", "Add a goal…")) { editing = LifeGoal(title: "") }
            } else {
                tiles(goals)
                KomutaMasonry(items: goals.map(\.goal.id), most: 3) { id in
                    if let item = goals.first(where: { $0.goal.id == id }) {
                        GoalCard(goal: item.goal, value: item.value, state: item.state) { editing = item.goal }
                    }
                }
            }
        }
        .sheet(item: $editing) { GoalSheet(goal: $0) }
    }

    private typealias Item = (goal: LifeGoal, value: Double, state: GoalProgress)

    /// Late and behind first, then the rest by deadline (none last), finished ones at the end.
    private var sorted: [Item] {
        let items: [Item] = store.goals.map { goal in
            let value = store.value(goal)
            return (goal, value, GoalProgress.state(goal, value: value))
        }
        func rank(_ state: GoalProgress) -> Int {
            switch state {
            case .overdue: 0
            case .behind: 1
            case .done: 3
            default: 2
            }
        }
        return items.enumerated().sorted { lhs, rhs in
            let (l, r) = (lhs.element, rhs.element)
            if rank(l.state) != rank(r.state) { return rank(l.state) < rank(r.state) }
            if l.goal.due != r.goal.due { return (l.goal.due ?? .distantFuture) < (r.goal.due ?? .distantFuture) }
            return lhs.offset < rhs.offset
        }.map(\.element)
    }

    @ViewBuilder
    private func tiles(_ goals: [Item]) -> some View {
        let active = goals.filter { $0.state != .done }
        let late = goals.filter { $0.state.needsAttention }
        let done = goals.count - active.count
        let average = active.isEmpty ? 1 : active.map { $0.goal.fraction($0.value) }.reduce(0, +) / Double(active.count)
        let next = active.compactMap { item in item.goal.due.map { (item.goal.title, $0) } }.min { $0.1 < $1.1 }
        KomutaTiles {
            StatTile(label: L("Süren", "Going"), value: "\(active.count)", detail: L("ortalama \(Format.percent(average))", "\(Format.percent(average)) on average")) {}
            StatTile(label: L("Geride", "Behind"), value: "\(late.count)", detail: late.first?.goal.title ?? L("hepsi yolunda", "all on track"),
                     valueColor: late.isEmpty ? Theme.text : Theme.warning.mark) {}
            StatTile(label: L("En yakın son tarih", "Next deadline"), value: next.map { GoalCard.shortDue($0.1) } ?? "–", detail: next?.0 ?? "") {}
            StatTile(label: L("Tamamlanan", "Done"), value: "\(done)", detail: L("\(goals.count) hedeften", "of \(goals.count) goals"),
                     valueColor: done > 0 ? Theme.accent : Theme.text) {}
        }
    }
}

/// A goal: how far, how much is left, and by when; whether it's on time and what a week takes; +1 and Edit for one
/// you move yourself.
private struct GoalCard: View {
    let goal: LifeGoal
    let value: Double
    let state: GoalProgress
    let edit: () -> Void
    private let store = LifeStore.shared

    var body: some View {
        let fraction = goal.fraction(value)
        let tint = state == .done ? Theme.accent : state.needsAttention ? Theme.warning.mark : Theme.textMuted
        KomutaCard(goal.title, summary: state == .done ? L("Tamamlandı", "Done") : Format.percent(fraction), summaryColor: tint) {
            VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                MeterBar(value: fraction, fill: state.needsAttention ? Theme.warning.mark : Theme.accent)
                    .frame(height: Theme.meter)
                HStack(alignment: .firstTextBaseline) {
                    Text(verbatim: "\(Self.number(value)) / \(Self.number(goal.target)) \(unit)")
                        .font(Theme.bodyStrong).monospacedDigit().foregroundStyle(Theme.text)
                    Spacer(minLength: Theme.Spacing.s)
                    if let due = goal.due, state != .done {
                        Text(verbatim: Self.dueText(due)).font(Theme.small).monospacedDigit().foregroundStyle(Theme.textMuted)
                    }
                }
                if let line = statusLine {
                    Text(verbatim: line).font(Theme.small).monospacedDigit().foregroundStyle(state.needsAttention || state == .done ? tint : Theme.textMuted)
                        .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, Theme.menuInset)
            .padding(.vertical, Theme.Spacing.xs)
            HStack(spacing: Theme.Spacing.m) {
                if state == .done {
                    EmptyView()
                } else if goal.habit == nil {
                    InlineButton("+1") { store.bump(goal.id) }
                    if value > 0 { InlineButton("−1") { store.bump(goal.id, by: -1) } }
                } else {
                    Text(L("alışkanlıktan sayılır", "counted from the habit")).font(Theme.small).foregroundStyle(Theme.textMuted)
                }
                Spacer(minLength: 0)
                InlineButton(L("Düzenle", "Edit"), action: edit)
            }
            .padding(.horizontal, Theme.menuInset)
            .frame(height: Theme.menuRow)
        }
    }

    /// The unit, or "days" for a goal counted from a habit.
    private var unit: String { goal.habit != nil && goal.unit.isEmpty ? L("gün", "days") : goal.unit }

    /// "On track · 1.5 books a week is enough", "At this pace, done 12 Mar · 3 books a week to make it",
    /// "3 days past the deadline", "10 books to go".
    private var statusLine: String? {
        let week = GoalProgress.perWeek(goal, value: value).map(rate)
        switch state {
        case .done:
            return L("Hedefe ulaştın", "You made it")
        case .overdue(let days):
            let left = "\(Self.number(goal.target - value)) \(unit)".trimmingCharacters(in: .whitespaces)
            return L("Son tarih \(days) gün önce geçti · \(left) kaldı", "Deadline passed \(days) \(days == 1 ? "day" : "days") ago · \(left) to go")
        case .onTrack:
            let pace = L("Bu hızla zamanında biter", "On track at this pace")
            return week.map { pace + L(" · \($0) yeter", " · \($0) will do") } ?? pace
        case .behind(let finish):
            let date = finish.formatted(.dateTime.day().month(.abbreviated).year().locale(Format.locale))
            let pace = L("Bu hızla \(date) biter", "At this pace, done \(date)")
            return week.map { pace + L(" · yetişmesi için \($0)", " · \($0) to make it") } ?? pace
        case .open:
            if let week { return L("Yetişmesi için \(week)", "\(week) to make it") }
            let left = "\(Self.number(max(goal.target - value, 0))) \(unit)".trimmingCharacters(in: .whitespaces)
            return L("\(left) kaldı", "\(left) to go")
        }
    }

    /// "haftada 2 kitap", or "ayda 1 aylık gider" when a week's share is under one.
    private func rate(_ perWeek: Double) -> String {
        let amount = perWeek < 1 ? perWeek * 30 / 7 : perWeek
        let text = "\(Self.number(amount)) \(unit)".trimmingCharacters(in: .whitespaces)
        return perWeek < 1 ? L("ayda \(text)", "\(text) a month") : L("haftada \(text)", "\(text) a week")
    }

    static func number(_ value: Double) -> String { Format.number(value, maxDigits: value.rounded() == value ? 0 : 1) }

    /// "in 5 days" when it's close, otherwise "31 Dec".
    static func shortDue(_ due: Date) -> String {
        let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: Date()), to: Calendar.current.startOfDay(for: due)).day ?? 0
        return days <= 14 ? CompanyDates.text(due) : due.formatted(.dateTime.day().month(.abbreviated).locale(Format.locale))
    }

    /// "in 5 days" when it's close, otherwise "due 31 Dec".
    static func dueText(_ due: Date) -> String {
        let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: Date()), to: Calendar.current.startOfDay(for: due)).day ?? 0
        if days <= 14 { return CompanyDates.text(due) }
        let date = due.formatted(.dateTime.day().month(.abbreviated).locale(Format.locale))
        return L("son tarih \(date)", "due \(date)")
    }
}

private struct GoalSheet: View {
    @State var goal: LifeGoal
    @State private var hasDue = false
    @State private var due = Date()
    private let store = LifeStore.shared
    private let habits = HabitStore.shared

    var body: some View {
        let exists = store.goals.contains { $0.id == goal.id }
        KomutaSheet(title: exists ? L("Hedefi düzenle", "Edit goal") : L("Yeni hedef", "New goal"), height: 420,
                    canSave: !goal.title.trimmingCharacters(in: .whitespaces).isEmpty && goal.target > 0,
                    delete: exists ? { store.removeGoal(goal.id) } : nil,
                    save: {
                        var saved = goal
                        saved.due = hasDue ? due : nil
                        store.setGoal(saved)
                    }) {
            TextField(L("Hedef", "Goal"), text: $goal.title, prompt: Text(L("Yılda 24 kitap", "24 books this year")))
            Picker(L("Sayılan", "Counted"), selection: $goal.habit) {
                Text(L("Elle (+1 ile)", "By hand (with +1)")).tag(UUID?.none)
                ForEach(habits.habits) { Text(verbatim: L("Alışkanlık: \($0.title)", "Habit: \($0.title)")).tag(Optional($0.id)) }
            }
            TextField(L("Hedeflenen", "Target"), value: $goal.target, format: .number)
            if goal.habit == nil {
                TextField(L("Şu an", "Now"), value: $goal.current, format: .number)
                TextField(L("Birim", "Unit"), text: $goal.unit, prompt: Text(L("kitap, kilo, ay…", "books, kg, months…")))
            }
            Toggle(L("Son tarihi var", "Has a deadline"), isOn: $hasDue)
            if hasDue { DatePicker(L("Son tarih", "Deadline"), selection: $due, displayedComponents: .date) }
        }
        .onAppear {
            hasDue = goal.due != nil
            due = goal.due ?? Calendar.current.date(byAdding: .month, value: 3, to: Date()) ?? Date()
        }
    }
}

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
                VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                    JournalGrid(journal: store.journal, weeks: weeks, picked: day) { picked in day = picked }
                    JournalLegend()
                }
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
            Spacer(minLength: 0)
            Text(MoodButton.title(1)).font(Theme.small).foregroundStyle(Theme.textMuted)
                .padding(.trailing, Theme.Spacing.xs)
            ForEach(1...4, id: \.self) { DaySquare(level: $0) }
            Text(MoodButton.title(5)).font(Theme.small).foregroundStyle(Theme.textMuted)
                .padding(.leading, Theme.Spacing.xs)
        }
        .accessibilityHidden(true)
    }
}

/// How a day felt, as weather: from a storm to sunshine.
private struct MoodButton: View {
    let mood: Int
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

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
        DayGrid(weeks: weeks) { day in
            let entry = journal[HabitDays.key(day)]
            Button { pick(day) } label: {
                DaySquare(level: level(entry))
                    .overlay {
                        if Calendar.current.isDate(day, inSameDayAs: picked) {
                            RoundedRectangle(cornerRadius: Theme.dayRadius, style: .continuous).strokeBorder(Theme.text, lineWidth: 1)
                        } else if Calendar.current.isDateInToday(day) {
                            RoundedRectangle(cornerRadius: Theme.dayRadius, style: .continuous).strokeBorder(Theme.accent, lineWidth: 1)
                        }
                    }
            }
            .buttonStyle(.plain)
            .help("\(day.formatted(.dateTime.weekday(.wide).day().month(.abbreviated).locale(Format.locale)))\(entry.map { " · " + ($0.mood > 0 ? MoodButton.title($0.mood) : L("yazıldı", "written")) } ?? "")")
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

// MARK: - Budget

struct KomutaBudgetPage: View {
    private let store = LifeStore.shared
    @State private var month = Date()
    @State private var adding: BudgetEntry?
    @State private var limiting: BudgetCategory?

    var body: some View {
        let entries = store.entries(in: month)
        let income = entries.filter(\.income).reduce(0) { $0 + $1.amount }
        let spent = entries.filter { !$0.income }.reduce(0) { $0 + $1.amount }
        KomutaScroll {
            HStack(alignment: .center, spacing: Theme.Spacing.m) {
                ShellPageHeader(symbol: KomutaPage.budget.symbol, title: KomutaPage.budget.title,
                                subtitle: month.formatted(.dateTime.month(.wide).year().locale(Format.locale)))
                HStack(spacing: BarButton.spacing) {
                    BarButton(symbol: "chevron.left", help: L("Önceki ay", "Previous month")) { step(-1) }
                    BarButton(symbol: "chevron.right", help: L("Sonraki ay", "Next month")) { step(1) }
                }
                Button(L("Ekle…", "Add…")) { adding = BudgetEntry(amount: 0, category: store.categories.first?.name ?? "") }
            }
            KomutaTiles {
                StatTile(label: L("Gelir", "Income"), value: Format.money(income, store.currency), detail: "") {}
                StatTile(label: L("Gider", "Spent"), value: Format.money(spent, store.currency),
                         detail: L("\(entries.filter { !$0.income }.count) harcama", "\(entries.filter { !$0.income }.count) payments")) {}
                StatTile(label: L("Kalan", "Left"), value: Format.money(income - spent, store.currency), detail: "",
                         valueColor: income - spent < 0 ? Theme.warning.mark : Theme.text) {}
            }
            KomutaMasonry(items: ["categories", "entries"], most: 2) { card in
                if card == "categories" {
                    KomutaCard(L("Kategoriler", "Categories")) {
                        ForEach(store.categories) { category in
                            CategoryRow(category: category, spent: store.spent(category.name, in: month), currency: store.currency) {
                                limiting = category
                            }
                        }
                        KomutaAddRow(placeholder: L("Kategori ekle…", "Add a category…")) { store.addCategory($0) }
                    }
                } else {
                    KomutaCard(L("Bu ayın hareketleri", "This month's entries"), summary: "\(entries.count)") {
                        if entries.isEmpty {
                            PanelRow(icon: .symbol("plus.circle"), title: L("Harcama ya da gelir ekle…", "Add spending or income…"), titleColor: Theme.textMuted,
                                     action: { adding = BudgetEntry(amount: 0, category: store.categories.first?.name ?? "") }) { _ in EmptyView() }
                        }
                        ForEach(entries) { entry in
                            PanelRow(icon: .symbol(entry.income ? "arrow.down.circle" : "arrow.up.circle"),
                                     title: entry.note.isEmpty ? entry.category : entry.note,
                                     subtitle: [entry.note.isEmpty ? nil : entry.category,
                                                entry.date.formatted(.dateTime.day().month(.abbreviated).locale(Format.locale))].compactMap { $0 }.joined(separator: " · "),
                                     hoverable: true, action: { adding = entry }) { hovering in
                                if hovering {
                                    InlineButton(L("Sil", "Delete"), role: .destructive) { store.removeEntry(entry.id) }
                                } else {
                                    Value((entry.income ? "+" : "−") + Format.money(entry.amount, store.currency),
                                          color: entry.income ? Theme.accent : Theme.text)
                                }
                            }
                        }
                    }
                }
            }
        }
        .sheet(item: $adding) { EntrySheet(entry: $0) }
        .sheet(item: $limiting) { LimitSheet(category: $0) }
    }

    private func step(_ months: Int) {
        month = Calendar.current.date(byAdding: .month, value: months, to: month) ?? month
    }
}

/// A category's month: what went on it against its limit, orange past 90%.
private struct CategoryRow: View {
    let category: BudgetCategory
    let spent: Double
    let currency: String
    let setLimit: () -> Void

    var body: some View {
        let fraction = category.limit.map { $0 > 0 ? spent / $0 : 0 } ?? 0
        PanelRow(icon: .none, title: category.name, hoverable: true, action: setLimit) { hovering in
            if hovering {
                InlineButton(category.limit == nil ? L("Sınır koy…", "Set a limit…") : L("Sınırı değiştir…", "Change the limit…"), action: setLimit)
            } else {
                HStack(spacing: Theme.Spacing.s) {
                    if category.limit != nil {
                        MeterBar(value: min(fraction, 1), fill: fraction > 0.9 ? Theme.warning.fill : Theme.accent)
                            .frame(width: Theme.komutaTile / 2, height: Theme.meter)
                    }
                    Value(category.limit.map { "\(Format.money(spent, currency)) / \(Format.money($0, currency))" } ?? Format.money(spent, currency),
                          color: fraction > 1 ? Theme.warning.mark : Theme.textMuted)
                }
            }
        }
    }
}

private struct EntrySheet: View {
    @State var entry: BudgetEntry
    private let store = LifeStore.shared

    var body: some View {
        let exists = store.entries.contains { $0.id == entry.id }
        KomutaSheet(title: exists ? L("Hareketi düzenle", "Edit entry") : L("Yeni hareket", "New entry"), height: 380,
                    canSave: entry.amount > 0 && !entry.category.isEmpty,
                    delete: exists ? { store.removeEntry(entry.id) } : nil,
                    save: { store.setEntry(entry) }) {
            Picker(L("Tür", "Kind"), selection: $entry.income) {
                Text(L("Gider", "Spending")).tag(false)
                Text(L("Gelir", "Income")).tag(true)
            }
            .pickerStyle(.segmented)
            TextField(L("Tutar (\(store.currency))", "Amount (\(store.currency))"), value: $entry.amount, format: .number)
            Picker(L("Kategori", "Category"), selection: $entry.category) {
                ForEach(store.categories) { Text(verbatim: $0.name).tag($0.name) }
                if !store.categories.contains(where: { $0.name == entry.category }) && !entry.category.isEmpty {
                    Text(verbatim: entry.category).tag(entry.category)
                }
            }
            TextField(L("Not", "Note"), text: $entry.note, prompt: Text(L("Ne için?", "What for?")))
            DatePicker(L("Tarih", "Date"), selection: $entry.date, displayedComponents: .date)
        }
    }
}

private struct LimitSheet: View {
    let category: BudgetCategory
    @State private var limit = 0.0
    @State private var hasLimit = true
    private let store = LifeStore.shared

    var body: some View {
        KomutaSheet(title: category.name, height: 240, save: { store.setLimit(hasLimit && limit > 0 ? limit : nil, for: category.name) }) {
            Toggle(L("Aylık sınır", "Monthly limit"), isOn: $hasLimit)
            if hasLimit {
                TextField(L("Sınır (\(store.currency))", "Limit (\(store.currency))"), value: $limit, format: .number)
            }
        }
        .onAppear {
            limit = category.limit ?? 0
            hasLimit = true
        }
    }
}
