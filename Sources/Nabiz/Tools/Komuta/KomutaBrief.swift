// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import SwiftUI

/// The day in one to three plain sentences under Komuta's greeting, as a person would say it: "Sport and your reading
/// are still to do today." Written from what Komuta already knows, never by a model, so it is always true. It says
/// what, not which: e-mails, accounts and numbers stay in the cards below it.
@MainActor
enum KomutaBrief {
    /// At most this many sentences, most pressing first.
    static let limit = 3

    /// The sentences for now: a meeting, to-dos, a company's work, the Mac when it's serious, habits and reading
    /// left, an AI limit running out, the Mac when it wants a look. With none of those, a calm line.
    static func lines(monitor: Monitor, now: Date = Date()) -> [String] {
        let calendar = Calendar.current
        var list: [String] = []

        let agenda = CalendarAgenda.shared
        if Prefs.bool(Prefs.calendarEnabled), agenda.authorized {
            let today = agenda.upcoming.filter { !$0.allDay && calendar.isDateInToday($0.start) && $0.end > now }
            if let first = today.first {
                list.append(meeting(title: first.title, start: first.start, now: now, more: today.count - 1))
            }
        }

        let todos = NoteStore.shared.dueTodos(now: now)
        if let first = todos.first {
            let late = todos.filter { TodoDates.overdue($0.meta, now: now) && !TodoDates.isToday($0.meta, now: now) }.count
            list.append(self.todos(count: todos.count, late: late, first: first.meta.title))
        }

        let companies = CompanyStore.shared
        if let notice = companies.notices.first {
            list.append(company(name: companies.company(notice.company)?.name, title: notice.title, due: CompanyDates.text(notice.due, now: now)))
        }

        let mac = monitor.advice.filter { $0.kind.isAboutMac && $0.level >= .warning }
        if let serious = mac.first(where: { $0.level == .danger }) { list.append(self.mac(serious.title)) }

        let habits = HabitStore.shared
        let left = habits.habits.filter { !$0.done(on: habits.today) }.map(\.title)
        let reading = ReadingStore.shared
        let plan = reading.active.first { $0.book != nil }
        if let line = life(habitsLeft: left, readingLeft: plan != nil && !reading.readToday) { list.append(line) }

        if let burn = AILimitsStore.shared.burning.first, let runway = burn.limit.pace?.runway {
            list.append(aiBurn(provider: burn.status.provider.shortName, runsOut: now.addingTimeInterval(runway), now: now))
        }

        if let look = mac.first(where: { $0.level == .warning }), !mac.contains(where: { $0.level == .danger }) {
            list.append(self.mac(look.title))
        }

        if list.isEmpty {
            return [calm(habitsDone: !habits.habits.isEmpty && left.isEmpty, readingDone: plan != nil && reading.readToday)]
        }
        return Array(list.prefix(limit))
    }

    // MARK: Sentences

    /// "14:00'te Tasarım incelemesi var, ardından 2 etkinlik daha." / "Design review at 2:00 PM, then 2 more."
    static func meeting(title: String, start: Date, now: Date, more: Int) -> String {
        let then = more > 0 ? L(", ardından \(more) etkinlik daha.", ", then \(more) more.") : "."
        if start <= now { return L("Şu an sürüyor: \(title)", "On now: \(title)") + then }
        let time = clock(start)
        return L("\(time)'\(locative(start)) \(title) var", "\(title) at \(time)") + then
    }

    /// "Bugün 3 işin var, 1 tanesi gecikmiş." / "Bugün bir işin var: Faturayı öde."
    static func todos(count: Int, late: Int, first: String) -> String {
        if count == 1 {
            return late > 0 ? L("Gecikmiş bir işin var: \(first).", "One late to-do: \(first).")
                : L("Bugün bir işin var: \(first).", "One to-do today: \(first).")
        }
        let tail = late == count ? L(", hepsi gecikmiş.", ", all late.")
            : late > 0 ? L(", \(late) tanesi gecikmiş.", ", \(late) late.") : "."
        return L("Bugün \(count) işin var", "\(count) to-dos today") + tail
    }

