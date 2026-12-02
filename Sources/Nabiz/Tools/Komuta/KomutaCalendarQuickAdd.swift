// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation

/// An event typed as a sentence, in Turkish or English: "yarın 15:00 Ali ile kahve 1 saat", "cuma 10-11 standup",
/// "lunch tomorrow at 1", "5 aralık tüm gün bayram @Kadıköy #aile". What it understands is taken out and the rest is
/// the title. Pure and given the moment and the calendar, so it can be tested.
struct CalendarQuickAdd: Equatable {
    var title = ""
    /// The day it said (start of day), if it said one.
    var day: Date?
    /// The start it said as minutes after midnight, if it said one.
    var time: Int?
    /// The end it said as minutes after midnight ("10-11"), if it said one.
    var endTime: Int?
    /// How long it said ("1 saat", "for 30 min"), in minutes.
    var minutes: Int?
    /// "In 2 hours", "2 saat sonra": a moment, not a day and a time.
    var at: Date?
    var allDay = false
    /// After "@": where it is.
    var location: String?
    /// After "#": the start of a calendar's name.
    var calendar: String?

    /// Whether anything beyond a title was understood (the preview says so).
    var understood: Bool { day != nil || time != nil || minutes != nil || at != nil || allDay || location != nil || calendar != nil }

    /// When the event is: what was said, filled in from `base` (the time the add was started at) and `length`.
    /// A day said without a time makes an all-day event, as in Fantastical and Calendar.app.
    func interval(base: Date, length: TimeInterval = 3600, calendar: Calendar) -> (start: Date, end: Date, allDay: Bool) {
        let day = self.day ?? calendar.startOfDay(for: at ?? base)
        if allDay || (self.day != nil && time == nil && minutes == nil && at == nil) {
            let end = calendar.date(byAdding: .day, value: 1, to: day) ?? day
            return (day, end, true)
        }
        let start: Date
        if let at {
            start = at
        } else if let time {
            start = calendar.date(bySettingHour: time / 60, minute: time % 60, second: 0, of: day) ?? day
        } else {
            // A length alone ("yarın 1 saat") keeps the hour the add started at, on the day said.
            let clock = calendar.dateComponents([.hour, .minute, .second], from: base)
            start = calendar.date(bySettingHour: clock.hour ?? 0, minute: clock.minute ?? 0, second: clock.second ?? 0, of: day) ?? day
        }
        var end: Date
        if let endTime, let time, at == nil {
            end = calendar.date(bySettingHour: endTime / 60, minute: endTime % 60, second: 0, of: day) ?? start
            if endTime <= time { end = calendar.date(byAdding: .day, value: 1, to: end) ?? end }
        } else if let minutes {
            end = start.addingTimeInterval(TimeInterval(minutes * 60))
        } else {
            end = start.addingTimeInterval(length)
        }
        end = max(end, start.addingTimeInterval(15 * 60))
        // A time said without a day that is already over today means tomorrow ("15:00" typed at 16:00).
        if self.day == nil, at == nil, time != nil, end <= base,
           let nextStart = calendar.date(byAdding: .day, value: 1, to: start), let nextEnd = calendar.date(byAdding: .day, value: 1, to: end) {
            return (nextStart, nextEnd, false)
        }
        return (start, end, false)
    }

    // MARK: Parsing

    /// Reads a sentence. `turkish` decides "5/12": 5 December in Turkish, May 12 in English; "5.12" is always 5 December.
    static func parse(_ text: String, now: Date, calendar: Calendar, turkish: Bool) -> CalendarQuickAdd {
        var parser = Parser(tokens: Token.split(text), now: now, calendar: calendar, turkish: turkish)
        parser.run()
        return parser.result
    }

    /// A word of the sentence: as typed, and folded (lower case, no accents, ı as i) with any suffix after an apostrophe
    /// apart: "Cuma'ya" is "cuma" + "ya", "15'te" is "15" + "te".
    struct Token {
        let raw: String
        let key: String
        let suffix: String
        /// The folded word with its suffix joined back: "cumaya".
        var whole: String { key + suffix }

