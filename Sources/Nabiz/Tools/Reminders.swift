// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import EventKit

/// The Reminders app's to-dos: "remind tomorrow 10:00 buy milk" in the launcher adds one, and the calendar section
/// lists what is due today (or late) with a tap to tick it off. Nothing is read until it is turned on in Settings →
/// Calendar, or a reminder is added from the launcher; that's when macOS asks for access. Stays on this Mac.
@MainActor
@Observable
final class Reminders {
    static let shared = Reminders()

    struct Item: Identifiable, Equatable {
        let id: String
        let title: String
        let due: Date?
        /// Due on a day without a time.
        let allDay: Bool
        var late: Bool {
            guard let due else { return false }
            return allDay ? due < Calendar.current.startOfDay(for: Date()) : due < Date()
        }
    }

    private(set) var authorized = false
    private(set) var denied = false
    /// Not done and due by the end of today, oldest first.
    private(set) var today: [Item] = []
    @ObservationIgnored private let store = EKEventStore()
    @ObservationIgnored private var observer: NSObjectProtocol?
    @ObservationIgnored private var loadedAt: Date?

    private init() { readStatus() }

    var enabled: Bool { Prefs.bool(Prefs.remindersEnabled) }

    private func readStatus() {
        let status = EKEventStore.authorizationStatus(for: .reminder)
        authorized = status == .fullAccess
        denied = status == .denied || status == .restricted
    }

    /// Asks macOS the first time; true once access is there.
    private func ensureAccess() async -> Bool {
        readStatus()
        if !authorized && !denied {
            _ = try? await store.requestFullAccessToReminders()
            readStatus()
        }
        return authorized
    }

    /// Follows the setting: asks for access the first time, then keeps today's list fresh.
    func update() {
        guard enabled else {
            today = []
            return
        }
        Task {
            guard await ensureAccess() else { return }
            observeChanges()
            refreshIfNeeded()
        }
    }

    private func observeChanges() {
        guard observer == nil else { return }
        observer = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { _ in
            MainActor.assumeIsolated { Reminders.shared.reload() }
        }
    }

    func refreshIfNeeded() {
        guard enabled, authorized else { return }
        if let loadedAt, Date().timeIntervalSince(loadedAt) < 60, Calendar.current.isDateInToday(loadedAt) { return }
        reload()
    }

    func reload() {
        guard enabled, authorized else { return }
        loadedAt = Date()
        let end = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: Date()))
        let predicate = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: end, calendars: nil)
        store.fetchReminders(matching: predicate) { found in
            let items = (found ?? []).map { reminder in
                let components = reminder.dueDateComponents
                return Item(id: reminder.calendarItemIdentifier,
                            title: reminder.title?.isEmpty == false ? reminder.title : L("(Başlıksız)", "(No title)"),
                            due: components.flatMap { Calendar.current.date(from: $0) },
                            allDay: components?.hour == nil)
            }
            .sorted { ($0.due ?? .distantPast) < ($1.due ?? .distantPast) }
            Task { @MainActor in Reminders.shared.today = items }
        }
    }

    /// From the launcher. A reminder with a time also rings then (the Reminders app's own alert).
    func add(_ parsed: ReminderText.Parsed) {
        Task {
            guard await ensureAccess() else {
                Monitor.panelActions.flash(L("Hatırlatıcılar izni kapalı", "No access to Reminders"))
                openPrivacy()
                return
            }
            guard let list = store.defaultCalendarForNewReminders() else {
                Monitor.panelActions.flash(L("Hatırlatıcı listesi yok", "No reminders list"))
                return
            }
            let reminder = EKReminder(eventStore: store)
            reminder.title = parsed.title
            reminder.calendar = list
            if let due = parsed.due {
                let fields: Set<Calendar.Component> = parsed.hasTime ? [.year, .month, .day, .hour, .minute] : [.year, .month, .day]
                reminder.dueDateComponents = Calendar.current.dateComponents(fields, from: due)
                if parsed.hasTime { reminder.addAlarm(EKAlarm(absoluteDate: due)) }
            }
            do {
                try store.save(reminder, commit: true)
                Monitor.panelActions.flash(parsed.due.map { L("Hatırlatıcı · \(ReminderText.when($0, hasTime: parsed.hasTime))",
                                                              "Reminder · \(ReminderText.when($0, hasTime: parsed.hasTime))") }
                                           ?? L("Hatırlatıcı eklendi", "Reminder added"))
                reload()
            } catch {
                Log.storage.error("reminder couldn't be saved: \(error.localizedDescription, privacy: .public)")
                Monitor.panelActions.flash(L("Hatırlatıcı eklenemedi", "Couldn't add the reminder"))
            }
        }
    }

    /// Ticks it off; looked up again first, so one changed in the Reminders app meanwhile isn't touched by mistake.
    func complete(_ item: Item) {
        guard authorized, let reminder = store.calendarItem(withIdentifier: item.id) as? EKReminder, !reminder.isCompleted else {
            reload()
            return
        }
        reminder.isCompleted = true
        do {
            try store.save(reminder, commit: true)
            today.removeAll { $0.id == item.id }
        } catch {
            Log.storage.error("reminder couldn't be completed: \(error.localizedDescription, privacy: .public)")
            Monitor.panelActions.flash(L("İşaretlenemedi", "Couldn't tick it off"))
        }
    }

    func openApp() {
        NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Reminders.app"))
    }

    func openPrivacy() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Reminders") { NSWorkspace.shared.open(url) }
    }
}

