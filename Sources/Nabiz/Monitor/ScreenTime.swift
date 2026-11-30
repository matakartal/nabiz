// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import CoreGraphics
import Foundation
import Observation

/// The minutes you were at the Mac: a minute counts when the keyboard, mouse or trackpad was touched in it. Kept as
/// one bit a minute per day (180 bytes a day) for five weeks, in a small file in Application Support. From it come
/// Health's screen time, the night's sleep as the Mac saw it, and the break reminder. Nothing about what you did is
/// kept, only that you were there.
@MainActor
@Observable
final class ScreenTime {
    static let shared = ScreenTime()

    /// Day ("2026-11-30") → 1440 bits, minute 0 first.
    private(set) var days: [String: Data] = [:]
    @ObservationIgnored private var savedAt = Date.distantPast
    @ObservationIgnored private var remindedStretch: Date?
    private static let keepDays = 35
    /// Input this recent means you're there; a pause shorter than a break doesn't end a stretch.
    static let presentSeconds: Double = 90

    private struct Store: Codable { var days: [String: Data] }

    private static var file: URL {
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Nabiz")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent("screentime.json")
    }

    init() {
        if let data = try? Data(contentsOf: Self.file), let saved = try? JSONDecoder().decode(Store.self, from: data) {
            days = saved.days
        }
    }

    /// Seconds since the last keyboard, mouse or trackpad input, from the window server.
    nonisolated static func idleSeconds() -> Double {
        guard let any = CGEventType(rawValue: ~0) else { return .infinity }
        return CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: any)
    }

    /// Called with Monitor's samples (every few seconds): marks this minute when you're at the Mac, and reminds you to
    /// take a break after a long stretch.
    func record(now: Date = Date(), calendar: Calendar = .current) {
        guard Self.idleSeconds() < Self.presentSeconds else { return }
        let key = HabitDays.key(now, calendar: calendar)
        let minute = ScreenTimeMath.minuteOfDay(now, calendar: calendar)
        var bits = days[key] ?? ScreenTimeMath.emptyDay
        guard !ScreenTimeMath.isSet(bits, minute) else { return }
        ScreenTimeMath.set(&bits, minute)
        days[key] = bits
        trim(now: now, calendar: calendar)
        if now.timeIntervalSince(savedAt) > 300 { save() }
        remindIfLong(now: now, calendar: calendar)
    }

    func day(_ date: Date, calendar: Calendar = .current) -> Data { days[HabitDays.key(date, calendar: calendar)] ?? ScreenTimeMath.emptyDay }

    func minutes(on date: Date, calendar: Calendar = .current) -> Int { ScreenTimeMath.count(day(date, calendar: calendar)) }

    /// The stretch you're in now without a real break, if you're at the Mac.
    func currentStretch(now: Date = Date(), calendar: Calendar = .current) -> Int? {
        guard Self.idleSeconds() < Self.presentSeconds else { return nil }
        let yesterday = calendar.date(byAdding: .day, value: -1, to: now) ?? now
        return ScreenTimeMath.stretch(endingAt: ScreenTimeMath.minuteOfDay(now, calendar: calendar),
                                      today: day(now, calendar: calendar), yesterday: day(yesterday, calendar: calendar))
    }

    /// Last night as the Mac saw it: from when you last used it in the evening to when you first did in the morning.
    func night(before date: Date = Date(), calendar: Calendar = .current) -> ScreenTimeMath.Night? {
        let yesterday = calendar.date(byAdding: .day, value: -1, to: date) ?? date
        return ScreenTimeMath.night(evening: day(yesterday, calendar: calendar), morning: day(date, calendar: calendar))
    }

    /// Made-up days for screenshots (`--demo-life`): mornings, an afternoon, late evenings; never saved.
    func showDemo(now: Date = Date(), calendar: Calendar = .current) {
        persists = false
        let plans: [[Range<Int>]] = [
            [470..<590, 600..<720, 780..<930, 945..<1050, 1260..<1400],
            [500..<640, 650..<760, 840..<1010, 1290..<1385],
            [455..<600, 615..<735, 800..<980, 1230..<1440],
            [80..<95, 530..<700, 760..<905, 920..<1060],
            [480..<610, 620..<745, 830..<1000, 1015..<1100, 1250..<1370],
            [560..<690, 900..<1020, 1200..<1330],
            [465..<590, 600..<745, 790..<905, 915..<1045, 1290..<1415],
        ]
        days = [:]
        for (back, ranges) in plans.enumerated() {
            guard let date = calendar.date(byAdding: .day, value: -(plans.count - 1 - back), to: now) else { continue }
            var bits = ScreenTimeMath.emptyDay
            let limit = calendar.isDate(date, inSameDayAs: now) ? ScreenTimeMath.minuteOfDay(now, calendar: calendar) : ScreenTimeMath.minutesPerDay
            for range in ranges { for minute in range where minute < limit { ScreenTimeMath.set(&bits, minute) } }
            days[HabitDays.key(date, calendar: calendar)] = bits
        }
    }

    /// Off for screenshots, so made-up days never reach the file.
    @ObservationIgnored private var persists = true

    func save() {
        guard persists else { return }
        savedAt = Date()
        guard let data = try? JSONEncoder().encode(Store(days: days)) else { return }
        try? data.write(to: Self.file, options: .atomic)
    }

    private func trim(now: Date, calendar: Calendar) {
        guard days.count > Self.keepDays, let oldest = calendar.date(byAdding: .day, value: -Self.keepDays, to: now) else { return }
        let cutoff = HabitDays.key(oldest, calendar: calendar)
        days = days.filter { $0.key >= cutoff }
    }

    /// One notification per stretch, once it reaches the minutes chosen in Health.
    private func remindIfLong(now: Date, calendar: Calendar) {
        guard WellbeingPrefs.breakReminder, let stretch = currentStretch(now: now, calendar: calendar),
              stretch >= WellbeingPrefs.breakMinutes else { return }
        let start = now.addingTimeInterval(-Double(stretch) * 60)
        if let reminded = remindedStretch, abs(reminded.timeIntervalSince(start)) < 10 * 60 { return }
        remindedStretch = start
        Notifier.shared.post(id: "wellbeing-break",
                             title: L("Mola zamanı", "Time for a break"),
                             body: L("\(stretch) dakikadır aralıksız Mac başındasın. Kalk, biraz yürü, uzağa bak.",
                                     "You've been at the Mac for \(stretch) minutes straight. Stand up, walk a little, look far away."))
    }
}