        static func split(_ text: String) -> [Token] {
            text.replacingOccurrences(of: "’", with: "'")
                .split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "\t" })
                .map { word in
                    let raw = String(word)
                    var folded = fold(raw)
                    // "standup," or "toplantı." keep their word; "5." (Turkish for "5th") keeps its dot.
                    while let last = folded.last, ",;!?".contains(last) || (last == "." && !folded.dropLast().allSatisfy(\.isNumber)) {
                        folded.removeLast()
                    }
                    let parts = folded.split(separator: "'", maxSplits: 1, omittingEmptySubsequences: false)
                    return Token(raw: raw, key: String(parts.first ?? ""), suffix: parts.count > 1 ? String(parts[1]) : "")
                }
                .filter { !$0.raw.isEmpty }
        }
    }

    static func fold(_ text: String) -> String {
        text.lowercased(with: Locale(identifier: "tr_TR"))
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "tr_TR"))
            .replacingOccurrences(of: "ı", with: "i")
    }

    /// Turkish endings a day or month name may carry: "cumaya", "aralıkta", "salıdan".
    static let endings: Set<String> = ["", "a", "e", "ya", "ye", "da", "de", "ta", "te", "dan", "den", "tan", "ten", "na", "ne",
                                       "nda", "nde", "i", "yi", "u", "yu", "ki"]

    /// Monday is 2, as `Calendar` counts.
    static let weekdays: [(String, Int)] = [
        ("pazartesi", 2), ("sali", 3), ("carsamba", 4), ("persembe", 5), ("cumartesi", 7), ("cuma", 6), ("pazar", 1),
        ("monday", 2), ("tuesday", 3), ("wednesday", 4), ("thursday", 5), ("friday", 6), ("saturday", 7), ("sunday", 1),
        ("tues", 3), ("thurs", 5), ("thur", 5), ("mon", 2), ("tue", 3), ("wed", 4), ("thu", 5), ("fri", 6),
    ]

    static let months: [(String, Int)] = [
        ("ocak", 1), ("subat", 2), ("mart", 3), ("nisan", 4), ("mayis", 5), ("haziran", 6), ("temmuz", 7), ("agustos", 8),
        ("eylul", 9), ("ekim", 10), ("kasim", 11), ("aralik", 12),
        ("january", 1), ("february", 2), ("march", 3), ("april", 4), ("may", 5), ("june", 6), ("july", 7), ("august", 8),
        ("september", 9), ("october", 10), ("november", 11), ("december", 12),
        ("sept", 9), ("jan", 1), ("feb", 2), ("mar", 3), ("apr", 4), ("jun", 6), ("jul", 7), ("aug", 8), ("sep", 9),
        // Short Turkish names that are also words ("kas", "ara", "eki") are left out.
        ("oct", 10), ("nov", 11), ("dec", 12), ("sub", 2), ("agu", 8), ("eyl", 9),
    ]

    /// A name from `list` the word starts with, longest first, with only an ending after it.
    static func name(_ word: String, in list: [(String, Int)]) -> Int? {
        list.sorted { $0.0.count > $1.0.count }.first { word.hasPrefix($0.0) && endings.contains(String(word.dropFirst($0.0.count))) }?.1
    }

    /// A time as said: the hour and minute, whether am or pm was said, and whether it was written as a clock ("15:00").
    struct Clock: Equatable {
        var hour: Int
        var minute: Int
        var meridiem: Character?
        var written: Bool

        var minutes: Int { hour * 60 + minute }

        /// An hour from 1 to 6 with nothing else said means the afternoon: nobody meets at 3 at night.
        func resolved(evening: Bool? = nil, night: Bool = false) -> Int {
            var hour = self.hour
            if night, meridiem == nil, hour == 12 || (1...5).contains(hour) { return (hour % 12) * 60 + minute }
            if meridiem == "p" && hour < 12 { hour += 12 }
            if meridiem == "a" && hour == 12 { hour = 0 }
            if meridiem == nil {
                if let evening {
                    if evening && hour < 12 { hour += 12 }
                } else if !written && (1...6).contains(hour) {
                    hour += 12
                }
            }
            return min(hour, 23) * 60 + minute
        }
    }

    /// "15:00", "9.30", "3pm", "3:30pm", "15" (a bare hour only when `bare`). "5.12" is a date, not a time; "15.00" and
    /// "9.30" are times.
    static func clock(_ word: String, bare: Bool, sure: Bool = false) -> Clock? {
        var text = word
        var meridiem: Character?
        for (end, mark) in [("a.m.", Character("a")), ("p.m.", "p"), ("a.m", "a"), ("p.m", "p"), ("am", "a"), ("pm", "p")] where text.hasSuffix(end) && text.count > end.count {
            text = String(text.dropLast(end.count))
            meridiem = mark
            break
        }
        let separator = text.first { $0 == ":" || $0 == "." }
        if let separator {
            let parts = text.split(separator: separator, omittingEmptySubsequences: false)
            guard parts.count == 2, let hour = Int(parts[0]), parts[1].count == 2, let minute = Int(parts[1]),
                  (0...23).contains(hour), (0...59).contains(minute), parts[0].count <= 2 else { return nil }
            if separator == ".", meridiem == nil, !sure, minute <= 12, !parts[1].hasPrefix("0") { return nil }
            return Clock(hour: hour, minute: minute, meridiem: meridiem, written: hour >= 13 || hour == 0 || parts[0].hasPrefix("0"))
        }
        guard text.count <= 2, let hour = Int(text), (0...23).contains(hour) else { return nil }
        guard meridiem != nil || bare else { return nil }
        if meridiem != nil && !(1...12).contains(hour) { return nil }
        return Clock(hour: hour, minute: 0, meridiem: meridiem, written: hour >= 13 || hour == 0 || text.hasPrefix("0"))
    }

    static func number(_ word: String) -> Double? {
        switch word {
        case "bir", "a", "an", "one": return 1
        case "iki", "two": return 2
        case "uc", "three": return 3
        case "dort", "four": return 4
        case "bes", "five": return 5
        case "yarim", "half": return 0.5
        default: return Double(word.replacingOccurrences(of: ",", with: "."))
        }
    }

    enum Unit { case minute, hour, day, week }

    static func unit(_ word: String) -> Unit? {
        let trimmed = ["lik", "luk", "lk"].first { word.count > $0.count + 1 && word.hasSuffix($0) }.map { String(word.dropLast($0.count)) } ?? word
        switch trimmed {
        case "dk", "dakika", "min", "mins", "minute", "minutes", "m": return .minute
        case "saat", "sa", "h", "hr", "hrs", "hour", "hours": return .hour
        case "gun", "day", "days", "d": return .day
        case "hafta", "week", "weeks", "w", "wk", "wks": return .week
        default: return nil
        }
    }

    /// "1h", "90m", "45dk", "1h30", "1h30m", "1.5h", "2saat": a length written as one word, in minutes.
    static func compact(_ word: String) -> Int? {
        let digits = Set("0123456789.,")
        var index = word.startIndex
        var total = 0.0
        var found = false
        while index < word.endIndex {
            let numberEnd = word[index...].firstIndex { !digits.contains($0) } ?? word.endIndex
            guard numberEnd > index, let value = number(String(word[index..<numberEnd])) else { return nil }
            let unitEnd = word[numberEnd...].firstIndex { digits.contains($0) } ?? word.endIndex
            let unitText = String(word[numberEnd..<unitEnd])
            if unitText.isEmpty {
                // "1h30": the minutes after the hours need no unit.
                guard found else { return nil }
                total += value
            } else {
                guard let unit = unit(unitText), unit == .minute || unit == .hour else { return nil }
                total += unit == .hour ? value * 60 : value
            }
            found = true
            index = unitEnd
        }
        return found && total > 0 ? Int(total.rounded()) : nil
    }

    // MARK: -

    private struct Parser {
        let tokens: [Token]
        let now: Date
        let calendar: Calendar
        let turkish: Bool
        var used: [Bool]
        var result = CalendarQuickAdd()
        /// Morning (false) or evening (true) as said in words, to place a bare hour.
        var evening: Bool?
        /// "gece": 9 to 11 are the evening, 12 is midnight and 1 to 5 the small hours.
        var night = false
        /// A time of day said in words ("sabah", "evening"), used when no clock time is said.
        var partTime: Int?
        var start: Clock?
        var end: Clock?

        init(tokens: [Token], now: Date, calendar: Calendar, turkish: Bool) {
            self.tokens = tokens
            self.now = now
            self.calendar = calendar
            self.turkish = turkish
            used = Array(repeating: false, count: tokens.count)
        }

        private var today: Date { calendar.startOfDay(for: now) }

        private func key(_ index: Int) -> String? { tokens.indices.contains(index) && !used[index] ? tokens[index].key : nil }
        private func whole(_ index: Int) -> String? { tokens.indices.contains(index) && !used[index] ? tokens[index].whole : nil }
        private func days(_ count: Int, from date: Date? = nil) -> Date { calendar.date(byAdding: .day, value: count, to: date ?? today) ?? today }

        private mutating func take(_ index: Int, _ count: Int = 1) {
            for offset in 0..<count where tokens.indices.contains(index + offset) { used[index + offset] = true }
        }

        mutating func run() {
            var index = 0
            while index < tokens.count {
                if used[index] { index += 1; continue }
                let taken = match(at: index)
                index += max(taken, 1)
            }
            finish()
        }

        /// Tries each kind of phrase at a word; how many words it took (0: none).
        private mutating func match(at i: Int) -> Int {
            // In this order: "2 saat sonra" is a moment before "2 saat" is a length, "10-11" a range before "10" a time.
            var taken = allDay(i)
            if taken == 0 { taken = relativeDay(i) }
            if taken == 0 { taken = offset(i) }
            if taken == 0 { taken = weekday(i) }
            if taken == 0 { taken = monthDay(i) }
            if taken == 0 { taken = numericDate(i) }
            if taken == 0 { taken = range(i) }
            if taken == 0 { taken = clockTime(i) }
            if taken == 0 { taken = partOfDay(i) }
            if taken == 0 { taken = duration(i) }
            if taken == 0 { taken = tag(i) }
            if taken > 0 { take(i, taken) }
            return taken
        }

        // Each of these looks at word `i` and returns how many words it understood.

        private mutating func allDay(_ i: Int) -> Int {
            guard let word = key(i) else { return 0 }
            if ["allday", "all-day"].contains(word) { result.allDay = true; return 1 }
            if ["tum", "butun", "all"].contains(word), let next = key(i + 1), ["gun", "day"].contains(next) {
                result.allDay = true
                return 2
            }
            return 0
        }

        private mutating func relativeDay(_ i: Int) -> Int {
            guard let word = whole(i), let key = key(i) else { return 0 }
            func ends(_ stem: String) -> Bool { word.hasPrefix(stem) && endings.contains(String(word.dropFirst(stem.count))) }
            if key == "day", self.key(i + 1) == "after", self.key(i + 2) == "tomorrow" { result.day = days(2); return 3 }
            if (ends("yarin") || key == "yarindan"), self.key(i + 1) == "sonra" { result.day = days(2); return 2 }
            if ends("obur"), self.key(i + 1).map({ $0.hasPrefix("gun") }) == true { result.day = days(2); return 2 }
            if ends("oburgun") { result.day = days(2); return 1 }
            if ends("bugun") || key == "today" { result.day = today; return 1 }
            if ends("yarin") || key == "tomorrow" { result.day = days(1); return 1 }
            if key == "tonight" { result.day = today; evening = true; partTime = 20 * 60; return 1 }
            if key == "bu", let next = self.key(i + 1), next.hasPrefix("aksam") {
                result.day = today; evening = true; partTime = 19 * 60
                return 2
            }
            if ["next", "gelecek", "onumuzdeki"].contains(key), let next = self.key(i + 1), next == "week" || next.hasPrefix("hafta") {
                // "next week" alone is its first day; "next week friday" is left for the weekday to place.
                if let following = whole(i + 2), name(following, in: weekdays) != nil {
                    result.day = weekdayDate(name(following, in: weekdays) ?? 2, nextWeek: true)
                    return 3
                }
                result.day = nextWeekStart
                return 2
            }
            if key == "haftaya" {
                if let following = whole(i + 1), let weekday = name(following, in: weekdays) {
                    result.day = weekdayDate(weekday, nextWeek: true)
                    return 2
                }
                result.day = days(7)
                return 1
            }
            return 0
        }

        /// "3 gün sonra", "in 2 weeks", "2 saat sonra", "in 30 min".
        private mutating func offset(_ i: Int) -> Int {
            guard let first = key(i) else { return 0 }
            var index = i
            if first == "in" { index += 1 }
            guard let numberWord = key(index) else { return 0 }
            var amount: Double
            var unit: Unit
            var width: Int
            if let compact = compact(numberWord) {
                amount = Double(compact)
                unit = .minute
                width = 1
            } else if let value = number(numberWord), let unitWord = key(index + 1), let found = CalendarQuickAdd.unit(unitWord) {
                amount = value
                unit = found
                width = 2
            } else {
                return 0
            }
            let sonra = key(index + width) == "sonra"
            guard first == "in" || sonra else { return 0 }
            switch unit {
            case .day: result.day = days(Int(amount))
            case .week: result.day = days(Int(amount) * 7)
            case .hour, .minute:
                let minutes = unit == .hour ? amount * 60 : amount
                // To the next five minutes, so "in 2 hours" at 10:03 is 12:05, not 12:03.
                let moment = now.addingTimeInterval(minutes * 60)
                let rounded = (moment.timeIntervalSinceReferenceDate / 300).rounded(.up) * 300
                result.at = Date(timeIntervalSinceReferenceDate: rounded)
            }
            return (index - i) + width + (sonra ? 1 : 0)
        }

        private var nextWeekStart: Date {
            let start = calendar.dateInterval(of: .weekOfYear, for: now)?.start ?? today
            return days(7, from: start)
        }

        /// The weekday's next day (today counts), or its day in next week.
        private func weekdayDate(_ weekday: Int, nextWeek: Bool) -> Date {
            if nextWeek {
                let start = nextWeekStart
                return (0..<7).map { days($0, from: start) }.first { calendar.component(.weekday, from: $0) == weekday } ?? start
            }
            let delta = (weekday - calendar.component(.weekday, from: today) + 7) % 7
            return days(delta)
        }

        private mutating func weekday(_ i: Int) -> Int {
            guard let key = key(i) else { return 0 }
            var index = i
            var next = false
            if ["next", "gelecek", "onumuzdeki"].contains(key) { next = true; index += 1 }
            if ["this", "bu", "on"].contains(key) { index += 1 }
            guard let word = whole(index), let weekday = name(word, in: weekdays) else { return 0 }
            result.day = weekdayDate(weekday, nextWeek: next)
            // "cuma günü": the "day" after the name goes with it.
            let gunu = self.key(index + 1).map { $0 == "gunu" || $0 == "gun" } == true
            return index - i + 1 + (gunu ? 1 : 0)
        }

        /// A day of the month: "5", "5.", "5th", "21st".
        private func dayNumber(_ word: String) -> Int? {
            var text = word
            for end in ["st", "nd", "rd", "th", "."] where text.hasSuffix(end) { text = String(text.dropLast(end.count)); break }
            guard text.count <= 2, let day = Int(text), (1...31).contains(day) else { return nil }
            return day
        }

        private func year(_ index: Int) -> Int? {
            guard let word = key(index), word.count == 4, let year = Int(word), (2000...2100).contains(year) else { return nil }
            return year
        }

        /// The date of a day and month; this year, or next year when it has passed.
        private func date(day: Int, month: Int, year: Int?) -> Date? {
            var parts = DateComponents(year: year ?? calendar.component(.year, from: today), month: month, day: day)
            guard var date = calendar.date(from: parts), calendar.component(.day, from: date) == day else { return nil }
            if year == nil && date < today {
                parts.year = (parts.year ?? 0) + 1
                date = calendar.date(from: parts) ?? date
            }
            return date
        }

        /// "5 aralık", "5 Aralık'ta", "aralık 5", "dec 5", "5th of december", "december 5, 2027".
        private mutating func monthDay(_ i: Int) -> Int {
            guard let first = key(i) else { return 0 }
            if let day = dayNumber(first) {
                var index = i + 1
                if key(index) == "of" { index += 1 }
                if let word = whole(index), let month = name(word, in: months), let date = date(day: day, month: month, year: year(index + 1)) {
                    result.day = date
                    return index - i + 1 + (year(index + 1) != nil ? 1 : 0)
                }
            }
            if let word = whole(i), let month = name(word, in: months), let next = key(i + 1), let day = dayNumber(next),
               let date = date(day: day, month: month, year: year(i + 2)) {
                result.day = date
                return 2 + (year(i + 2) != nil ? 1 : 0)
            }
            return 0
        }

        /// "5.12", "5.12.2026", "5/12" (12/5 in English).
        private mutating func numericDate(_ i: Int) -> Int {
            // "1.5 saat" is a length.
            guard let word = key(i), key(i + 1).flatMap(unit) == nil else { return 0 }
            let separator: Character = word.contains("/") ? "/" : "."
            let parts = word.split(separator: separator).map(String.init)
            guard parts.count == 2 || parts.count == 3, parts.allSatisfy({ Int($0) != nil }) else { return 0 }
            // "15.00" and "9.30" are times; let the clock have them.
            if separator == ".", parts.count == 2, clock(word, bare: false, sure: Self.timeEndings.contains(tokens[i].suffix)) != nil { return 0 }
            var numbers = parts.compactMap { Int($0) }
            if separator == "/" && !turkish && parts.count >= 2 { numbers.swapAt(0, 1) }
            var year = parts.count == 3 ? numbers[2] : nil
            if let short = year, short < 100 { year = 2000 + short }
            guard (1...12).contains(numbers[1]), let date = date(day: numbers[0], month: numbers[1], year: year) else { return 0 }
            result.day = date
            return 1
        }

        /// A time that may be bare ("10" in "10-11"); a Turkish ending after it ("15'te") is fine.
        private func loose(_ index: Int, sure: Bool = false) -> Clock? {
            guard let word = key(index) else { return nil }
            if let found = clock(word, bare: true, sure: sure || Self.timeEndings.contains(tokens[index].suffix)) {
                if found.meridiem == nil, let next = key(index + 1), meridiems.contains(next) {
                    var marked = found
                    marked.meridiem = next.first
                    return marked
                }
                return found
            }
            return nil
        }

        private func meridiemFollows(_ index: Int) -> Bool { key(index).map { meridiems.contains($0) } == true }

        /// "p.m." reaches here as "p.m": the splitter drops a word's last dot.
        private var meridiems: [String] { ["am", "pm", "a.m.", "p.m.", "a.m", "p.m"] }

        /// "10-11", "10:00–11:30", "3-4pm", "10 to 11", "10'dan 11'e", "from 9 until 5".
        private mutating func range(_ i: Int) -> Int {
            guard let word = key(i) else { return 0 }
            var index = i
            let said = word == "saat" || word == "at"
            if word == "from" || said { index += 1 }
            guard let first = key(index) else { return 0 }
            // In one word: "10-11", "15:00–16:30", "3-4pm".
            for dash in ["-", "–", "—"] where first.contains(dash) {
                let halves = first.components(separatedBy: dash)
                guard halves.count == 2, var a = clock(halves[0], bare: true), var b = clock(halves[1], bare: true) else { return 0 }
                var width = index - i + 1
                if b.meridiem == nil, meridiemFollows(index + 1), let mark = key(index + 1)?.first { b.meridiem = mark; width += 1 }
                if a.meridiem == nil, b.meridiem != nil, a.hour < 12, (a.hour + (b.meridiem == "p" ? 12 : 0)) <= b.resolved() / 60 { a.meridiem = b.meridiem }
                start = a
                end = b
                return width
            }
            // Over words: a time, a joiner, a time.
            guard var a = loose(index, sure: said) else { return 0 }
            var next = index + 1 + (meridiemFollows(index + 1) ? 1 : 0)
            let suffix = tokens[index].suffix
            let joined = ["dan", "den", "tan", "ten"].contains(suffix)
            if !joined {
                guard let joiner = key(next), ["-", "–", "—", "to", "until", "till", "ile"].contains(joiner) else { return 0 }
                next += 1
            }
            guard var b = loose(next) else { return 0 }
            var last = next + (meridiemFollows(next + 1) ? 1 : 0)
            if key(last + 1) == "kadar" || key(last + 1) == "arasi" { last += 1 }
            if a.meridiem == nil, b.meridiem != nil, a.hour < 12 { a.meridiem = b.meridiem }
            if b.meridiem == nil, a.meridiem != nil, b.hour < 12, b.hour > a.hour || a.meridiem == "a" { b.meridiem = b.hour < a.hour ? "p" : a.meridiem }
            start = a
            end = b
            return last - i + 1
        }

        static let timeEndings: Set<String> = ["te", "de", "da", "ta", "e", "a", "ye", "ya"]

        /// "15:00", "3pm", "3 pm", "15'te", "saat 3", "at 1", "noon", "öğlen", "midnight".
        private mutating func clockTime(_ i: Int) -> Int {
            guard let word = key(i), start == nil else { return 0 }
            if ["noon", "oglen"].contains(word), key(i + 1).map({ $0.hasPrefix("yemeg") }) != true {
                start = Clock(hour: 12, minute: 0, meridiem: nil, written: true)
                return 1
            }
            if word == "midnight" { start = Clock(hour: 0, minute: 0, meridiem: nil, written: true); return 1 }
            // A bare number is a time only when something says so: "saat 3", "at 3", "3'te", "3 pm".
            if word == "saat" || word == "at" {
                guard let found = loose(i + 1, sure: true) else { return 0 }
                start = found
                return 2 + (meridiemFollows(i + 2) ? 1 : 0)
            }
            let suffix = tokens[i].suffix
            // Right after "sabah" or "akşam" a bare hour is a time too: "akşam 8".
            let afterPart = i > 0 && ["sabah", "aksam", "morning", "evening", "gece", "sonra"].contains(tokens[i - 1].key) && used[i - 1]
            let marked = Self.timeEndings.contains(suffix) || afterPart
            if let found = clock(word, bare: marked || meridiemFollows(i + 1), sure: Self.timeEndings.contains(suffix)) {
                var time = found
                var width = 1
                if time.meridiem == nil, meridiemFollows(i + 1), let mark = key(i + 1)?.first { time.meridiem = mark; width = 2 }
                start = time
                return width
            }
            return 0
        }

        /// "sabah", "akşam", "öğleden sonra", "morning", "evening": a time of day when no clock time is said, and which
        /// half of the day a bare hour is in. "akşam yemeği" (dinner) and "öğle yemeği" (lunch) are titles.
        private mutating func partOfDay(_ i: Int) -> Int {
            guard let word = key(i) else { return 0 }
            let meal = key(i + 1).map { $0.hasPrefix("yemeg") || $0.hasPrefix("kahvalti") } == true
            if word == "ogleden", key(i + 1) == "sonra" { evening = true; partTime = 14 * 60; return 2 }
            switch word {
            case "sabah", "morning", "sabahi": evening = false; partTime = 9 * 60
            case "afternoon": evening = true; partTime = 14 * 60
            case "aksam", "evening", "aksami":
                guard !meal else { return 0 }
                evening = true; partTime = 19 * 60
            case "gece", "night":
                guard key(i + 1) != "yarisi" else { start = Clock(hour: 0, minute: 0, meridiem: nil, written: true); return 2 }
                evening = true; night = true; partTime = 21 * 60
            default: return 0
            }
            if word == "evening", key(i - 1) == "this" { result.day = today }
            return 1
        }

        /// "1 saat", "30 dk", "1,5 saat", "yarım saat", "an hour", "for 45 min", "1h30", "1 saat 30 dk", "bir buçuk saat".
        private mutating func duration(_ i: Int) -> Int {
            guard let word = key(i) else { return 0 }
            var index = i
            if word == "for" { index += 1 }
            var total = 0.0
            var found = false
            while let current = key(index) {
                if let minutes = compact(current) {
                    total += Double(minutes)
                    index += 1
                    found = true
                    continue
                }
                if current == "half", key(index + 1) == "an", let unitWord = key(index + 2), unit(unitWord) == .hour {
                    total += 30; index += 3; found = true; continue
                }
                guard var value = number(current) else { break }
                var unitIndex = index + 1
                if key(unitIndex) == "bucuk" { value += 0.5; unitIndex += 1 }
                guard let unitWord = key(unitIndex), let unit = unit(unitWord), unit == .hour || unit == .minute else { break }
                total += unit == .hour ? value * 60 : value
                index = unitIndex + 1
                found = true
            }
            guard found, total > 0 else { return 0 }
            result.minutes = Int(total.rounded())
            return index - i
        }

        /// "#iş". ("@Kadıköy" is read at the end, with the words after it.)
        private mutating func tag(_ i: Int) -> Int {
            let raw = tokens[i].raw
            if raw.hasPrefix("#"), raw.count > 1 { result.calendar = String(raw.dropFirst()); return 1 }
            return 0
        }

        /// Turns the times said into minutes, finds a place after "@" or "at", and keeps the rest as the title.
        mutating func finish() {
            if let start {
                result.time = start.resolved(evening: evening, night: night)
                if let end {
                    var endMinutes = end.resolved(evening: evening, night: night)
                    // "10-1" is ten to one in the afternoon, not ten in the morning to one at night.
                    if let time = result.time, endMinutes <= time, end.meridiem == nil, endMinutes + 12 * 60 > time, endMinutes < 12 * 60 {
                        endMinutes += 12 * 60
                    }
                    result.endTime = endMinutes
                    // "3-4pm" read the start as 3 in the morning.
                    if let time = result.time, time + 12 * 60 < endMinutes, start.meridiem == nil, !start.written { result.time = time + 12 * 60 }
                }
            } else if let partTime, result.at == nil {
                result.time = partTime
            }
            // A place: "@" and the words after it up to the next thing understood ("@Oda 3 #iş"), or the words after "at"
            // in English when they start with a capital ("at Starbucks").
            var title: [String] = []
            var index = 0
            while index < tokens.count {
                defer { index += 1 }
                if used[index] { continue }
                let token = tokens[index]
                let startsPlace = token.raw.hasPrefix("@") || (token.key == "at" && tokens.indices.contains(index + 1) && !used[index + 1]
                                                       && tokens[index + 1].raw.first?.isUppercase == true)
                if startsPlace && result.location == nil {
                    var words = token.raw.count > 1 && token.raw.hasPrefix("@") ? [String(token.raw.dropFirst())] : []
                    var next = index + 1
                    while next < tokens.count && !used[next] && !tokens[next].raw.hasPrefix("#") {
                        words.append(tokens[next].raw.trimmingCharacters(in: CharacterSet(charactersIn: ",;")))
                        next += 1
                    }
                    if !words.isEmpty {
                        result.location = words.joined(separator: " ")
                        index = next - 1
                        continue
                    }
                }
                // Little words that only tied a time or a day to the sentence: "at 3", "on friday", "for an hour", "saat".
                let nextUsed = tokens.indices.contains(index + 1) && used[index + 1]
                let previousUsed = index > 0 && used[index - 1]
                if nextUsed && ["at", "on", "for", "from", "saat", "the", "this", "by", "until", "till"].contains(token.key) { continue }
                if previousUsed && ["gunu", "kadar", "sonra", "de", "da", "te", "ta"].contains(token.key) { continue }
                title.append(token.raw)
            }
            var text = title.joined(separator: " ")
                .trimmingCharacters(in: CharacterSet(charactersIn: " ,;:-–—").union(.whitespaces))
            if let first = text.first, first.isLowercase {
                let upper = String(first).uppercased(with: Locale(identifier: turkish ? "tr_TR" : "en_US"))
                text = upper + text.dropFirst()
            }
            result.title = text
        }
    }
}