    /// "Finqt Veri için KDV beyannamesi: yarın." / "Finqt Veri: VAT return, tomorrow."
    static func company(name: String?, title: String, due: String) -> String {
        guard let name, !name.isEmpty else { return "\(title): \(due)." }
        return L("\(name) için \(title): \(due).", "\(name): \(title), \(due).")
    }

    /// "Mac'ine bir göz at: Disk dolmak üzere."
    static func mac(_ title: String) -> String {
        L("Mac'ine bir göz at: \(title).", "Have a look at your Mac: \(title).")
    }

    /// "Bugün Spor ve okuman kaldı." / "Still to do today: Sport and your reading." Nil when nothing is left.
    static func life(habitsLeft: [String], readingLeft: Bool) -> String? {
        let items = habitsLeft + (readingLeft ? [L("okuman", "your reading")] : [])
        guard !items.isEmpty else { return nil }
        let joined = items.formatted(.list(type: .and).locale(Format.locale))
        return L("Bugün \(joined) kaldı.", "Still to do today: \(joined).")
    }

    /// "Claude kullanımın hızlı gidiyor; bu hızla Çarşamba sabahı, sıfırlanmadan önce biter."
    static func aiBurn(provider: String, runsOut: Date, now: Date, calendar: Calendar = .current) -> String {
        let when = when(runsOut, now: now, calendar: calendar)
        return L("\(provider) kullanımın hızlı gidiyor; bu hızla \(when), sıfırlanmadan önce biter.",
                 "Your \(provider) use is running fast: at this pace it runs out \(when), before it resets.")
    }

    /// "Bugünkü alışkanlıkların ve okuman tamam; seni bekleyen başka bir şey yok." or "Bugün seni bekleyen bir şey yok."
    static func calm(habitsDone: Bool, readingDone: Bool) -> String {
        switch (habitsDone, readingDone) {
        case (true, true): L("Bugünkü alışkanlıkların ve okuman tamam; seni bekleyen başka bir şey yok.",
                             "Today's habits and reading are done; nothing else is waiting for you.")
        case (true, false): L("Bugünkü alışkanlıkların tamam; seni bekleyen başka bir şey yok.",
                              "Today's habits are done; nothing else is waiting for you.")
        case (false, true): L("Bugünkü okuman tamam; seni bekleyen başka bir şey yok.",
                              "Today's reading is done; nothing else is waiting for you.")
        case (false, false): L("Bugün seni bekleyen bir şey yok.", "Nothing is waiting for you today.")
        }
    }

    // MARK: Time in words