/// The arithmetic behind screen time, kept apart so it can be tested with any day.
enum ScreenTimeMath {
    static let minutesPerDay = 1440
    static var emptyDay: Data { Data(count: minutesPerDay / 8) }
    /// A pause at least this long is a break: it ends a stretch.
    static let breakMinutes = 5

    static func minuteOfDay(_ date: Date, calendar: Calendar = .current) -> Int {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return min(max((parts.hour ?? 0) * 60 + (parts.minute ?? 0), 0), minutesPerDay - 1)
    }

    static func isSet(_ bits: Data, _ minute: Int) -> Bool {
        guard minute >= 0, minute < minutesPerDay, bits.count == minutesPerDay / 8 else { return false }
        return bits[bits.startIndex + minute / 8] & (1 << UInt8(minute % 8)) != 0
    }

    static func set(_ bits: inout Data, _ minute: Int) {
        guard minute >= 0, minute < minutesPerDay else { return }
        if bits.count != minutesPerDay / 8 { bits = emptyDay }
        bits[bits.startIndex + minute / 8] |= 1 << UInt8(minute % 8)
    }

    static func count(_ bits: Data) -> Int { bits.reduce(0) { $0 + $1.nonzeroBitCount } }

    /// Runs of minutes at the Mac, pauses shorter than a break bridged: [start, end) in minutes of the day.
    static func sessions(_ bits: Data) -> [Range<Int>] {
        var list: [Range<Int>] = []
        var start: Int?, last = -1
        for minute in 0..<minutesPerDay where isSet(bits, minute) {
            if start == nil || minute - last > breakMinutes {
                if let begun = start { list.append(begun..<(last + 1)) }
                start = minute
            }
            last = minute
        }
        if let begun = start { list.append(begun..<(last + 1)) }
        return list
    }

