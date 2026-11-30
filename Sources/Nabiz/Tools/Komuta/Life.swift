// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation
import Observation
import UserNotifications

/// Something you aim for: a number you move yourself ("24 books"), or the days you did a habit since you set it.
struct LifeGoal: Codable, Identifiable, Hashable, Sendable {
    var id = UUID()
    var title: String
    var target: Double = 10
    var current: Double = 0
    var unit = ""
    var due: Date?
    /// Counts the days this habit was done since the goal was made, instead of `current`.
    var habit: UUID?
    var created = Date()

    init(title: String) { self.title = title }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        target = try c.decodeIfPresent(Double.self, forKey: .target) ?? 10
        current = try c.decodeIfPresent(Double.self, forKey: .current) ?? 0
        unit = try c.decodeIfPresent(String.self, forKey: .unit) ?? ""
        due = try c.decodeIfPresent(Date.self, forKey: .due)
        habit = try c.decodeIfPresent(UUID.self, forKey: .habit)
        created = try c.decodeIfPresent(Date.self, forKey: .created) ?? Date()
    }

    /// How far, 0…1.
    func fraction(_ value: Double) -> Double { target > 0 ? min(max(value / target, 0), 1) : 0 }
}

/// Where a goal stands against its deadline, worked out from how fast it has moved since it was set.
enum GoalProgress: Equatable {
    case done
    /// No deadline, or nothing done yet to judge a pace by.
    case open
    case onTrack
    /// At this pace it finishes on `finish`, after the deadline.
    case behind(finish: Date)
    /// The deadline has passed `days` days ago and it isn't done.
    case overdue(days: Int)

    var needsAttention: Bool {
        switch self {
        case .behind, .overdue: true
        default: false
        }
    }

    static func state(_ goal: LifeGoal, value: Double, now: Date = Date(), calendar: Calendar = .current) -> GoalProgress {
        if goal.target > 0, value >= goal.target { return .done }
        guard let due = goal.due else { return .open }
        let today = calendar.startOfDay(for: now), dueDay = calendar.startOfDay(for: due)
        if today > dueDay { return .overdue(days: calendar.dateComponents([.day], from: dueDay, to: today).day ?? 0) }
        guard let finish = finish(goal, value: value, now: now, calendar: calendar) else { return .open }
        return calendar.startOfDay(for: finish) <= dueDay ? .onTrack : .behind(finish: finish)
    }

    /// The day it would be done if it keeps moving as fast as it has since it was set. Nil before anything is done.
    static func finish(_ goal: LifeGoal, value: Double, now: Date = Date(), calendar: Calendar = .current) -> Date? {
        guard value > 0, value < goal.target else { return nil }
        let days = max(now.timeIntervalSince(goal.created) / 86_400, 1)
        let left = (goal.target - value) / (value / days)
        guard left.isFinite, left < 365 * 100 else { return nil }
        return calendar.date(byAdding: .day, value: Int(left.rounded(.up)), to: now)
    }

    /// How much a week it takes from now to make the deadline (counting today); nil without one, once done or late.
    static func perWeek(_ goal: LifeGoal, value: Double, now: Date = Date(), calendar: Calendar = .current) -> Double? {
        guard let due = goal.due, value < goal.target else { return nil }
        let today = calendar.startOfDay(for: now), dueDay = calendar.startOfDay(for: due)
        guard let days = calendar.dateComponents([.day], from: today, to: dueDay).day, days >= 0 else { return nil }
        return (goal.target - value) / Double(days + 1) * 7
    }
}

enum LifeRepeat: String, Codable, CaseIterable, Identifiable, Sendable {
    case none, monthly, yearly

    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: L("Bir kez", "Once")
        case .monthly: L("Her ay", "Every month")
        case .yearly: L("Her yıl", "Every year")
        }
    }
}

enum LifeDateKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case subscription, bill, tax, domain, birthday, other

    var id: String { rawValue }

    var title: String {
        switch self {
        case .subscription: L("Abonelik", "Subscription")
        case .bill: L("Fatura", "Bill")
        case .tax: L("Vergi", "Tax")
        case .domain: L("Alan adı", "Domain")
        case .birthday: L("Doğum günü", "Birthday")
        case .other: L("Diğer", "Other")
        }
    }

    var symbol: String {
        switch self {
        case .subscription: "arrow.triangle.2.circlepath"
        case .bill: "doc.text"
        case .tax: "building.columns"
        case .domain: "globe"
        case .birthday: "gift"
        case .other: "calendar.badge.clock"
        }
    }
}