/// Reads "remind tomorrow 10:00 buy milk" / "hatırlat yarın 10'da süt al": the title, and a day and time if given.
enum ReminderText {
    struct Parsed: Equatable {
        var title: String
        var due: Date?
        var hasTime: Bool
    }

    static let prefixes = ["hatırlat ", "hatirlat ", "remind me ", "remind "]

    /// The text after "remind" / "hatırlat", or nil when the query doesn't start with one.
    static func body(_ query: String) -> String? {
        let lower = query.lowercased()
        guard let word = prefixes.first(where: { lower.hasPrefix($0) }) else { return nil }
        let rest = query.dropFirst(word.count).trimmingCharacters(in: .whitespaces)
        return rest.isEmpty ? nil : rest
    }

    /// Lower case, no Turkish letters or accents, so "Yarın" and "yarin" read the same.
    static func fold(_ word: String) -> String {
        word.lowercased().replacingOccurrences(of: "ı", with: "i")
            .folding(options: [.diacriticInsensitive], locale: Locale(identifier: "en_US"))
    }

    private static let weekdays: [String: Int] = [
        "pazar": 1, "pazartesi": 2, "sali": 3, "carsamba": 4, "persembe": 5, "cuma": 6, "cumartesi": 7,
        "sunday": 1, "monday": 2, "tuesday": 3, "wednesday": 4, "thursday": 5, "friday": 6, "saturday": 7,
    ]
    private static let minuteWords: Set<String> = ["dk", "dakika", "min", "mins", "minute", "minutes"]
    private static let hourWords: Set<String> = ["sa", "saat", "h", "hour", "hours"]

