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

    private var week: [Date] { (0..<7).map { date(23 + $0) } }

    @Test func barsSpanTheirDaysAndShareLines() {
        // A holiday Thursday to Saturday (ending at Sunday's midnight), a meeting on Thursday, one on Monday.
        let spans = [(start: date(26, 10), end: date(26, 11), allDay: false),
                     (start: date(26), end: date(29), allDay: true),
                     (start: date(23, 9), end: date(23, 10), allDay: false)]
        let row = CalendarLayout.row(spans, days: week, room: 4, calendar: calendar)
        let holiday = row.bars.first { $0.index == 1 }
        #expect(holiday == .init(index: 1, first: 3, last: 5, lane: 0))
        // The meeting on the holiday's first day goes under it; Monday's has the top line to itself.
        #expect(row.bars.first { $0.index == 0 }?.lane == 1)
        #expect(row.bars.first { $0.index == 2 }?.lane == 0)
        #expect(row.more == Array(repeating: 0, count: 7))
        #expect(row.lanes == 2)
    }

    @Test func aFullDaySaysHowManyMore() {
        let spans = (0..<5).map { (start: date(24, 9 + $0), end: date(24, 10 + $0), allDay: false) }
        let row = CalendarLayout.row(spans, days: week, room: 3, calendar: calendar)
        // Two lines of events, the third keeps "+3".
        #expect(row.bars.count == 2)
        #expect(row.more[1] == 3)
        // Exactly as many as fit: all shown.
        let fits = CalendarLayout.row(Array(spans.prefix(3)), days: week, room: 3, calendar: calendar)
        #expect(fits.bars.count == 3 && fits.more[1] == 0)
    }

    @Test func barsStartingBeforeTheRowAreCut() {
        let spans = [(start: date(20), end: date(25), allDay: true)]
        let row = CalendarLayout.row(spans, days: week, room: 2, calendar: calendar)
        #expect(row.bars == [.init(index: 0, first: 0, last: 1, lane: 0)])
    }

    @Test func clashesAreOverlapsNotTouches() {
        let spans = [(start: date(30, 9), end: date(30, 10)),
                     (start: date(30, 10), end: date(30, 11)),
                     (start: date(30, 10, 30), end: date(30, 12)),
                     (start: date(30, 14), end: date(30, 15))]
        #expect(CalendarLayout.clashes(spans) == [1, 2])
    }

    @Test func dragsSnapToQuarterHours() {
        let hour = 48.0
        #expect(CalendarLayout.minutes(hour * 1.1, hour: hour) == 60)
        #expect(CalendarLayout.minutes(-hour / 4, hour: hour) == -15)
        // Dragged up from 10:20 to 9:05: 9:00–10:30.
        let span = CalendarLayout.span(from: hour * (10 + 20 / 60), to: hour * (9 + 5 / 60), hour: hour)
        #expect(span.start == 9 * 60 && span.end == 10 * 60 + 30)
        // A click-sized drag still makes a quarter hour; the day's end holds.
        #expect(CalendarLayout.span(from: hour * 23.95, to: hour * 24.5, hour: hour) == (start: 23 * 60 + 45, end: 24 * 60))
    }
}