/// A date to keep in mind: a subscription renewing, a bill, a tax return, a domain running out, a birthday.
struct LifeDate: Codable, Identifiable, Hashable, Sendable {
    var id = UUID()
    var title: String
    var date: Date
    var repeats: LifeRepeat = .none
    var kind: LifeDateKind = .other
    var amount: Double?
    /// Days before to be reminded; 0 for none.
    var remindDays = 3
    /// The company it belongs to, if any.
    var company: UUID?

    init(title: String, date: Date) {
        self.title = title
        self.date = date
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        date = try c.decodeIfPresent(Date.self, forKey: .date) ?? Date()
        repeats = try c.decodeIfPresent(LifeRepeat.self, forKey: .repeats) ?? .none
        kind = try c.decodeIfPresent(LifeDateKind.self, forKey: .kind) ?? .other
        amount = try c.decodeIfPresent(Double.self, forKey: .amount)
        remindDays = try c.decodeIfPresent(Int.self, forKey: .remindDays) ?? 3
        company = try c.decodeIfPresent(UUID.self, forKey: .company)
    }

    /// The next time it comes round on or after `now`'s day; a one-off date stays where it is, even when past.
    func next(after now: Date = Date(), calendar: Calendar = .current) -> Date {
        let today = calendar.startOfDay(for: now)
        guard repeats != .none, calendar.startOfDay(for: date) < today else { return date }
        let unit: Calendar.Component = repeats == .monthly ? .month : .year
        var step = 1
        var candidate = date
        while calendar.startOfDay(for: candidate) < today, step < 1200 {
            candidate = calendar.date(byAdding: unit, value: step, to: date) ?? candidate
            step += 1
        }
        return candidate
    }

    /// What it costs a month: monthly amounts as they are, yearly ones spread over twelve.
    var monthly: Double {
        guard let amount else { return 0 }
        switch repeats {
        case .monthly: return amount
        case .yearly: return amount / 12
        case .none: return 0
        }
    }
}

/// A day in the journal: one line and how it felt (1 heavy … 5 great; 0 not said).
struct JournalDay: Codable, Hashable, Sendable {
    var text = ""
    var mood = 0
}

struct BudgetEntry: Codable, Identifiable, Hashable, Sendable {
    var id = UUID()
    var date = Date()
    var amount: Double
    var income = false
    var category: String
    var note = ""
}

struct BudgetCategory: Codable, Identifiable, Hashable, Sendable {
    var id: String { name }
    var name: String
    /// What may go on it each month; nil for no limit.
    var limit: Double?
}

/// Something in your life that needs you soon: a date coming round, or a budget category past its limit.
struct LifeNotice: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let detail: String
    let due: Date
    let symbol: String
}

/// Goals, dates, the journal and the budget, kept encrypted on disk with the clipboard history's Keychain key.
@MainActor
@Observable
final class LifeStore {
    static let shared = LifeStore()
    private(set) var goals: [LifeGoal] = []
    private(set) var dates: [LifeDate] = []
    /// By day, "2026-11-29".
    private(set) var journal: [String: JournalDay] = [:]
    private(set) var entries: [BudgetEntry] = []
    private(set) var categories: [BudgetCategory] = []
    private(set) var currency = Prefs.string(Prefs.baseCurrency).isEmpty ? Prefs.defaultBaseCurrency : Prefs.string(Prefs.baseCurrency)
    @ObservationIgnored private let box = SealedBox<Saved>(file: "komuta-life.sealed", label: L("Hayat", "Life"))
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    /// Off for tests and screenshots, which shouldn't touch what you saved.
    static var persists = true
    private(set) static var started = false

    /// Something was saved before, so there are reminders to set again (without reading the Keychain otherwise).
    static var hasSaved: Bool {
        FileManager.default.fileExists(atPath: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Nabiz").appendingPathComponent("komuta-life.sealed").path)
    }

    struct Saved: Codable, Sendable {
        var version = 1
        var goals: [LifeGoal] = []
        var dates: [LifeDate] = []
        var journal: [String: JournalDay] = [:]
        var entries: [BudgetEntry] = []
        var categories: [BudgetCategory] = []
        var currency: String?

        init() {}

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            goals = try c.decodeIfPresent([LifeGoal].self, forKey: .goals) ?? []
            dates = try c.decodeIfPresent([LifeDate].self, forKey: .dates) ?? []
            journal = try c.decodeIfPresent([String: JournalDay].self, forKey: .journal) ?? [:]
            entries = try c.decodeIfPresent([BudgetEntry].self, forKey: .entries) ?? []
            categories = try c.decodeIfPresent([BudgetCategory].self, forKey: .categories) ?? []
            currency = try c.decodeIfPresent(String.self, forKey: .currency)
        }
    }

