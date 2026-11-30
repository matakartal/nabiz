// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation
import Testing
@testable import Nabiz

/// Habits: day keys, streaks (a day not over yet doesn't break one), shades of the grid, and how the grid's weeks
/// line up with the calendar.
@Suite("Habits")
struct HabitsTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Istanbul") ?? .current
        calendar.firstWeekday = 2
        return calendar
    }

    private func day(_ text: String) -> Date { HabitDays.date(from: text, calendar: calendar) ?? Date.distantPast }

    private func habit(_ days: [String], goal: Int = 1, count: Int? = nil) -> Habit {
        var habit = Habit(name: "Spor", symbol: "figure.run", goal: goal)
        for key in days { habit.days[key] = count ?? goal }
        return habit
    }

    @Test func keysAreTheLocalDay() {
        #expect(HabitDays.key(day("2026-11-29"), calendar: calendar) == "2026-11-29")
        #expect(HabitDays.key(day("2026-03-05").addingTimeInterval(23 * 3600), calendar: calendar) == "2026-03-05")
    }

    @Test func streakCountsUpToTodayOrYesterday() {
        let today = day("2026-11-29").addingTimeInterval(15 * 3600)
        // Done today and the two days before.
        #expect(HabitDays.streak(habit(["2026-11-27", "2026-11-28", "2026-11-29"]), today: today, calendar: calendar) == 3)
        // Not yet today: the streak still stands up to yesterday.
        #expect(HabitDays.streak(habit(["2026-11-27", "2026-11-28"]), today: today, calendar: calendar) == 2)
        // A missed yesterday ends it.
        #expect(HabitDays.streak(habit(["2026-11-26", "2026-11-27"]), today: today, calendar: calendar) == 0)
        #expect(HabitDays.streak(habit([]), today: today, calendar: calendar) == 0)
    }

    @Test func aDayBelowTheGoalDoesNotCount() {
        let today = day("2026-11-29")
        var water = habit(["2026-11-28"], goal: 8)
        water.days["2026-11-29"] = 5
        #expect(!water.done(on: today, calendar: calendar))
        #expect(HabitDays.streak(water, today: today, calendar: calendar) == 1)
        #expect(HabitDays.total(water) == 1)
    }

    @Test func longestRunAcrossMonths() {
        let runs = habit(["2026-01-30", "2026-01-31", "2026-02-01", "2026-02-02", "2026-02-10", "2026-02-11"])
        #expect(HabitDays.longest(runs, calendar: calendar) == 4)
        #expect(HabitDays.longest(habit([]), calendar: calendar) == 0)
    }

    @Test func levelsShadeTowardsTheGoal() {
        #expect(HabitDays.level(count: 0, goal: 1) == 0)
        #expect(HabitDays.level(count: 1, goal: 1) == 4)
        #expect(HabitDays.level(count: 1, goal: 8) == 1)
        #expect(HabitDays.level(count: 4, goal: 8) == 2)
        #expect(HabitDays.level(count: 7, goal: 8) == 3)
        #expect(HabitDays.level(count: 9, goal: 8) == 4)
        #expect(HabitDays.level(count: 2, goal: 0) == 4)
    }

    @Test func clickingASquareCyclesBackToNone() {
        #expect(HabitDays.next(count: 0, goal: 1) == 1)
        #expect(HabitDays.next(count: 1, goal: 1) == 0)
        #expect(HabitDays.next(count: 2, goal: 3) == 3)
        #expect(HabitDays.next(count: 3, goal: 3) == 0)
    }

    @Test func weeksStartOnTheCalendarsFirstDayAndEndToday() {
        // 29 November 2026 is a Sunday; weeks start on Monday here.
        let today = day("2026-11-29").addingTimeInterval(10 * 3600)
        let grid = HabitDays.weeks(3, today: today, calendar: calendar)
        #expect(grid.count == 3)
        #expect(grid.allSatisfy { $0.count == 7 })
        #expect(grid[2][0].map { HabitDays.key($0, calendar: calendar) } == "2026-11-23")
        #expect(grid[2][6].map { HabitDays.key($0, calendar: calendar) } == "2026-11-29")
        #expect(grid[0][0].map { HabitDays.key($0, calendar: calendar) } == "2026-11-09")

        // On a Wednesday the last column stops after it.
        let wednesday = HabitDays.weeks(1, today: day("2026-11-25"), calendar: calendar)
        #expect(wednesday[0].compactMap { $0 }.count == 3)
        #expect(wednesday[0][3] == nil)
    }

    @Test func recentDaysEndToday() {
        let days = HabitDays.recent(7, today: day("2026-03-02"), calendar: calendar).map { HabitDays.key($0, calendar: calendar) }
        #expect(days == ["2026-02-24", "2026-02-25", "2026-02-26", "2026-02-27", "2026-02-28", "2026-03-01", "2026-03-02"])
    }

    @Test func rateCountsFromTheStartAndTodayOnlyOnceDone() {
        let today = day("2026-11-29").addingTimeInterval(15 * 3600)
        var started = habit(["2026-11-27"])
        started.created = day("2026-11-27")
        // Two days over (27 done, 28 missed), today not done yet: 50%.
        #expect(HabitDays.rate(started, today: today, calendar: calendar) == 50)
        // Done today too: 2 of 3.
        started.days["2026-11-29"] = 1
        #expect(HabitDays.rate(started, today: today, calendar: calendar) == 67)
        // Started today and not done: nothing to count yet.
        var fresh = habit([])
        fresh.created = today
        #expect(HabitDays.rate(fresh, today: today, calendar: calendar) == nil)
        // A day filled in before the habit was added counts from there; the window stops at 30 days.
        var old = habit(["2026-01-01"])
        old.created = today
        #expect(HabitDays.rate(old, today: today, calendar: calendar) == 0)
    }

    @Test func savedHabitsReadBack() throws {
        let saved = habit(["2026-11-29"], goal: 2)
        let data = try JSONEncoder().encode([saved])
        let read = try JSONDecoder().decode([Habit].self, from: data)
        #expect(read == [saved])
    }
}