    static func parse(_ text: String, now: Date = Date(), calendar: Calendar = .current) -> Parsed {
        let words = text.split(separator: " ").map(String.init)
        // Each word without a Turkish case ending after an apostrophe ("10'da", "cuma'ya").
        let folded = words.map { word -> (base: String, suffixed: Bool) in
            let parts = fold(word).split(whereSeparator: { $0 == "'" || $0 == "’" })
            return (parts.first.map(String.init) ?? "", parts.count > 1)
        }
        var used = Set<Int>()
        var day: Date?
        var time: (hour: Int, minute: Int)?
        var relative: TimeInterval?

        for (index, word) in folded.enumerated() where !used.contains(index) {
            let base = word.base
            let next = index + 1 < folded.count ? folded[index + 1].base : nil
            let afterNext = index + 2 < folded.count ? folded[index + 2].base : nil
            if base == "bugun" || base == "today" {
                day = calendar.startOfDay(for: now); used.insert(index)
            } else if base == "yarin" || base == "tomorrow" {
                day = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)); used.insert(index)
            } else if let weekday = weekdays[base] {
                var match = DateComponents()
                match.weekday = weekday
                day = calendar.nextDate(after: calendar.startOfDay(for: now), matching: match, matchingPolicy: .nextTime)
                used.insert(index)
                if index > 0, ["on", "next"].contains(folded[index - 1].base) { used.insert(index - 1) }
            } else if base == "in", let next, let amount = Int(next), let afterNext, let unit = unit(afterNext) {
                relative = Double(amount) * unit; used.formUnion([index, index + 1, index + 2])
            } else if let amount = Int(base), let next, let unit = unit(next), afterNext == "sonra" {
                relative = Double(amount) * unit; used.formUnion([index, index + 1, index + 2])
            } else if let clock = clock(base) {
                time = clock; used.insert(index)
                if index > 0, ["at", "saat"].contains(folded[index - 1].base) { used.insert(index - 1) }
            } else if (base == "saat" || base == "at"), let next, let hour = Int(next), (0...23).contains(hour) {
                time = (hour, 0); used.formUnion([index, index + 1])
            } else if word.suffixed, let hour = Int(base), (0...23).contains(hour) {
                // "10'da", "9'a": a bare hour only counts with a Turkish ending, so "3 elma al" stays a title.
                time = (hour, 0); used.insert(index)
            }
        }

        let title = words.enumerated().filter { !used.contains($0.offset) }.map(\.element).joined(separator: " ")
        let cleanTitle = title.isEmpty ? text : title
        if let relative {
            return Parsed(title: cleanTitle, due: now.addingTimeInterval(relative), hasTime: true)
        }
        if let time {
            let base = day ?? calendar.startOfDay(for: now)
            guard var due = calendar.date(bySettingHour: time.hour, minute: time.minute, second: 0, of: base) else {
                return Parsed(title: cleanTitle, due: day, hasTime: false)
            }
            // "at 9" when it is already past nine means tomorrow's.
            if day == nil, due <= now, let later = calendar.date(byAdding: .day, value: 1, to: due) { due = later }
            return Parsed(title: cleanTitle, due: due, hasTime: true)
        }
        return Parsed(title: cleanTitle, due: day, hasTime: false)
    }

    private static func unit(_ word: String) -> TimeInterval? {
        if minuteWords.contains(word) { return 60 }
        if hourWords.contains(word) { return 3600 }
        return nil
    }

    /// "10:30", "10.30", "10am", "7pm".
    private static func clock(_ word: String) -> (hour: Int, minute: Int)? {
        for meridiem in ["am", "pm"] where word.hasSuffix(meridiem) {
            guard let hour = Int(word.dropLast(2)), (1...12).contains(hour) else { return nil }
            return ((hour % 12) + (meridiem == "pm" ? 12 : 0), 0)
        }
        let parts = word.split(whereSeparator: { $0 == ":" || $0 == "." })
        guard parts.count == 2, parts[1].count == 2, let hour = Int(parts[0]), let minute = Int(parts[1]),
              (0...23).contains(hour), (0...59).contains(minute) else { return nil }
        return (hour, minute)
    }

    /// "tomorrow 10:00", "Fri 9:00", "today".
    static func when(_ date: Date, hasTime: Bool) -> String {
        let calendar = Calendar.current
        let day: String
        if calendar.isDateInToday(date) {
            day = L("bugün", "today")
        } else if calendar.isDateInTomorrow(date) {
            day = L("yarın", "tomorrow")
        } else {
            day = date.formatted(Date.FormatStyle().weekday(.abbreviated).day().month(.abbreviated).locale(Format.locale))
        }
        return hasTime ? "\(day) \(date.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(Format.locale)))" : day
    }
}
