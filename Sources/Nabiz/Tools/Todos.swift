// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation
@preconcurrency import UserNotifications

/// How much a to-do matters, written as Obsidian Tasks writes it: ⏫ high, 🔼 medium.
enum TodoPriority: Int, Comparable, CaseIterable, Identifiable, Sendable {
    case none, medium, high

    var id: Int { rawValue }
    static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }

    var mark: String? {
        switch self {
        case .none: nil
        case .medium: "🔼"
        case .high: "⏫"
        }
    }

    var title: String {
        switch self {
        case .none: L("Önceliksiz", "No priority")
        case .medium: L("Orta", "Medium")
        case .high: L("Yüksek", "High")
        }
    }
}

/// A to-do's words with its date, time and priority taken out: "Pay rent 📅 2026-12-01 09:30 ⏫".
struct TodoMeta: Equatable, Sendable {
    var title: String
    var due: Date?
    /// The date has a time of day (otherwise it's for the whole day).
    var timed = false
    var priority = TodoPriority.none

    private static let datePattern = try? NSRegularExpression(pattern: #"\s*📅\s*([0-9]{4}-[0-9]{2}-[0-9]{2})(?:\s+([0-9]{1,2}):([0-9]{2}))?"#)

    static func parse(_ body: String, calendar: Calendar = .current) -> TodoMeta {
        var text = body
        var meta = TodoMeta(title: "")
        let ns = text as NSString
        if let match = datePattern?.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) {
            let day = ns.substring(with: match.range(at: 1)).split(separator: "-").compactMap { Int($0) }
            var parts = DateComponents(year: day[0], month: day[1], day: day[2])
            if match.range(at: 2).location != NSNotFound {
                parts.hour = Int(ns.substring(with: match.range(at: 2)))
                parts.minute = Int(ns.substring(with: match.range(at: 3)))
                meta.timed = true
            }
            meta.due = calendar.date(from: parts)
            if meta.due == nil { meta.timed = false }
            text = ns.replacingCharacters(in: match.range, with: "")
        }
        for priority in [TodoPriority.high, .medium] {
            if let mark = priority.mark, text.contains(mark) {
                if meta.priority == .none { meta.priority = priority }
                text = text.replacingOccurrences(of: mark, with: "")
            }
        }
        meta.title = text.split(separator: " ", omittingEmptySubsequences: true).joined(separator: " ")
        return meta
    }

    /// Back to the text that goes after the box.
    func body(calendar: Calendar = .current) -> String {
        var parts = [title.trimmingCharacters(in: .whitespaces)]
        if let due {
            let day = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: due)
            var date = String(format: "📅 %04d-%02d-%02d", day.year ?? 0, day.month ?? 0, day.day ?? 0)
            if timed { date += String(format: " %02d:%02d", day.hour ?? 0, day.minute ?? 0) }
            parts.append(date)
        }
        if let mark = priority.mark { parts.append(mark) }
        return parts.filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// When to remind: the time, or 9 in the morning for a whole day.
    func remindAt(calendar: Calendar = .current) -> Date? {
        guard let due else { return nil }
        return timed ? due : calendar.date(bySettingHour: 9, minute: 0, second: 0, of: due)
    }
}

extension NoteTodo {
    var meta: TodoMeta { TodoMeta.parse(body) }
}

extension NoteStore {
    /// Open to-dos that are late or for today, the most pressing first: Komuta's "Needs you" and the day's brief.
    func dueTodos(now: Date = Date()) -> [(todo: NoteTodo, meta: TodoMeta)] {
        todos.filter { !$0.done }.map { ($0, $0.meta) }
            .filter { TodoDates.overdue($0.1, now: now) || TodoDates.isToday($0.1, now: now) }
            .sorted { a, b in
                if a.1.priority != b.1.priority { return a.1.priority > b.1.priority }
                return (a.1.due ?? now) < (b.1.due ?? now)
            }
            .map { (todo: $0.0, meta: $0.1) }
    }
}

