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

/// What you chose in Settings: which book, in how many days, and how far you've read.
struct ReadingPlan: Codable, Equatable, Sendable {
    var family: String
    var days: Int
    /// Days read so far; the next one is today's reading, whatever the date (you go on where you left off).
    var done: Int
    var started: Date
    var lastRead: Date?

    var finished: Bool { done >= days }
}

@MainActor
@Observable
final class ReadingStore {
    static let shared = ReadingStore()
    static let lengths = [30, 60, 90, 180, 365]
    private static let reminderID = "reading-reminder"

    private(set) var plan: ReadingPlan?
    /// Today's portion and its label, worked out once the book is loaded.
    private(set) var portion: ReadingPortion?
    private(set) var label = ""
    @ObservationIgnored private var portions: [ReadingPortion] = []
    @ObservationIgnored private var portionsKey = ""

    init() {
        if let data = UserDefaults.standard.data(forKey: Prefs.readingPlan) {
            plan = try? JSONDecoder().decode(ReadingPlan.self, from: data)
        }
    }

    var family: BookID.Family? { plan.flatMap { BookID.Family(rawValue: $0.family) } }
    /// The downloaded file the plan reads from (the Tevrat and the İncil share the Bible's).
    var book: BookID? { family?.reading }

    /// "Day 12 of 30".
    var progress: String {
        guard let plan else { return "" }
        return plan.finished ? L("Tamamlandı", "Finished") : L("Gün \(plan.done + 1)/\(plan.days)", "Day \(plan.done + 1) of \(plan.days)")
    }

    var readToday: Bool { plan?.lastRead.map { Calendar.current.isDateInToday($0) } ?? false }

    func start(_ family: BookID.Family, days: Int) {
        save(ReadingPlan(family: family.rawValue, days: days, done: 0, started: Date(), lastRead: nil))
    }

    func stop() {
        save(nil)
    }

    func markRead() {
        guard var plan, !plan.finished else { return }
        plan.done += 1
        plan.lastRead = Date()
        save(plan)
    }

    /// Loads the book if needed and works out today's portion; call when the panel, window or Settings shows it.
    func refresh() async {
        guard let plan, let family, let id = book else { portion = nil; label = ""; return }
        guard let loaded = await BookStore.shared.load(family) else { portion = nil; label = ""; return }
        let key = "\(family.rawValue)/\(id.rawValue)/\(plan.days)"
        if key != portionsKey {
            portions = ReadingSplit.portions(ReadingSplit.weights(loaded), days: plan.days)
            portionsKey = key
        }
        let today = !plan.finished && portions.indices.contains(plan.done) ? portions[plan.done] : nil
        portion = today
        label = today?.label(in: loaded) ?? ""
        scheduleReminder()
    }

    private func save(_ plan: ReadingPlan?) {
        self.plan = plan
        if let plan, let data = try? JSONEncoder().encode(plan) {
            UserDefaults.standard.set(data, forKey: Prefs.readingPlan)
        } else {
            UserDefaults.standard.removeObject(forKey: Prefs.readingPlan)
        }
        Task { await refresh() }
        if plan == nil { scheduleReminder() }
    }

    // MARK: - Reminder

    /// One notification at the chosen hour on the next day you haven't read yet; reading moves it to tomorrow.
    func scheduleReminder(now: Date = Date()) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.reminderID])
        guard let plan, !plan.finished, Prefs.bool(Prefs.readingRemind),
              let when = Self.nextReminder(hour: Prefs.int(Prefs.readingRemindHour), readToday: readToday, now: now) else { return }
        let content = UNMutableNotificationContent()
        content.title = L("Bugünkü okuma", "Today's reading")
        content.body = label.isEmpty ? progress : "\(label) · \(progress)"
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