    init() {
        Self.started = true
        if Self.persists, let saved = box.load() {
            goals = saved.goals
            dates = saved.dates
            journal = saved.journal
            entries = saved.entries
            categories = saved.categories
            if let currency = saved.currency { self.currency = currency }
        }
        if categories.isEmpty { categories = Self.starterCategories }
    }

    static var starterCategories: [BudgetCategory] {
        [L("Market", "Groceries"), L("Kira", "Rent"), L("Faturalar", "Bills"), L("Ulaşım", "Transport"), L("Yemek", "Eating out"),
         L("Eğlence", "Fun"), L("Sağlık", "Health"), L("Diğer", "Other")].map { BudgetCategory(name: $0) }
    }

    // MARK: Changes

    func setGoal(_ goal: LifeGoal) { upsert(&goals, goal); changed() }
    func removeGoal(_ id: UUID) { goals.removeAll { $0.id == id }; changed() }
    func bump(_ id: UUID, by step: Double = 1) {
        guard let index = goals.firstIndex(where: { $0.id == id }) else { return }
        goals[index].current = max(goals[index].current + step, 0)
        changed()
    }

    func setDate(_ date: LifeDate) { upsert(&dates, date); changed(); scheduleReminders() }
    func removeDate(_ id: UUID) { dates.removeAll { $0.id == id }; changed(); scheduleReminders() }

    func setJournal(_ day: JournalDay, on key: String) {
        if day.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && day.mood == 0 { journal[key] = nil } else { journal[key] = day }
        changed()
    }

    func setEntry(_ entry: BudgetEntry) { upsert(&entries, entry); changed() }
    func removeEntry(_ id: UUID) { entries.removeAll { $0.id == id }; changed() }

    func setLimit(_ limit: Double?, for category: String) {
        if let index = categories.firstIndex(where: { $0.name == category }) {
            categories[index].limit = limit
        } else {
            categories.append(BudgetCategory(name: category, limit: limit))
        }
        changed()
    }

    func addCategory(_ name: String) {
        let clean = name.trimmingCharacters(in: .whitespaces)
        guard !clean.isEmpty, !categories.contains(where: { $0.name == clean }) else { return }
        categories.append(BudgetCategory(name: clean))
        changed()
    }

    func setCurrency(_ code: String) { currency = code; changed() }

    private func upsert<T: Identifiable>(_ list: inout [T], _ item: T) {
        if let index = list.firstIndex(where: { $0.id == item.id }) { list[index] = item } else { list.append(item) }
    }

    // MARK: Reading

    /// A goal's value now: its own number, or the days its habit was done since the goal was set.
    func value(_ goal: LifeGoal) -> Double {
        guard let id = goal.habit, let habit = HabitStore.shared.habits.first(where: { $0.id == id }) else { return goal.current }
        let since = HabitDays.key(goal.created)
        return Double(habit.days.filter { $0.key >= since && $0.value >= max(habit.goal, 1) }.count)
    }

    /// Dates by when they next come round, soonest first.
    func upcoming(now: Date = Date()) -> [(date: LifeDate, next: Date)] {
        dates.map { ($0, $0.next(after: now)) }.sorted { $0.1 < $1.1 }
    }

    /// The month's entries, newest first.
    func entries(in month: Date, calendar: Calendar = .current) -> [BudgetEntry] {
        entries.filter { calendar.isDate($0.date, equalTo: month, toGranularity: .month) }.sorted { $0.date > $1.date }
    }

    func spent(_ category: String, in month: Date) -> Double {
        entries(in: month).filter { !$0.income && $0.category == category }.reduce(0) { $0 + $1.amount }
    }

    /// What repeats each month from the dates with an amount (subscriptions, bills), yearly ones spread over twelve.
    var fixedMonthly: Double { dates.reduce(0) { $0 + $1.monthly } }

