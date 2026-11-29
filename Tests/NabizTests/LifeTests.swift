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

    @Test func noticesForDatesSoonAndBudgetsOver() {
        LifeStore.persists = false
        let store = LifeStore()
        let now = Date()
        var soon = LifeDate(title: "Soon", date: Calendar.current.date(byAdding: .day, value: 2, to: now) ?? now)
        soon.remindDays = 3
        var far = LifeDate(title: "Far", date: Calendar.current.date(byAdding: .day, value: 20, to: now) ?? now)
        far.remindDays = 3
        store.setDate(soon)
        store.setDate(far)
        store.setLimit(100, for: "Food")
        store.setEntry(BudgetEntry(date: now, amount: 150, category: "Food"))
        let notices = store.notices(now: now)
        #expect(notices.contains { $0.title == "Soon" })
        #expect(!notices.contains { $0.title == "Far" })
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
}