/// "Call Ali tomorrow 15:00 !!" → "Call Ali", tomorrow at 3 pm, high. Understands today/tomorrow/the day after,
/// next week, weekdays, "5 Dec" / "5 aralık", 5.12 or 5/12(/2027), 15:00, "saat 15" and ! or !! for priority, in
/// Turkish and English; whatever isn't one of these stays the title.
enum TodoQuick {
    static func parse(_ input: String, now: Date = Date(), calendar: Calendar = .current) -> TodoMeta {
        var words = input.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
        var day: Date?
        var hour: Int?, minute = 0
        var priority = TodoPriority.none
        let today = calendar.startOfDay(for: now)
        var index = 0

        func shift(_ days: Int) -> Date? { calendar.date(byAdding: .day, value: days, to: today) }

        while index < words.count {
            let word = words[index].lowercased(with: Locale(identifier: "tr")).trimmingCharacters(in: CharacterSet(charactersIn: ",;"))
            let next = index + 1 < words.count ? words[index + 1].lowercased(with: Locale(identifier: "tr")) : nil
            var used = 1
            if word == "!!" || word == "!!!" {
                priority = .high
            } else if word == "!" {
                priority = max(priority, .medium)
            } else if ["bugün", "today", "tonight"].contains(word) {
                day = today
            } else if ["yarın", "tomorrow", "tmrw"].contains(word) {
                day = shift(1)
            } else if word == "öbür" && next == "gün" || word == "ertesi" && next == "gün" {
                day = shift(2); used = 2
            } else if word == "öbürgün" {
                day = shift(2)
            } else if word == "haftaya" || word == "next" && next == "week" {
                day = shift(7); used = word == "next" ? 2 : 1
            } else if let weekday = weekdays[word] {
                let current = calendar.component(.weekday, from: today)
                day = shift((weekday - current + 7) % 7)
            } else if (word == "saat" || word == "at"), let next, let time = time(next, loose: true) ?? Int(next).flatMap({ (0...23).contains($0) ? ($0, 0) : nil }) {
                (hour, minute) = time; used = 2
            } else if let time = time(word) {
                (hour, minute) = time
            } else if let date = numericDate(word, today: today, calendar: calendar) {
                day = date
            } else if let number = Int(word), (1...31).contains(number), let next, let month = months[next],
                      let date = dated(number, month, today: today, calendar: calendar) {
                day = date; used = 2
            } else if let month = months[word], let next, let number = Int(next.trimmingCharacters(in: .punctuationCharacters)),
                      (1...31).contains(number), let date = dated(number, month, today: today, calendar: calendar) {
                day = date; used = 2
            } else {
                index += 1
                continue
            }
            words.removeSubrange(index..<min(index + used, words.count))
        }

        var meta = TodoMeta(title: words.joined(separator: " "), priority: priority)
        if let hour {
            // A time alone is today, or tomorrow once it has passed.
            var base = day ?? today
            if day == nil, let at = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: base), at <= now {
                base = shift(1) ?? base
            }
            meta.due = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: base)
            meta.timed = meta.due != nil
        } else {
            meta.due = day
        }
        return meta
    }

    private static let weekdays: [String: Int] = [
        "pazar": 1, "pazartesi": 2, "salı": 3, "çarşamba": 4, "perşembe": 5, "cuma": 6, "cumartesi": 7,
        "sunday": 1, "monday": 2, "tuesday": 3, "wednesday": 4, "thursday": 5, "friday": 6, "saturday": 7,
    ]

    private static let months: [String: Int] = {
        let tr = ["ocak", "şubat", "mart", "nisan", "mayıs", "haziran", "temmuz", "ağustos", "eylül", "ekim", "kasım", "aralık"]
        let en = ["january", "february", "march", "april", "may", "june", "july", "august", "september", "october", "november", "december"]
        let short = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
        var map: [String: Int] = [:]
        for (index, names) in zip(tr, zip(en, short)).enumerated() {
            map[names.0] = index + 1; map[names.1.0] = index + 1; map[names.1.1] = index + 1
        }
        return map
    }()

    /// "15:00", "9:30", "15.30" after "saat" too.
    private static func time(_ word: String, loose: Bool = false) -> (Int, Int)? {
        let parts = word.split(whereSeparator: { $0 == ":" || $0 == "." }).map(String.init)
        guard word.contains(":") || word.contains("."), parts.count == 2, parts[1].count == 2,
              let hour = Int(parts[0]), let minute = Int(parts[1]), (0...23).contains(hour), (0...59).contains(minute) else { return nil }
        // "5.12" is a date; a time with a dot needs minutes past 12 or an hour past 12 to be a time.
        if !loose, word.contains("."), hour <= 31, minute <= 12 { return nil }
        return (hour, minute)
    }

    /// "5.12", "5/12", "5.12.2027": day first; this year, or next year once it has passed.
    private static func numericDate(_ word: String, today: Date, calendar: Calendar) -> Date? {
        let parts = word.split(whereSeparator: { $0 == "." || $0 == "/" }).map(String.init)
        guard (2...3).contains(parts.count), word.allSatisfy({ $0.isNumber || $0 == "." || $0 == "/" }),
              let dayNumber = Int(parts[0]), let month = Int(parts[1]), (1...31).contains(dayNumber), (1...12).contains(month) else { return nil }
        if parts.count == 3, var year = Int(parts[2]) {
            if year < 100 { year += 2000 }
            return calendar.date(from: DateComponents(year: year, month: month, day: dayNumber))
        }
        return dated(dayNumber, month, today: today, calendar: calendar)
    }

    private static func dated(_ dayNumber: Int, _ month: Int, today: Date, calendar: Calendar) -> Date? {
        let year = calendar.component(.year, from: today)
        guard let date = calendar.date(from: DateComponents(year: year, month: month, day: dayNumber)) else { return nil }
        return date < today ? calendar.date(byAdding: .year, value: 1, to: date) : date
    }
}