    /// Days in a row with a journal line, up to today (today not written yet doesn't break it).
    func journalStreak(today: Date = Date(), calendar: Calendar = .current) -> Int {
        var day = calendar.startOfDay(for: today)
        if journal[HabitDays.key(day, calendar: calendar)] == nil, let yesterday = calendar.date(byAdding: .day, value: -1, to: day) { day = yesterday }
        var count = 0
        while journal[HabitDays.key(day, calendar: calendar)] != nil, count < 3660 {
            count += 1
            guard let before = calendar.date(byAdding: .day, value: -1, to: day) else { break }
            day = before
        }
        return count
    }

    /// Dates within their reminder window (or due today), and categories past their limit this month.
    func notices(now: Date = Date(), calendar: Calendar = .current) -> [LifeNotice] {
        let today = calendar.startOfDay(for: now)
        var list: [LifeNotice] = []
        for (date, next) in upcoming(now: now) {
            let days = calendar.dateComponents([.day], from: today, to: calendar.startOfDay(for: next)).day ?? 0
            guard days <= max(date.remindDays, 0), days >= -1 else { continue }
            let money = date.amount.map { Format.money($0, currency) }
            list.append(LifeNotice(id: "date:\(date.id)", title: date.title, detail: [date.kind.title, money].compactMap { $0 }.joined(separator: " · "),
                                   due: next, symbol: date.kind.symbol))
        }
        for category in categories {
            guard let limit = category.limit, limit > 0 else { continue }
            let spent = spent(category.name, in: now)
            guard spent > limit else { continue }
            list.append(LifeNotice(id: "budget:\(category.name)", title: L("\(category.name) bütçesi aşıldı", "\(category.name) is over budget"),
                                   detail: "\(Format.money(spent, currency)) / \(Format.money(limit, currency))", due: now, symbol: "chart.pie"))
        }
        return list.sorted { $0.due < $1.due }
    }

    // MARK: Reminders

    /// A notification at 9 the given number of days before each date, and on the day; set again on every change.
    func scheduleReminders(now: Date = Date()) {
        guard Self.persists else { return }
        let center = UNUserNotificationCenter.current()
        let list = upcoming(now: now)
        Task {
            let old = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix("komuta-date-") }
            center.removePendingNotificationRequests(withIdentifiers: old)
            guard list.contains(where: { $0.date.remindDays > 0 }) else { return }
            Notifier.shared.requestPermission(keepSetting: true)
            for (date, next) in list where date.remindDays > 0 {
                for (suffix, offset) in [("before", -date.remindDays), ("day", 0)] {
                    guard let day = Calendar.current.date(byAdding: .day, value: offset, to: next),
                          let when = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: day), when > now else { continue }
                    let content = UNMutableNotificationContent()
                    content.title = date.title
                    content.body = offset == 0 ? L("Bugün", "Today") : L("\(date.remindDays) gün sonra", "In \(date.remindDays) days")
                    if let amount = date.amount { content.body += " · " + Format.money(amount, currency) }
                    let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: when)
                    try? await center.add(UNNotificationRequest(identifier: "komuta-date-\(date.id)-\(suffix)", content: content,
                                                                trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
                }
            }
        }
    }

    // MARK: Saving

    private func changed() {
        guard Self.persists else { return }
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled, let self else { return }
            box.save(snapshot)
        }
    }

    func saveNow() {
        saveTask?.cancel()
        guard Self.persists else { return }
        box.save(snapshot, waiting: true)
    }

    private var snapshot: Saved {
        var saved = Saved()
        saved.goals = goals
        saved.dates = dates
        saved.journal = journal
        saved.entries = entries
        saved.categories = categories
        saved.currency = currency
        return saved
    }

    /// Made-up goals, dates, days and spending for screenshots (`--demo-life`); never saved.
    func showDemo(now: Date = Date()) {
        Self.persists = false
        let calendar = Calendar.current
        let day: (Int) -> Date = { calendar.date(byAdding: .day, value: $0, to: now) ?? now }
        var books = LifeGoal(title: L("Yılda 24 kitap", "24 books this year"))
        books.target = 24
        books.current = 22
        books.unit = L("kitap", "books")
        books.due = calendar.date(from: DateComponents(year: calendar.component(.year, from: now), month: 12, day: 31))
        var fund = LifeGoal(title: L("Acil durum fonu", "Emergency fund"))
        fund.target = 6
        fund.current = 4
        fund.unit = L("aylık gider", "months of costs")
        fund.created = day(-240)
        fund.due = day(60)
        books.created = calendar.date(from: DateComponents(year: calendar.component(.year, from: now), month: 1, day: 1)) ?? day(-300)
        var run = LifeGoal(title: L("Yarı maraton", "Half marathon"))
        run.target = 21
        run.current = 21
        run.unit = "km"
        goals = [books, fund, run]
        var netflix = LifeDate(title: "Netflix", date: day(2))
        netflix.kind = .subscription
        netflix.repeats = .monthly
        netflix.amount = 229.99
        var domain = LifeDate(title: "example.com", date: day(41))
        domain.kind = .domain
        domain.repeats = .yearly
        domain.amount = 480
        var tax = LifeDate(title: L("Gelir vergisi", "Income tax"), date: day(9))
        tax.kind = .tax
        var mom = LifeDate(title: L("Annemin doğum günü", "Mum's birthday"), date: day(16))
        mom.kind = .birthday
        mom.repeats = .yearly
        mom.remindDays = 7
        dates = [netflix, domain, tax, mom]
        let lines = [L("Erken kalktım, yürüyüş iyi geldi.", "Up early, the walk did me good."), L("Yoğun gün, ama iş bitti.", "A busy day, but it got done."),
                     L("Ailece akşam yemeği.", "Dinner with the family.")]
        for offset in 0..<120 where offset % 4 != 3 {
            journal[HabitDays.key(day(-offset))] = JournalDay(text: lines[offset % lines.count], mood: [4, 3, 5, 2, 4][offset % 5])
        }
        entries = [BudgetEntry(date: day(-1), amount: 1_250, category: L("Market", "Groceries"), note: L("Haftalık alışveriş", "Weekly shop")),
                   BudgetEntry(date: day(-3), amount: 18_000, category: L("Kira", "Rent")),
                   BudgetEntry(date: day(-4), amount: 640, category: L("Yemek", "Eating out"), note: L("Akşam yemeği", "Dinner")),
                   BudgetEntry(date: day(-6), amount: 950, category: L("Faturalar", "Bills"), note: L("Elektrik", "Electricity")),
                   BudgetEntry(date: day(-8), amount: 65_000, income: true, category: L("Maaş", "Salary"))]
        categories = Self.starterCategories
        setLimitInMemory(4_000, L("Market", "Groceries"))
        setLimitInMemory(500, L("Yemek", "Eating out"))
        currency = "TRY"
    }

    private func setLimitInMemory(_ limit: Double, _ name: String) {
        if let index = categories.firstIndex(where: { $0.name == name }) { categories[index].limit = limit }
    }
}

