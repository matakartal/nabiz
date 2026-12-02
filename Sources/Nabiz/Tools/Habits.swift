// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation
import Observation
import UserNotifications

/// Something you want to do every day: a name, an icon, how many times a day, and what you did on each day.
struct Habit: Codable, Identifiable, Equatable, Sendable {
    enum Kind: String, Codable, Sendable {
        /// Ticked by hand.
        case custom
        /// Follows the reading plan: Done there ticks it, and ticking it moves the plan on.
        case reading
    }

    var id = UUID()
    var name: String
    var symbol: String
    /// Times a day that count as done (8 glasses of water); 1 for most.
    var goal = 1
    var kind = Kind.custom
    var created = Date()
    /// Day ("2026-11-29", in the Mac's calendar) → times done that day. Days with nothing aren't stored.
    var days: [String: Int] = [:]

    /// The name, or "Untitled" while it's been cleared in Settings.
    var title: String {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? L("Adsız", "Untitled") : name
    }

    func count(on day: Date, calendar: Calendar = .current) -> Int { days[HabitDays.key(day, calendar: calendar)] ?? 0 }
    func done(on day: Date, calendar: Calendar = .current) -> Bool { count(on: day, calendar: calendar) >= max(goal, 1) }
}

/// The date arithmetic behind the grid and the streaks, kept apart so it can be tested with any calendar and day.
enum HabitDays {
    /// "2026-11-29" for the day `date` falls on in `calendar`.
    static func key(_ date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// Days in a row done up to today. Today not done yet doesn't break it: the streak still counts up to yesterday,
    /// because the day isn't over.
    static func streak(_ habit: Habit, today: Date = Date(), calendar: Calendar = .current) -> Int {
        var day = calendar.startOfDay(for: today)
        if !habit.done(on: day, calendar: calendar) {
            guard let yesterday = calendar.date(byAdding: .day, value: -1, to: day) else { return 0 }
            day = yesterday
        }
        var count = 0
        while habit.done(on: day, calendar: calendar) {
            count += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: day) else { break }
            day = previous
        }
        return count
    }

    /// The longest run of days in a row ever done.
    static func longest(_ habit: Habit, calendar: Calendar = .current) -> Int {
        let goal = max(habit.goal, 1)
        let dates = habit.days.filter { $0.value >= goal }.keys.compactMap { date(from: $0, calendar: calendar) }.sorted()
        var best = 0, run = 0
        var last: Date?
        for date in dates {
            if let last, let next = calendar.date(byAdding: .day, value: 1, to: last), calendar.isDate(next, inSameDayAs: date) {
                run += 1
            } else {
                run = 1
            }
            best = max(best, run)
            last = date
        }
        return best
    }

    /// Days on which the goal was reached.
    static func total(_ habit: Habit) -> Int { habit.days.values.filter { $0 >= max(habit.goal, 1) }.count }