/// How a to-do's date reads: "Today", "Tomorrow 15:00", "Fri", "5 Dec", "3 days late".
enum TodoDates {
    static func text(_ meta: TodoMeta, now: Date = Date(), calendar: Calendar = .current) -> String? {
        guard let due = meta.due else { return nil }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: due)).day ?? 0
        let time = meta.timed ? " " + due.formatted(date: .omitted, time: .shortened) : ""
        switch days {
        case ..<(-1): return L("\(-days) gün gecikti", "\(-days) days late")
        case -1: return L("Dün", "Yesterday") + time
        case 0: return meta.timed ? due.formatted(date: .omitted, time: .shortened) : L("Bugün", "Today")
        case 1: return L("Yarın", "Tomorrow") + time
        case 2...6: return due.formatted(.dateTime.weekday(.wide).locale(Format.locale)) + time
        default:
            let sameYear = calendar.component(.year, from: due) == calendar.component(.year, from: now)
            return (sameYear ? due.formatted(.dateTime.day().month(.abbreviated).locale(Format.locale))
                             : due.formatted(.dateTime.day().month(.abbreviated).year().locale(Format.locale))) + time
        }
    }

    /// Past its day (or its time, for a timed one).
    static func overdue(_ meta: TodoMeta, now: Date = Date(), calendar: Calendar = .current) -> Bool {
        guard let due = meta.due else { return false }
        return meta.timed ? due < now : calendar.startOfDay(for: due) < calendar.startOfDay(for: now)
    }

    static func isToday(_ meta: TodoMeta, now: Date = Date(), calendar: Calendar = .current) -> Bool {
        guard let due = meta.due else { return false }
        return calendar.isDate(due, inSameDayAs: now)
    }
}

/// A notification for each open to-do with a date (at its time, or 9 that morning), with Done and "In an hour" on it.
/// Set again whenever the notes are saved.
@MainActor
enum TodoReminders {
    static let prefix = "komuta-todo-"
    static let category = "komuta-todo"
    static let done = "komuta-todo-done"
    static let snooze = "komuta-todo-snooze"
    private static var last: [String] = []

    static var enabled: Bool {
        (UserDefaults.standard.object(forKey: "todoReminders") as? Bool ?? true) && Prefs.bool(Prefs.notificationsAll)
    }

    /// Sets every reminder again, even when the to-dos haven't changed (the main switch came back on).
    static func resync() {
        last = ["-"]
        sync(NoteStore.shared.todos)
    }

    static func sync(_ todos: [NoteTodo], now: Date = Date()) {
        // Sample notes for screenshots never set real reminders.
        guard ProcessInfo.processInfo.environment["NABIZ_NOTES_FILE"] == nil else { return }
        let due = enabled ? todos.filter { !$0.done }.compactMap { todo -> (NoteTodo, TodoMeta, Date)? in
            let meta = todo.meta
            guard let at = meta.remindAt(), at > now else { return nil }
            return (todo, meta, at)
        }
        .sorted { $0.2 < $1.2 }
        .prefix(50) : []
        // Nothing changed since the last time: leave them be.
        let key = due.map { "\($0.0.note)|\($0.0.raw)|\($0.2.timeIntervalSince1970)" }
        guard key != last else { return }
        last = key
        let center = UNUserNotificationCenter.current()
        let list = Array(due)
        Task {
            let old = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
            center.removePendingNotificationRequests(withIdentifiers: old)
            guard !list.isEmpty else { return }
            Notifier.shared.requestPermission(keepSetting: true)
            center.setNotificationCategories([UNNotificationCategory(identifier: category, actions: [
                UNNotificationAction(identifier: done, title: L("Bitti", "Done")),
                UNNotificationAction(identifier: snooze, title: L("1 saat sonra", "In an hour")),
            ], intentIdentifiers: [])])
            for (todo, meta, at) in list {
                let content = UNMutableNotificationContent()
                content.title = meta.title
                content.body = [meta.timed ? at.formatted(date: .omitted, time: .shortened) : L("Bugün", "Today"), todo.noteTitle]
                    .joined(separator: " · ")
                content.sound = .default
                content.categoryIdentifier = category
                content.userInfo = ["note": todo.note.uuidString, "raw": todo.raw]
                let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: at)
                try? await center.add(UNNotificationRequest(identifier: id(for: todo), content: content,
                                                            trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
            }
        }
    }

    /// Same to-do, same id: a delivered reminder is never replaced by another to-do's.
    static func id(for todo: NoteTodo) -> String {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in todo.raw.utf8 { hash = (hash ^ UInt64(byte)) &* 0x100_0000_01b3 }
        return "\(prefix)\(todo.note.uuidString)-\(String(hash, radix: 36))"
    }

    /// A reminder was clicked or one of its buttons pressed.
    static func handle(action: String, userInfo: [AnyHashable: Any]) {
        let store = NoteStore.shared
        guard let note = (userInfo["note"] as? String).flatMap(UUID.init(uuidString:)), let raw = userInfo["raw"] as? String,
              let todo = store.todo(note: note, raw: raw) else {
            KomutaWindow.show(.todos)
            return
        }
        switch action {
        case done:
            if !todo.done { store.toggle(todo) }
        case snooze:
            var meta = todo.meta
            meta.due = Date().addingTimeInterval(3600)
            meta.timed = true
            store.setBody(todo, meta.body())
        default:
            KomutaWindow.show(.todos)
        }
        store.saveNow()
    }
}