/// A Codable value kept encrypted in Application Support/Nabiz with the clipboard history's Keychain key, written
/// one at a time and in order off the main thread. A file it can't open is moved aside, never written over.
@MainActor
final class SealedBox<Value: Codable & Sendable> {
    private let file: URL
    private let label: String
    private let queue: DispatchQueue
    /// Saving waits until what was saved before has been read (or there was nothing).
    private(set) var ready = false

    init(file name: String, label: String) {
        file = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Nabiz").appendingPathComponent(name)
        self.label = label
        queue = DispatchQueue(label: "nabiz.sealed.\(name)", qos: .utility)
    }

    func load() -> Value? {
        guard let sealed = try? Data(contentsOf: file) else { ready = true; return nil }
        guard ClipVault.key != nil else {
            Log.storage.error("\(self.file.lastPathComponent, privacy: .public): the Keychain key couldn't be read; not saving until it can")
            return nil
        }
        if let data = ClipVault.open(sealed), let value = try? JSONDecoder().decode(Value.self, from: data) {
            ready = true
            return value
        }
        if let copy = SafeFile.setAside(file) {
            SafeFile.tellKeptAside(label, at: copy)
            ready = true
        }
        return nil
    }

    func save(_ value: Value, waiting: Bool = false) {
        guard ready, ClipVault.key != nil, let data = try? JSONEncoder().encode(value), let sealed = ClipVault.seal(data) else { return }
        let file = file
        let job: @Sendable () -> Void = {
            try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            do {
                try sealed.write(to: file, options: [.atomic, .completeFileProtection])
            } catch {
                Log.storage.error("\(file.lastPathComponent, privacy: .public) couldn't be saved: \(error.localizedDescription, privacy: .public)")
            }
        }
        if waiting { queue.sync(execute: job) } else { queue.async(execute: job) }
    }
}
