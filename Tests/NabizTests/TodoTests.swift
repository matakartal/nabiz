// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation
import Testing
@testable import Nabiz

/// To-dos: the date and priority written in a checklist line, and a to-do typed in words.
@MainActor
@Suite("Todos")
struct TodoTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Istanbul") ?? .current
        return calendar
    }

    /// Sunday 29 November 2026, 20:00.
    private var now: Date { calendar.date(from: DateComponents(year: 2026, month: 11, day: 29, hour: 20))! }

    private func day(_ month: Int, _ day: Int, _ hour: Int? = nil, _ minute: Int = 0, year: Int = 2026) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour ?? 0, minute: hour == nil ? 0 : minute))!
    }

    @Test func readsAndWritesTheLine() {
        let meta = TodoMeta.parse("Pay rent 📅 2026-12-01 09:30 ⏫", calendar: calendar)
        #expect(meta.title == "Pay rent")
        #expect(meta.due == day(12, 1, 9, 30))
        #expect(meta.timed)
        #expect(meta.priority == .high)
        #expect(meta.body(calendar: calendar) == "Pay rent 📅 2026-12-01 09:30 ⏫")

        let plain = TodoMeta.parse("call Ali", calendar: calendar)
        #expect(plain == TodoMeta(title: "call Ali"))
        #expect(plain.body(calendar: calendar) == "call Ali")

        let allDay = TodoMeta.parse("Taxes 🔼 📅 2026-12-31", calendar: calendar)
        #expect(allDay.title == "Taxes" && !allDay.timed && allDay.priority == .medium && allDay.due == day(12, 31))
    }

    /// A date in other digits (Arabic-Indic, say) is left as text instead of stopping the app.
    @Test func otherDigitsAreNotADate() {
        let meta = TodoMeta.parse("x 📅 ٢٠٢٦-١٢-٠١", calendar: calendar)
        #expect(meta.due == nil)
    }

    @Test func findsTheChecklistLines() {
        let note = Note(text: "# List\n- [ ] one 📅 2026-12-01\n  * [x] two\nplain\n- [] not one")
        let todos = note.text.components(separatedBy: "\n").enumerated().compactMap { NoteTodo(note: note, line: $0.offset, text: $0.element) }
        #expect(todos.map(\.body) == ["one 📅 2026-12-01", "two"])
        #expect(todos.map(\.done) == [false, true])
        #expect(todos[1].line(body: "three") == "  * [x] three")
    }

    @Test func understandsWords() {
        let tomorrow = TodoQuick.parse("Faturayı öde yarın 10:00 !", now: now, calendar: calendar)
        #expect(tomorrow.title == "Faturayı öde")
        #expect(tomorrow.due == day(11, 30, 10))
        #expect(tomorrow.timed)
        #expect(tomorrow.priority == .medium)

        let friday = TodoQuick.parse("call Ali friday !!", now: now, calendar: calendar)
        #expect(friday.title == "call Ali" && friday.due == day(12, 4) && !friday.timed && friday.priority == .high)

        #expect(TodoQuick.parse("doğum günü 5 aralık", now: now, calendar: calendar).due == day(12, 5))
        #expect(TodoQuick.parse("dentist dec 5", now: now, calendar: calendar).due == day(12, 5))
        #expect(TodoQuick.parse("rapor 5.1", now: now, calendar: calendar).due == day(1, 5, year: 2027))
        #expect(TodoQuick.parse("süt al öbür gün", now: now, calendar: calendar).due == day(12, 1))
        #expect(TodoQuick.parse("toplantı saat 15", now: now, calendar: calendar).due == day(11, 30, 15))
    }

    @Test func aTimeAloneIsTodayOrTomorrow() {
        // 21:30 is still ahead tonight; 9:00 has passed, so it's tomorrow morning.
        #expect(TodoQuick.parse("call 21:30", now: now, calendar: calendar).due == day(11, 29, 21, 30))
        #expect(TodoQuick.parse("call 9:00", now: now, calendar: calendar).due == day(11, 30, 9))
    }

    @Test func leavesOtherWordsAlone() {
        let meta = TodoQuick.parse("read chapter 5 of the book", now: now, calendar: calendar)
        #expect(meta.title == "read chapter 5 of the book")
        #expect(meta.due == nil && meta.priority == .none)
    }

    @Test func overdueAndToday() {
        let late = TodoMeta(title: "x", due: day(11, 28))
        let earlierToday = TodoMeta(title: "x", due: day(11, 29, 9), timed: true)
        let today = TodoMeta(title: "x", due: day(11, 29))
        #expect(TodoDates.overdue(late, now: now, calendar: calendar))
        #expect(TodoDates.overdue(earlierToday, now: now, calendar: calendar))
        #expect(!TodoDates.overdue(today, now: now, calendar: calendar))
        #expect(TodoDates.isToday(today, now: now, calendar: calendar))
    }
}