    /// How often the goal was reached over the last `days` days, in percent: counted from the day the habit started
    /// (or the first day filled in, if earlier), and today only once it's done, since the day isn't over.
    /// Nil while there's no day to count yet.
    static func rate(_ habit: Habit, days: Int = 30, today: Date = Date(), calendar: Calendar = .current) -> Int? {
        let today = calendar.startOfDay(for: today)
        let firstFilled = habit.days.keys.compactMap { date(from: $0, calendar: calendar) }.min()
        let started = calendar.startOfDay(for: min(habit.created, firstFilled ?? habit.created))
        guard days > 0, let windowStart = calendar.date(byAdding: .day, value: -(days - 1), to: today) else { return nil }
        var day = max(windowStart, started)
        var counted = 0, done = 0
        while day <= today {
            let isDone = habit.done(on: day, calendar: calendar)
            if day < today || isDone {
                counted += 1
                if isDone { done += 1 }
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        guard counted > 0 else { return nil }
        return Int((Double(done) / Double(counted) * 100).rounded())
    }

    static func date(from key: String, calendar: Calendar = .current) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    /// How dark a day's square is, GitHub-style: 0 for nothing, 4 for the goal reached, 1–3 on the way there.
    static func level(count: Int, goal: Int) -> Int {
        guard count > 0 else { return 0 }
        let goal = max(goal, 1)
        guard count < goal else { return 4 }
        return min(3, max(1, Int((Double(count) / Double(goal) * 4).rounded(.down))))
    }

    /// The grid: `weeks` columns, each a week from the calendar's first weekday, the last one holding today.
    /// Days after today are nil, so the last column stops where the week has got to.
    static func weeks(_ weeks: Int, today: Date = Date(), calendar: Calendar = .current) -> [[Date?]] {
        let today = calendar.startOfDay(for: today)
        let offset = (calendar.component(.weekday, from: today) - calendar.firstWeekday + 7) % 7
        guard weeks > 0, let thisWeek = calendar.date(byAdding: .day, value: -offset, to: today) else { return [] }
        return (0..<weeks).reversed().map { back in
            (0..<7).map { index -> Date? in
                guard let day = calendar.date(byAdding: .day, value: index - back * 7, to: thisWeek), day <= today else { return nil }
                return day
            }
        }
    }

    /// The last `count` days, oldest first, ending today: the panel's strip.
    static func recent(_ count: Int, today: Date = Date(), calendar: Calendar = .current) -> [Date] {
        let today = calendar.startOfDay(for: today)
        return (0..<max(count, 0)).reversed().compactMap { calendar.date(byAdding: .day, value: -$0, to: today) }
    }

    /// The next count for a square clicked in the grid: one more, back to none after the goal.
    static func next(count: Int, goal: Int) -> Int { count >= max(goal, 1) ? 0 : count + 1 }
}

@MainActor
@Observable
final class HabitStore {
    static let shared = HabitStore()
    private static let reminderID = "habit-reminder"

    /// Ready-made habits to add with one click: (Turkish, English, SF Symbol, times a day).
    static let presets: [(tr: String, en: String, symbol: String, goal: Int)] = [
        ("Spor", "Exercise", "figure.run", 1),
        ("Yürüyüş", "Walk", "figure.walk", 1),
        ("Su iç", "Drink water", "drop", 8),
        ("Kitap oku", "Read a book", "book", 1),
        ("Meditasyon", "Meditate", "brain.head.profile", 1),
        ("Erken kalk", "Wake up early", "sunrise", 1),
        ("Kod yaz", "Write code", "chevron.left.forwardslash.chevron.right", 1),
        ("Dil çalış", "Practise a language", "character.bubble", 1),
        ("Ekransız saat", "An hour off screens", "moon.zzz", 1),
    ]

    /// Icons to pick from for your own habits.
    static let symbols = ["checkmark.circle", "figure.run", "figure.walk", "dumbbell", "bicycle", "drop", "fork.knife",
                          "pills", "bed.double", "sunrise", "moon.zzz", "brain.head.profile", "book", "book.pages",
                          "pencil", "character.bubble", "music.note", "paintbrush", "chevron.left.forwardslash.chevron.right",
                          "leaf", "heart", "phone.down", "dollarsign.circle", "house"]

    private(set) var habits: [Habit] = []
    /// Today, moved on at midnight, so a panel or window left open starts the new day with nothing ticked.
    private(set) var today = Date()

    /// Streaks worth a word in the menu bar when you reach them.
    static let milestones: Set<Int> = [7, 21, 30, 50, 100, 200, 365, 500, 1000]

    init() {
        if let data = UserDefaults.standard.data(forKey: Prefs.habits),
           let saved = SavedList.decode(Habit.self, from: data, key: Prefs.habits) {
            habits = saved
        }
        NotificationCenter.default.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main) { _ in
            Task { @MainActor in
                HabitStore.shared.today = Date()
                HabitStore.shared.scheduleReminder()
                // Today's reading reminder too, even on a day Nabız's pages aren't opened.
                ReadingStore.shared.scheduleReminder()
            }
        }
        syncReading()
        watchReading()
    }

    var reading: Habit? { habits.first { $0.kind == .reading } }

    /// Catches up with the date when the panel or window opens, in case the Mac slept through midnight.
    func refreshDay() {
        guard !Calendar.current.isDate(today, inSameDayAs: Date()) else { return }
        today = Date()
        syncReading()
        scheduleReminder()
    }

    /// "2/3": habits done today out of all of them.
    func doneToday() -> Int { habits.filter { $0.done(on: today) }.count }

    // MARK: - Changing the list

    func add(name: String, symbol: String, goal: Int = 1, kind: Habit.Kind = .custom) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, kind != .reading || reading == nil else { return }
        var habit = Habit(name: name, symbol: symbol, goal: max(goal, 1), kind: kind)
        // A reading plan already read today counts from the start.
        if kind == .reading, ReadingStore.shared.readToday { habit.days[HabitDays.key(today)] = 1 }
        habits.append(habit)
        save()
    }

    func addReading() {
        add(name: L("Okuma planı", "Reading plan"), symbol: "book.pages", kind: .reading)
    }

    func update(_ habit: Habit) {
        guard let index = habits.firstIndex(where: { $0.id == habit.id }) else { return }
        var habit = habit
        habit.goal = min(max(habit.goal, 1), 99)
        habits[index] = habit
        save()
    }

    func remove(_ id: Habit.ID) {
        habits.removeAll { $0.id == id }
        save()
    }

