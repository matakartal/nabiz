// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation

/// More of the calendar's arithmetic: bars across days, clashes, and times from a drag. Apart from the views so it can
/// be tested.
extension CalendarLayout {
    /// An event in a row of days (a week of the month, or the all-day row): from its first column to its last, and
    /// the line it sits on.
    struct Bar: Equatable {
        let index: Int
        let first: Int
        let last: Int
        var lane = 0
    }

    /// What a row of days shows when only `room` lines fit: the bars that fit, and per column how many are left out
    /// (said as "+N" on the last line, which is then kept free in that column).
    struct Row: Equatable {
        var bars: [Bar]
        var more: [Int]
        /// How many lines are used, at most `room`.
        var lanes: Int
    }

    /// Lays events out on a row of `days` (each a start of day), Calendar.app's way: all-day and multi-day events first
    /// as bars across their days, longest first, then the rest by start time; each takes the first line free across
    /// its days.
    static func row(_ spans: [(start: Date, end: Date, allDay: Bool)], days: [Date], room: Int, calendar: Calendar) -> Row {
        guard let firstDay = days.first, let lastDay = days.last else { return Row(bars: [], more: [], lanes: 0) }
        let rowEnd = calendar.date(byAdding: .day, value: 1, to: lastDay) ?? lastDay
        func column(_ date: Date) -> Int {
            let day = calendar.startOfDay(for: date)
            return min(max(calendar.dateComponents([.day], from: firstDay, to: day).day ?? 0, 0), days.count - 1)
        }
        // A timed event of under a day sits on the day it starts; anything longer, or all day, spans its days.
        var bars: [(bar: Bar, long: Bool, length: Int, start: Date)] = []
        for (index, span) in spans.enumerated() where span.end > firstDay && span.start < rowEnd {
            let long = span.allDay || span.end.timeIntervalSince(span.start) >= 24 * 3600
            let first = column(max(span.start, firstDay))
            // An end at midnight (how all-day events end) belongs to the day before.
            let last = long ? column(min(span.end, rowEnd).addingTimeInterval(-1)) : first
            bars.append((Bar(index: index, first: first, last: max(last, first)), long, last - first, span.start))
        }
        bars.sort {
            if $0.long != $1.long { return $0.long }
            if $0.long && $0.length != $1.length { return $0.length > $1.length }
            if $0.bar.first != $1.bar.first { return $0.bar.first < $1.bar.first }
            return $0.start < $1.start
        }
        var taken: [[Bool]] = []
        var placed: [Bar] = []
        for entry in bars {
            var bar = entry.bar
            var lane = 0
            while lane < taken.count && (bar.first...bar.last).contains(where: { taken[lane][$0] }) { lane += 1 }
            if lane == taken.count { taken.append(Array(repeating: false, count: days.count)) }
            for column in bar.first...bar.last { taken[lane][column] = true }
            bar.lane = lane
            placed.append(bar)
        }
        var count = Array(repeating: 0, count: days.count)
        for bar in placed { for column in bar.first...bar.last { count[column] += 1 } }
        // A bar shows on a line above the last, or on the last when none of its days has more than fits.
        let shown = placed.filter { bar in
            room > 0 && (bar.lane < room - 1 || (bar.lane == room - 1 && (bar.first...bar.last).allSatisfy { count[$0] <= room }))
        }
        var more = count
        for bar in shown { for column in bar.first...bar.last { more[column] -= 1 } }
        let lanes = min(taken.count, room)
        return Row(bars: shown, more: more, lanes: lanes)
    }

    /// Which timed events clash with another (overlap by more than touching ends): their indexes.
    static func clashes(_ spans: [(start: Date, end: Date)]) -> Set<Int> {
        let order = spans.indices.sorted { spans[$0].start < spans[$1].start }
        var found: Set<Int> = []
        var open: [Int] = []
        for index in order {
            open.removeAll { spans[$0].end <= spans[index].start }
            if !open.isEmpty {
                found.insert(index)
                found.formUnion(open)
            }
            open.append(index)
        }
        return found
    }

    /// A distance down the hours as minutes, to the nearest `step` (15 minutes): a drag moves an event in quarters.
    static func minutes(_ points: Double, hour: Double, step: Int = 15) -> Int {
        guard hour > 0 else { return 0 }
        return Int((points / hour * 60 / Double(step)).rounded()) * step
    }

    /// A drag from one height to another on a day, as a start and end to the quarter hour: at least a quarter, and
    /// within the day, whichever way it went.
    static func span(from: Double, to: Double, hour: Double, step: Int = 15) -> (start: Int, end: Int) {
        let top = min(from, to), bottom = max(from, to)
        let start = min(max(Int((top / hour * 60 / Double(step)).rounded(.down)) * step, 0), 24 * 60 - step)
        let end = min(max(Int((bottom / hour * 60 / Double(step)).rounded(.up)) * step, start + step), 24 * 60)
        return (start, end)
    }
}
