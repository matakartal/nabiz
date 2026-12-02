// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation
import Observation
import UserNotifications

/// A verse in a book: chapter and verse as indexes into `Book.chapters` and its `verses`.
struct ReadingPosition: Codable, Equatable, Hashable, Sendable {
    let chapter: Int
    let verse: Int
}

/// One day's reading, start and end included.
struct ReadingPortion: Equatable, Sendable {
    let start: ReadingPosition
    let end: ReadingPosition

    /// "Bakara 1–40", "Bakara 250 – Âl-i İmrân 20", "Matta 5:1–20".
    func label(in book: Book) -> String {
        guard book.chapters.indices.contains(start.chapter), book.chapters.indices.contains(end.chapter) else { return "" }
        let first = book.chapters[start.chapter], last = book.chapters[end.chapter]
        guard first.verses.indices.contains(start.verse), last.verses.indices.contains(end.verse) else { return "" }
        // Bible chapters are named with their number ("Matta 5"), so verses follow a colon.
        let separator = first.ref == nil ? " " : ":"
        let from = first.verses[start.verse].n, to = last.verses[end.verse].n
        if start.chapter == end.chapter {
            let whole = start.verse == 0 && end.verse == first.verses.count - 1
            return whole ? first.name : "\(first.name)\(separator)\(from)–\(to)"
        }
        let startsWhole = start.verse == 0, endsWhole = end.verse == last.verses.count - 1
        let left = startsWhole ? first.name : "\(first.name)\(separator)\(from)"
        let right = endsWhole ? last.name : "\(last.name)\(separator)\(to)"
        return "\(left) – \(right)"
    }

    /// Every verse in it, in order, with the chapter it belongs to.
    func verses(in book: Book) -> [(chapter: Int, verse: Book.Verse)] {
        var result: [(Int, Book.Verse)] = []
        guard start.chapter <= end.chapter, book.chapters.indices.contains(end.chapter) else { return [] }
        for chapter in start.chapter...end.chapter {
            let verses = book.chapters[chapter].verses
            let from = chapter == start.chapter ? start.verse : 0
            let to = chapter == end.chapter ? end.verse : verses.count - 1
            guard from <= to, verses.indices.contains(from), verses.indices.contains(to) else { continue }
            for index in from...to { result.append((chapter, verses[index])) }
        }
        return result
    }
}

enum ReadingSplit {
    /// Splits a book into `days` portions of about the same amount of text, never cutting a verse and never leaving a
    /// day empty. `weights[chapter][verse]` is how long each verse is.
    static func portions(_ weights: [[Int]], days: Int) -> [ReadingPortion] {
        var flat: [ReadingPosition] = []
        var cumulative: [Int] = []
        var total = 0
        for (chapter, verses) in weights.enumerated() {
            for (verse, weight) in verses.enumerated() {
                total += max(1, weight)
                flat.append(ReadingPosition(chapter: chapter, verse: verse))
                cumulative.append(total)
            }
        }
        let count = min(max(1, days), flat.count)
        guard count > 0 else { return [] }
        var result: [ReadingPortion] = []
        var start = 0
        for day in 0..<count {
            let remaining = count - day - 1
            var end: Int
            if remaining == 0 {
                end = flat.count - 1
            } else {
                let target = Int((Double(total) * Double(day + 1) / Double(count)).rounded())
                end = cumulative.firstIndex { $0 >= target } ?? flat.count - 1
                // Leave at least one verse for every day still to come.
                end = min(max(end, start), flat.count - 1 - remaining)
            }
            result.append(ReadingPortion(start: flat[start], end: flat[end]))
            start = end + 1
        }
        return result
    }

    static func weights(_ book: Book) -> [[Int]] { book.chapters.map { $0.verses.map { $0.t.count } } }
}

/// What you chose in Settings: which book, in how many days, and how far you've read. One per book, so the Quran,
/// the Tevrat and the İncil can each be read at their own pace.
struct ReadingPlan: Codable, Equatable, Sendable {
    var family: String
    var days: Int
    /// Days read so far; the next one is today's reading, whatever the date (you go on where you left off).
    var done: Int
    var started: Date
    var lastRead: Date?

    var finished: Bool { done >= days }
    var book: BookID.Family? { BookID.Family(rawValue: family) }
    var readToday: Bool { lastRead.map { Calendar.current.isDateInToday($0) } ?? false }
}

@MainActor
@Observable
final class ReadingStore {
    static let shared = ReadingStore()
    static let lengths = [30, 60, 90, 180, 365]
    private static let reminderID = "reading-reminder"

    /// Every plan, in the books' order (Quran, Tevrat, İncil).
    private(set) var plans: [ReadingPlan] = []
    /// Each book's portion for today and its label, worked out once the book is loaded.
    private(set) var portions: [BookID.Family: ReadingPortion] = [:]
    private(set) var labels: [BookID.Family: String] = [:]
    @ObservationIgnored private var splits: [String: [ReadingPortion]] = [:]