    func move(_ id: Habit.ID, by offset: Int) {
        guard let index = habits.firstIndex(where: { $0.id == id }), habits.indices.contains(index + offset) else { return }
        habits.swapAt(index, index + offset)
        save()
    }

    // MARK: - Ticking days

    /// One more time today (Done, or +1 towards the day's goal). The reading habit moves the reading plan on instead,
    /// and is ticked when the plan notices (`syncReading`).
    func tick(_ id: Habit.ID) {
        guard let habit = habits.first(where: { $0.id == id }) else { return }
        if habit.kind == .reading, ReadingStore.shared.plan.map({ !$0.finished }) == true {
            if !ReadingStore.shared.readToday { ReadingStore.shared.markRead() }
            return
        }
        set(id, on: today, count: min(habit.count(on: today) + 1, max(habit.goal, 1)))
        celebrate(id)
    }

    /// One less today (Undo).
    func untick(_ id: Habit.ID) {
        guard let habit = habits.first(where: { $0.id == id }), canUndo(habit) else { return }
        set(id, on: today, count: max(habit.count(on: today) - 1, 0))
    }

    /// Something to take back today. Not the reading habit once the plan says today is read: the plan is what counts.
    func canUndo(_ habit: Habit) -> Bool {
        guard habit.count(on: today) > 0 else { return false }
        return !(habit.kind == .reading && ReadingStore.shared.readToday)
    }

    /// Sets a day's count directly: a square clicked in the grid, to fill in a day you forgot.
    func set(_ id: Habit.ID, on day: Date, count: Int) {
        guard let index = habits.firstIndex(where: { $0.id == id }) else { return }
        // Days still to come can't be done yet.
        guard Calendar.current.startOfDay(for: day) <= Calendar.current.startOfDay(for: today) else { return }
        let key = HabitDays.key(day)
        habits[index].days[key] = count > 0 ? count : nil
        save()
    }

    /// Done in the reading plan (the panel, the reading window, the launcher) ticks the reading habit for today.
    private func syncReading() {
        guard let habit = reading, ReadingStore.shared.readToday, !habit.done(on: today) else { return }
        set(habit.id, on: today, count: 1)
        celebrate(habit.id)
    }

    /// Watches the reading plan, so this file is the only one that knows about both.
    private func watchReading() {
        withObservationTracking {
            _ = ReadingStore.shared.plan
        } onChange: {
            // Called before the change lands: look once it has.
            Task { @MainActor in
                HabitStore.shared.syncReading()
                HabitStore.shared.watchReading()
            }
        }
    }

    /// "Exercise: 7 days in a row" in the menu bar, the moment a streak reaches a milestone.
    private func celebrate(_ id: Habit.ID) {
        guard let habit = habits.first(where: { $0.id == id }), habit.done(on: today) else { return }
        let streak = HabitDays.streak(habit, today: today)
        guard Self.milestones.contains(streak) else { return }
        Monitor.panelActions.flash(L("\(habit.title): \(streak) gün üst üste", "\(habit.title): \(streak) days in a row"))
    }

    private func save() {
        if let data = try? JSONEncoder().encode(habits) {
            UserDefaults.standard.set(data, forKey: Prefs.habits)
        }
        scheduleReminder()
    }

    // MARK: - Reminder

    /// One notification at the chosen hour on the next day something is still left; finishing everything moves it to
    /// tomorrow.
    func scheduleReminder(now: Date = Date()) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.reminderID])
        // Whether habits show in the panel has nothing to do with it: Komuta's Health page keeps them too.
        guard Prefs.bool(Prefs.habitRemind), Prefs.bool(Prefs.notificationsAll), !habits.isEmpty else { return }
        // The reading habit has its own reminder when that one is on; naming it here as well would remind twice.
        let reminded = habits.filter { !($0.kind == .reading && Prefs.bool(Prefs.readingRemind)) }
        guard !reminded.isEmpty else { return }
        let left = reminded.filter { !$0.done(on: now) }
        guard let when = ReadingStore.nextReminder(hour: Prefs.int(Prefs.habitRemindHour), readToday: left.isEmpty, now: now) else { return }
        let content = UNMutableNotificationContent()
        content.title = L("Alışkanlıklar", "Habits")
        // Today: what's still left. Tomorrow: the whole list, since nothing is done yet.
        let names = (Calendar.current.isDate(when, inSameDayAs: now) ? left : reminded).map(\.title)
        content.body = L("Bugün kalanlar: ", "Still to do today: ") + names.joined(separator: ", ")
        content.userInfo = ["open": Notifier.Open.komuta(.health).value]
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: when)
        center.add(UNNotificationRequest(identifier: Self.reminderID, content: content,
                                         trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
    }
}