    /// When something happens, as said aloud: "bir saat içinde", "3 saat içinde", "bu akşam", "yarın sabah",
    /// "Çarşamba sabahı", "5 gün içinde". The small hours belong to the night before: 02:00 on Wednesday is
    /// Tuesday night.
    static func when(_ date: Date, now: Date, calendar: Calendar = .current) -> String {
        let left = date.timeIntervalSince(now)
        if left < 3600 { return L("bir saat içinde", "within the hour") }
        if left < 6 * 3600 {
            let hours = Int(left / 3600)
            return L("\(hours) saat içinde", "in \(hours) hours")
        }
        let shift: TimeInterval = -5 * 3600
        let day = calendar.startOfDay(for: date.addingTimeInterval(shift))
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now.addingTimeInterval(shift)), to: day).day ?? 0
        let part = DayPart(hour: calendar.component(.hour, from: date))
        switch days {
        case 0: return part.today
        case 1: return part.tomorrow
        case 2...6:
            let weekday = day.formatted(Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone).weekday(.wide).locale(Format.locale))
            return part.on(weekday)
        default: return L("\(days) gün içinde", "in \(days) days")
        }
    }

    /// Morning, afternoon, evening or night, and how each is said with today, tomorrow or a weekday.
    enum DayPart {
        case morning, afternoon, evening, night

        init(hour: Int) {
            switch hour {
            case 5..<12: self = .morning
            case 12..<18: self = .afternoon
            case 18..<23: self = .evening
            default: self = .night
            }
        }

        var today: String {
            switch self {
            case .morning: L("bu sabah", "this morning")
            case .afternoon: L("bu öğleden sonra", "this afternoon")
            case .evening: L("bu akşam", "this evening")
            case .night: L("bu gece", "tonight")
            }
        }

        var tomorrow: String {
            switch self {
            case .morning: L("yarın sabah", "tomorrow morning")
            case .afternoon: L("yarın öğleden sonra", "tomorrow afternoon")
            case .evening: L("yarın akşam", "tomorrow evening")
            case .night: L("yarın gece", "tomorrow night")
            }
        }

        /// "Çarşamba sabahı" / "Wednesday morning".
        func on(_ weekday: String) -> String {
            switch self {
            case .morning: L("\(weekday) sabahı", "\(weekday) morning")
            case .afternoon: L("\(weekday) öğleden sonra", "\(weekday) afternoon")
            case .evening: L("\(weekday) akşamı", "\(weekday) evening")
            case .night: L("\(weekday) gecesi", "\(weekday) night")
            }
        }
    }

    /// "14:00" / "2:00 PM".
    static func clock(_ date: Date, calendar: Calendar = .current) -> String {
        date.formatted(Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone).hour().minute().locale(Format.locale))
    }

    /// The Turkish "at" ending for a clock time, by the last number said aloud: 14:00 "on dört" → "te",
    /// 16:00 "on altı" → "da", 9:30 "dokuz otuz" → "da", 12:00 "on iki" → "de", 0:00 "sıfır" → "da".
    static func locative(_ date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        let minute = parts.minute ?? 0
        return locative(spoken: minute == 0 ? parts.hour ?? 0 : minute)
    }

    /// The ending after a number from 0 to 59: by the vowel of its last word (back a ı o u → a, front e i ö ü → e)
    /// and whether that word ends in a hard consonant (ç f h k p s ş t → t, else d).
    static func locative(spoken number: Int) -> String {
        let units = ["da", "de", "de", "te", "te", "te", "da", "de", "de", "da"]  // sıfır, bir, iki, üç, dört, beş, altı, yedi, sekiz, dokuz
        let tens = ["da", "da", "de", "da", "ta", "de"]  // —, on, yirmi, otuz, kırk, elli
        let n = abs(number) % 60
        return n % 10 != 0 || n == 0 ? units[n % 10] : tens[n / 10]
    }
}

extension AdviceKind {
    /// About the Mac itself, not AI limits, code waiting to be pushed or developer leftovers.
    var isAboutMac: Bool { ![.aiBurn, .unpushed, .devCleanup, .rust, .notarize].contains(self) }
}

/// The day's sentences in a soft box under the greeting, with the sun or the moon for the time of day. When they
/// change, the old words fade into the new.
struct KomutaBriefBox: View {
    let monitor: Monitor
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let text = KomutaBrief.lines(monitor: monitor).joined(separator: " ")
        HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.m) {
            Image(systemName: Self.symbol(hour: Calendar.current.component(.hour, from: Date())))
                .font(Theme.body).foregroundStyle(Theme.accent)
                .frame(width: Theme.menuIcon)
                .accessibilityHidden(true)
            Text(verbatim: text)
                .font(Theme.body).foregroundStyle(Theme.text)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentTransition(.opacity)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: text)
        }
        .padding(.horizontal, Theme.Spacing.m)
        .padding(.vertical, Theme.Spacing.m)
        .background(Theme.track, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).strokeBorder(Theme.hairline) }
    }

    /// Sunrise in the morning, the sun in the afternoon, sunset in the evening, the moon at night.
    static func symbol(hour: Int) -> String {
        switch KomutaBrief.DayPart(hour: hour) {
        case .morning: "sunrise"
        case .afternoon: "sun.max"
        case .evening: "sunset"
        case .night: "moon.stars"
        }
    }
}