    /// The longest of those runs, in minutes.
    static func longestStretch(_ bits: Data) -> Int { sessions(bits).map(\.count).max() ?? 0 }

    /// How long the run that includes `minute` has lasted, carrying on from yesterday evening past midnight.
    static func stretch(endingAt minute: Int, today: Data, yesterday: Data) -> Int {
        // One timeline walked backwards: today's minutes, then yesterday's as negative ones.
        func used(_ t: Int) -> Bool { t >= 0 ? isSet(today, t) : isSet(yesterday, minutesPerDay + t) }
        var t = minute, gap = 0
        var earliest: Int?
        while t > minute - minutesPerDay {
            if used(t) {
                earliest = t
                gap = 0
            } else {
                gap += 1
                if gap >= breakMinutes { break }
            }
            t -= 1
        }
        guard let earliest else { return 0 }
        return minute - earliest + 1
    }

    /// A night: the last minute at the Mac in the evening and the first in the morning.
    struct Night: Equatable {
        /// Minutes after midnight the evening before (may be over 1440 when it went past midnight).
        var bed: Int
        /// Minutes after midnight the next morning.
        var wake: Int
        var minutes: Int { wake - (bed - ScreenTimeMath.minutesPerDay) }
    }

    /// The longest pause between 6 in the evening and 2 in the afternoon the next day, if it is at least three hours:
    /// the most you could have slept. Nil when the Mac wasn't used on both sides of it.
    static func night(evening: Data, morning: Data) -> Night? {
        // One timeline from 18:00 (minute 0) to 14:00 the next day (minute 1200).
        let span = 20 * 60
        func used(_ t: Int) -> Bool { t < 6 * 60 ? isSet(evening, 18 * 60 + t) : isSet(morning, t - 6 * 60) }
        var best: (start: Int, end: Int)?
        var lastUsed: Int?
        for t in 0..<span where used(t) {
            if let previous = lastUsed, t - previous - 1 >= 3 * 60, t - previous - 1 > (best.map { $0.end - $0.start } ?? 0) {
                best = (previous + 1, t)
            }
            lastUsed = t
        }
        guard let best else { return nil }
        // Back to clock minutes: the evening side as minutes since the evening's midnight (over 1440 past midnight).
        return Night(bed: 18 * 60 + best.start, wake: best.end - 6 * 60)
    }

    /// "5 sa 12 dk" / "45 dk".
    static func duration(_ minutes: Int) -> String {
        let hours = minutes / 60, rest = minutes % 60
        if hours == 0 { return L("\(rest) dk", "\(rest) min") }
        return rest == 0 ? L("\(hours) sa", "\(hours) h") : L("\(hours) sa \(rest) dk", "\(hours) h \(rest) min")
    }

    /// "23:40" from minutes after midnight (wrapping past 24:00).
    static func clock(_ minutes: Int) -> String {
        let value = ((minutes % minutesPerDay) + minutesPerDay) % minutesPerDay
        return String(format: "%02d:%02d", value / 60, value % 60)
    }
}

/// Health's own choices: how much water, and whether and when to remind you to take a break or drink.
enum WellbeingPrefs {
    private static var defaults: UserDefaults { .standard }

    static var waterGoal: Int {
        get { (defaults.object(forKey: "wellbeing.waterGoal") as? Int) ?? 8 }
        set { defaults.set(min(max(newValue, 1), 20), forKey: "wellbeing.waterGoal") }
    }

    static var breakReminder: Bool {
        get { (defaults.object(forKey: "wellbeing.breakReminder") as? Bool) ?? false }
        set { defaults.set(newValue, forKey: "wellbeing.breakReminder") }
    }

    /// Minutes at the Mac without a break before the reminder.
    static var breakMinutes: Int {
        get { (defaults.object(forKey: "wellbeing.breakMinutes") as? Int) ?? 50 }
        set { defaults.set(min(max(newValue, 20), 180), forKey: "wellbeing.breakMinutes") }
    }

    static let breakChoices = [30, 45, 50, 60, 90]
}
