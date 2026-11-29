// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import EventKit
import Foundation
import Testing
@testable import Nabiz

/// Komuta's calendar: weeks and months, overlapping events side by side, and free time.
@Suite("Calendar layout")
struct CalendarLayoutTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Istanbul") ?? .current
        calendar.firstWeekday = 2
        return calendar
    }

    private func date(_ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour, minute: minute)) ?? Date()
    }

    @Test func weekStartsOnTheLocalesFirstDay() {
        let week = CalendarLayout.week(of: date(29), calendar: calendar)
        #expect(week.count == 7)
        #expect(week.first == date(23))
        #expect(calendar.component(.weekday, from: week[0]) == 2)
    }

    @Test func monthGridCoversTheMonthInWholeWeeks() {
        let grid = CalendarLayout.monthGrid(for: date(15), calendar: calendar)
        #expect(grid.count == 42)
        // 1 November 2026 is a Sunday: with Monday first, the grid starts on Monday 26 October.
        #expect(grid.first == calendar.date(from: DateComponents(year: 2026, month: 10, day: 26)))
        #expect(grid.contains(date(1)) && grid.contains(date(30)))
        // November 2026 starts on a Sunday, so it needs six rows with Monday first.
        #expect(CalendarLayout.weeks(in: grid, month: date(15), calendar: calendar) == 6)
    }

    @Test func overlappingEventsShareColumns() {
        let spans = [(start: date(30, 9), end: date(30, 10)),
                     (start: date(30, 9, 30), end: date(30, 11)),
                     (start: date(30, 10, 30), end: date(30, 12)),
                     (start: date(30, 14), end: date(30, 15))]
        let slots = CalendarLayout.columns(spans)
        #expect(slots[0] == .init(column: 0, columns: 2))
        #expect(slots[1] == .init(column: 1, columns: 2))
        // Starts after the first ends: it takes the first column again, in the same group.
        #expect(slots[2] == .init(column: 0, columns: 2))
        // Alone later in the day: the whole width.
        #expect(slots[3] == .init(column: 0, columns: 1))
    }

    @Test func freeTimeBetweenMeetings() {
        let busy = [(start: date(30, 10), end: date(30, 11)),
                    (start: date(30, 10, 30), end: date(30, 12)),
                    (start: date(30, 12, 15), end: date(30, 13))]
        let free = CalendarLayout.free(busy: busy, from: date(30, 9), to: date(30, 18))
        // 12:00–12:15 is too short to count.
        #expect(free.map(\.start) == [date(30, 9), date(30, 13)])
        #expect(free.map(\.end) == [date(30, 10), date(30, 18)])
    }

    @Test func accountsAreNamedByKind() {
        #expect(CalendarAgenda.kind(.mobileMe, title: "iCloud") == "iCloud")
        #expect(CalendarAgenda.kind(.calDAV, title: "Google") == "Google")
        #expect(CalendarAgenda.kind(.calDAV, title: "someone@gmail.com") == "Google")
        #expect(CalendarAgenda.kind(.calDAV, title: "Fastmail") == "CalDAV")
        #expect(CalendarAgenda.kind(.exchange, title: "Work") == "Exchange")
    }

    @Test func aFullDayHasNoFreeTime() {
        let free = CalendarLayout.free(busy: [(start: date(30, 8), end: date(30, 19))], from: date(30, 9), to: date(30, 18))
        #expect(free.isEmpty)
    }
}