    init() {
        if let data = UserDefaults.standard.data(forKey: Prefs.readingPlans),
           let list = try? JSONDecoder().decode([ReadingPlan].self, from: data) {
            plans = Self.sorted(list)
        } else if let data = UserDefaults.standard.data(forKey: Prefs.readingPlan),
                  let old = try? JSONDecoder().decode(ReadingPlan.self, from: data), old.book != nil {
            // A single plan from before there could be one per book.
            plans = [old]
        }
    }

    private static func sorted(_ list: [ReadingPlan]) -> [ReadingPlan] {
        func order(_ plan: ReadingPlan) -> Int { BookID.Family.allCases.firstIndex { $0.rawValue == plan.family } ?? 0 }
        return list.filter { $0.book != nil }.sorted { order($0) < order($1) }
    }

    // MARK: - One book's plan

    func plan(_ family: BookID.Family) -> ReadingPlan? { plans.first { $0.family == family.rawValue } }

    /// The plans still going, in the books' order.
    var active: [ReadingPlan] { plans.filter { !$0.finished } }

    /// "Day 12 of 30".
    func progress(_ family: BookID.Family) -> String {
        guard let plan = plan(family) else { return "" }
        return plan.finished ? L("Tamamlandı", "Finished") : L("Gün \(plan.done + 1)/\(plan.days)", "Day \(plan.done + 1) of \(plan.days)")
    }

    func readToday(_ family: BookID.Family) -> Bool { plan(family)?.readToday ?? false }
    func portion(_ family: BookID.Family) -> ReadingPortion? { portions[family] }
    func label(_ family: BookID.Family) -> String { labels[family] ?? "" }

    func start(_ family: BookID.Family, days: Int) {
        var list = plans.filter { $0.family != family.rawValue }
        list.append(ReadingPlan(family: family.rawValue, days: days, done: 0, started: Date(), lastRead: nil))
        save(list)
    }

    func stop(_ family: BookID.Family) {
        save(plans.filter { $0.family != family.rawValue })
    }

    func markRead(_ family: BookID.Family) {
        guard let index = plans.firstIndex(where: { $0.family == family.rawValue }), !plans[index].finished else { return }
        var list = plans
        list[index].done += 1
        list[index].lastRead = Date()
        save(list)
    }

    // MARK: - All plans together (the habit, the reminder)

    /// Some plan is still going.
    var plan: ReadingPlan? { active.first }

    /// Every plan still going has been read today.
    var readToday: Bool { !active.isEmpty && active.allSatisfy(\.readToday) }

    /// Marks today's reading done in every plan not read yet today (the reading habit's tick).
    func markRead() {
        for plan in active where !plan.readToday {
            if let family = plan.book { markRead(family) }
        }
    }

    /// Loads the books and works out each plan's portion; call when the panel, window or Settings shows them.
    func refresh() async {
        var newPortions: [BookID.Family: ReadingPortion] = [:]
        var newLabels: [BookID.Family: String] = [:]
        for plan in plans {
            guard let family = plan.book, let loaded = await BookStore.shared.load(family) else { continue }
            let key = "\(family.rawValue)/\(family.reading.rawValue)/\(plan.days)"
            let split = splits[key] ?? ReadingSplit.portions(ReadingSplit.weights(loaded), days: plan.days)
            splits[key] = split
            if !plan.finished, split.indices.contains(plan.done) {
                newPortions[family] = split[plan.done]
                newLabels[family] = split[plan.done].label(in: loaded)
            }
        }
        portions = newPortions
        labels = newLabels
        scheduleReminder()
    }

    private func save(_ list: [ReadingPlan]) {
        plans = Self.sorted(list)
        if let data = try? JSONEncoder().encode(plans) { UserDefaults.standard.set(data, forKey: Prefs.readingPlans) }
        UserDefaults.standard.removeObject(forKey: Prefs.readingPlan)
        Task { await refresh() }
        if plans.isEmpty { scheduleReminder() }
    }

    // MARK: - Reminder

    /// One notification at the chosen hour on the next day something is left, naming what; reading it all moves it to
    /// tomorrow.
    func scheduleReminder(now: Date = Date()) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.reminderID])
        guard !active.isEmpty, Prefs.bool(Prefs.readingRemind), Prefs.bool(Prefs.notificationsAll),
              let when = Self.nextReminder(hour: Prefs.int(Prefs.readingRemindHour), readToday: readToday, now: now) else { return }
        let content = UNMutableNotificationContent()
        content.title = L("Bugünkü okuma", "Today's reading")
        content.body = active.compactMap(\.book).map { family in
            let label = label(family)
            return label.isEmpty ? "\(family.title): \(progress(family))" : "\(family.title): \(label)"
        }.joined(separator: " · ")
        content.userInfo = ["open": Notifier.Open.komuta(.reading).value]
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: when)
        center.add(UNNotificationRequest(identifier: Self.reminderID, content: content,
                                         trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
    }

    /// Today at `hour` if that's still ahead and today isn't read; otherwise tomorrow at `hour`.
    nonisolated static func nextReminder(hour: Int, readToday: Bool, now: Date, calendar: Calendar = .current) -> Date? {
        let hour = min(max(hour, 0), 23)
        guard let todayAt = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: now) else { return nil }
        if !readToday && todayAt > now { return todayAt }
        return calendar.date(byAdding: .day, value: 1, to: todayAt)
    }
}
