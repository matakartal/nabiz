// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation
import Testing
@testable import Nabiz

/// Komuta's life pages: dates coming round, money a month, what needs you, the journal's streak and older files.
@MainActor
@Suite("Life")
struct LifeTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Istanbul") ?? .current
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? Date()
    }

    @Test func repeatingDatesComeRound() {
        var monthly = LifeDate(title: "Netflix", date: date(2026, 1, 15))
        monthly.repeats = .monthly
        #expect(calendar.isDate(monthly.next(after: date(2026, 11, 29), calendar: calendar), inSameDayAs: date(2026, 12, 15)))
        #expect(calendar.isDate(monthly.next(after: date(2026, 11, 15), calendar: calendar), inSameDayAs: date(2026, 11, 15)))
        var yearly = LifeDate(title: "Birthday", date: date(1990, 3, 2))
        yearly.repeats = .yearly
        #expect(calendar.isDate(yearly.next(after: date(2026, 11, 29), calendar: calendar), inSameDayAs: date(2027, 3, 2)))
        // A one-off date stays where it is, even after it passed.
        let once = LifeDate(title: "Tax", date: date(2026, 11, 1))
        #expect(once.next(after: date(2026, 11, 29), calendar: calendar) == once.date)
    }

    @Test func monthlyCostSpreadsYearlyOnes() {
        var monthly = LifeDate(title: "A", date: Date())
        monthly.repeats = .monthly
        monthly.amount = 100
        var yearly = LifeDate(title: "B", date: Date())
        yearly.repeats = .yearly
        yearly.amount = 1200
        var once = LifeDate(title: "C", date: Date())
        once.amount = 500
        #expect(monthly.monthly == 100 && yearly.monthly == 100 && once.monthly == 0)
    }

    @Test func noticesForBudgetsOverNotDates() {
        LifeStore.persists = false
        let store = LifeStore()
        let now = Date()
        var soon = LifeDate(title: "Soon", date: Calendar.current.date(byAdding: .day, value: 2, to: now) ?? now)
        soon.remindDays = 3
        store.setDate(soon)
        store.setLimit(100, for: "Food")
        store.setEntry(BudgetEntry(date: now, amount: 150, category: "Food"))
        let notices = store.notices(now: now)
        // Coming-up dates have no page any more, so they don't ask for attention either.
        #expect(!notices.contains { $0.title == "Soon" })
        #expect(notices.contains { $0.id == "budget:Food" })
    }

    @Test func journalStreakCountsBackFromYesterdayWhenTodayIsEmpty() {
        LifeStore.persists = false
        let store = LifeStore()
        let today = Date()
        for back in 1...3 {
            let day = Calendar.current.date(byAdding: .day, value: -back, to: today) ?? today
            store.setJournal(JournalDay(text: "x", mood: 3), on: HabitDays.key(day))
        }
        #expect(store.journalStreak(today: today) == 3)
        store.setJournal(JournalDay(text: "today", mood: 4), on: HabitDays.key(today))
        #expect(store.journalStreak(today: today) == 4)
        // Clearing a day's line and mood removes it.
        store.setJournal(JournalDay(), on: HabitDays.key(today))
        #expect(store.journal[HabitDays.key(today)] == nil)
    }

    @Test func goalsCountTheirOwnNumber() {
        var goal = LifeGoal(title: "Books")
        goal.target = 24
        goal.current = 6
        #expect(goal.fraction(goal.current) == 0.25)
        #expect(goal.fraction(30) == 1)
    }

    @Test func olderFilesStillOpen() throws {
        let json = #"{"dates":[{"title":"Rent","date":0}],"goals":[{"title":"Run"}]}"#
        let saved = try JSONDecoder().decode(LifeStore.Saved.self, from: Data(json.utf8))
        #expect(saved.dates.first?.title == "Rent" && saved.dates.first?.repeats == LifeRepeat.none && saved.dates.first?.remindDays == 3)
        #expect(saved.goals.first?.target == 10)
        #expect(saved.entries.isEmpty && saved.journal.isEmpty)
    }

    @Test func goalsKnowIfTheyAreOnTime() {
        let now = date(2026, 11, 30)
        var books = LifeGoal(title: "Books")
        books.target = 24
        books.created = date(2026, 1, 1)
        books.due = date(2026, 12, 31)
        // 22 in 11 months: two more in a month is on time.
        #expect(GoalProgress.state(books, value: 22, now: now, calendar: calendar) == .onTrack)
        // 10 in 11 months: the rest would take most of a year.
        if case .behind = GoalProgress.state(books, value: 10, now: now, calendar: calendar) {} else { Issue.record("expected behind") }
        #expect(GoalProgress.state(books, value: 24, now: now, calendar: calendar) == .done)
        // Nothing done yet: no pace to judge, but a week's share to aim for (14 left over 32 days).
        #expect(GoalProgress.state(books, value: 0, now: now, calendar: calendar) == .open)
        #expect(GoalProgress.perWeek(books, value: 10, now: now, calendar: calendar) == 14.0 / 32 * 7)
        books.due = date(2026, 11, 27)
        #expect(GoalProgress.state(books, value: 10, now: now, calendar: calendar) == .overdue(days: 3))
        #expect(GoalProgress.perWeek(books, value: 10, now: now, calendar: calendar) == nil)
        books.due = nil
        #expect(GoalProgress.state(books, value: 10, now: now, calendar: calendar) == .open)
    }

    @Test func journalStatsCountRunsMonthsAndMood() {
        let today = date(2026, 11, 30)
        var journal: [String: JournalDay] = [:]
        for day in ["2026-11-28", "2026-11-29", "2026-11-30", "2026-11-10", "2026-10-01", "2026-10-02", "2026-10-03", "2026-10-04"] {
            journal[day] = JournalDay(text: "x", mood: 0)
        }
        journal["2026-11-29"]?.mood = 5
        journal["2026-11-30"]?.mood = 3
        // A mood older than 30 days doesn't count towards the average.
        journal["2026-10-01"]?.mood = 1
        let stats = JournalStats(journal, today: today, calendar: calendar)
        #expect(stats.longest == 4)
        #expect(stats.thisMonth == 4 && stats.daysSoFar == 30)
        #expect(stats.averageMood == 4)
        #expect(JournalStats([:], today: today, calendar: calendar).averageMood == nil)
    }
}
