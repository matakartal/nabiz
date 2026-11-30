// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import SwiftUI

/// Habits, a page of Komuta: every habit's year as a grid of days, like GitHub's contribution graph, a column a week,
/// darker for more done. Clicking a square fills in a day you forgot (or clears one ticked by mistake).
@MainActor
enum HabitsWindow {
    /// Opens Komuta on its habits page.
    static func show() { KomutaWindow.show(.habits) }
}

/// "Less ▢▢▢▢▢ Goal" under a habit done several times a day, where the shades mean something.
struct HabitLegend: View {
    var body: some View {
        HStack(spacing: Theme.dayGap) {
            Spacer(minLength: 0)
            Text(L("Az", "Less")).font(Theme.small).foregroundStyle(Theme.textMuted)
                .padding(.trailing, Theme.Spacing.xs)
            ForEach(0...4, id: \.self) { DaySquare(level: $0) }
            Text(L("Tamam", "Goal")).font(Theme.small).foregroundStyle(Theme.textMuted)
                .padding(.leading, Theme.Spacing.xs)
        }
        .accessibilityHidden(true)
    }
}

/// Month names over the columns, weekday names down the side, a square a day.
struct HabitGrid: View {
    let habit: Habit
    let weeks: Int
    /// Room on the left for the weekday names.
    static let labelColumn: CGFloat = Theme.Spacing.xxl

    /// As many weeks as fit in a card `width` wide, up to a year.
    static func weeks(fitting width: CGFloat) -> Int {
        let room = width - Theme.Spacing.m * 2 - labelColumn
        return min(53, max(8, Int(room / (Theme.dayCell + Theme.dayGap))))
    }
    private let store = HabitStore.shared

    var body: some View {
        DayGrid(weeks: weeks, today: store.today) { square($0) }
    }

    private func square(_ day: Date) -> some View {
        let count = habit.count(on: day)
        let calendar = Calendar.current
        let isToday = calendar.isDate(day, inSameDayAs: store.today)
        // Before the habit was added: still clickable (to fill in a day), but faint, so an empty year doesn't read as
        // a year missed.
        let before = count == 0 && day < calendar.startOfDay(for: habit.created)
        return DaySquare(level: HabitDays.level(count: count, goal: habit.goal))
            .opacity(before ? 0.4 : 1)
            .overlay {
                if isToday {
                    RoundedRectangle(cornerRadius: Theme.dayRadius, style: .continuous)
                        .strokeBorder(Theme.accent, lineWidth: 1)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { store.set(habit.id, on: day, count: HabitDays.next(count: count, goal: habit.goal)) }
            .help(tooltip(day, count))
            .accessibilityElement()
            .accessibilityLabel(tooltip(day, count))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { store.set(habit.id, on: day, count: HabitDays.next(count: count, goal: habit.goal)) }
    }

    /// "29 November 2026 · done", "3/8", "not done".
    private func tooltip(_ day: Date, _ count: Int) -> String {
        let date = Self.dayFormatter.string(from: day)
        let state: String
        if count >= max(habit.goal, 1) {
            state = L("yapıldı", "done")
        } else if count > 0 {
            state = "\(count)/\(habit.goal)"
        } else {
            state = L("yapılmadı", "not done")
        }
        let today = Calendar.current.isDate(day, inSameDayAs: store.today) ? L(" · bugün", " · today") : ""
        return "\(date) · \(state)\(today)"
    }

    // Made once per language: a grid asks for hundreds of dates.
    private static let formatters = ["tr_TR", "en_US"].map { make($0, template: nil) }
    private static let dayFormatters = ["tr_TR", "en_US"].map { make($0, template: "d MMMM yyyy EEEE") }
    static var formatter: DateFormatter { formatters[Prefs.isTurkish ? 0 : 1] }
    private static var dayFormatter: DateFormatter { dayFormatters[Prefs.isTurkish ? 0 : 1] }

    private static func make(_ locale: String, template: String?) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: locale)
        if let template { formatter.setLocalizedDateFormatFromTemplate(template) }
        return formatter
    }
}

/// A year of days laid out like GitHub's graph: month names over the columns, weekday names down the side, and a
/// square a day drawn by the caller. The habits and the journal share it, so both read the same way.
struct DayGrid<Square: View>: View {
    let weeks: Int
    var today = Date()
    @ViewBuilder let square: (Date) -> Square

    var body: some View {
        let calendar = Calendar.current
        let columns = HabitDays.weeks(weeks, today: today)
        let formatter = HabitGrid.formatter
        VStack(alignment: .leading, spacing: Theme.dayGap) {
            HStack(spacing: Theme.dayGap) {
                Color.clear.frame(width: HabitGrid.labelColumn - Theme.dayGap, height: 1)
                ForEach(columns.indices, id: \.self) { index in
                    Color.clear.frame(width: Theme.dayCell, height: Theme.Spacing.m)
                        .overlay(alignment: .bottomLeading) {
                            if let month = monthStart(columns, index, calendar) {
                                Text(verbatim: formatter.shortMonthSymbols[month - 1]).font(Theme.small)
                                    .foregroundStyle(Theme.textMuted).fixedSize()
                            }
                        }
                }
            }
            HStack(alignment: .top, spacing: Theme.dayGap) {
                VStack(alignment: .leading, spacing: Theme.dayGap) {
                    ForEach(0..<7, id: \.self) { row in
                        Color.clear.frame(width: HabitGrid.labelColumn - Theme.dayGap, height: Theme.dayCell)
                            .overlay(alignment: .leading) {
                                // Every other weekday, as on GitHub, so the names don't crowd.
                                if row % 2 == 1 {
                                    Text(verbatim: weekday(row, calendar, formatter)).font(Theme.small)
                                        .foregroundStyle(Theme.textMuted).fixedSize()
                                }
                            }
                    }
                }
                ForEach(columns.indices, id: \.self) { index in
                    VStack(spacing: Theme.dayGap) {
                        ForEach(0..<7, id: \.self) { row in
                            if let day = columns[index][row] { square(day) } else { Color.clear.frame(width: Theme.dayCell, height: Theme.dayCell) }
                        }
                    }
                }
            }
        }
    }

    /// The month to name over a column: the one starting in that week (never over the first column, where it would
    /// be cut off).
    private func monthStart(_ columns: [[Date?]], _ index: Int, _ calendar: Calendar) -> Int? {
        guard index > 0, index < columns.count - 1 else { return nil }
        let first = columns[index].compactMap { $0 }.first { calendar.component(.day, from: $0) == 1 }
        return first.map { calendar.component(.month, from: $0) }
    }

    /// The weekday on a row, counted from the calendar's first weekday.
    private func weekday(_ row: Int, _ calendar: Calendar, _ formatter: DateFormatter) -> String {
        let symbols = formatter.shortWeekdaySymbols ?? []
        let index = (calendar.firstWeekday - 1 + row) % 7
        return symbols.indices.contains(index) ? symbols[index] : ""
    }
}
