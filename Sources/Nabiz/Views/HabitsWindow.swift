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

    /// A card holding a whole year: the weekday names, 53 weeks and the card's own inset on each side.
    static var yearCardWidth: CGFloat { labelColumn + 53 * (Theme.dayCell + Theme.dayGap) - Theme.dayGap + Theme.Spacing.m * 2 }

    /// As many weeks as fit in a card `width` wide, up to a year.
    static func weeks(fitting width: CGFloat) -> Int {
        let room = width - Theme.Spacing.m * 2 - labelColumn
        return min(53, max(8, Int(room / (Theme.dayCell + Theme.dayGap))))
    }
    private let store = HabitStore.shared

    var body: some View {
        let calendar = Calendar.current
        let created = calendar.startOfDay(for: habit.created)
        DayGrid(weeks: weeks, today: store.today,
                level: { HabitDays.level(count: habit.count(on: $0), goal: habit.goal) },
                // Before the habit was added: still clickable (to fill in a day), but faint, so an empty year doesn't
                // read as a year missed.
                faint: { $0 < created && habit.count(on: $0) == 0 },
                ring: { calendar.isDate($0, inSameDayAs: store.today) ? Theme.accent : nil },
                describe: { tooltip($0, habit.count(on: $0)) },
                tap: { store.set(habit.id, on: $0, count: HabitDays.next(count: habit.count(on: $0), goal: habit.goal)) }) {
            if habit.goal > 1 { HabitLegend() }
        }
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

/// A year of days laid out like GitHub's graph: month names over the columns, weekday names down the side, a
/// square a day. The habits and the journal share it, so both read the same way.
///
/// The squares are drawn in one Canvas rather than as a view each: a year is ~370 of them, and as views every step of
/// a window resize laid them all out again, which made dragging the edge stutter. One click and one hover handler
/// find the day under the pointer; the hovered day is named on the line below.
struct DayGrid<Trailing: View>: View {
    let weeks: Int
    var today = Date()
    /// 0 (nothing) to 4 (all done): the square's shade.
    let level: (Date) -> Int
    var faint: (Date) -> Bool = { _ in false }
    /// A 1 pt outline: today, or the picked day.
    var ring: (Date) -> Color? = { _ in nil }
    /// "29 November 2026 · done": shown under the grid while the pointer is on the day, and read by VoiceOver.
    let describe: (Date) -> String
    let tap: (Date) -> Void
    @ViewBuilder var trailing: () -> Trailing
    @State private var hovered: Date?

    private static var step: CGFloat { Theme.dayCell + Theme.dayGap }

    var body: some View {
        let calendar = Calendar.current
        let columns = HabitDays.weeks(weeks, today: today)
        let formatter = HabitGrid.formatter
        let width = CGFloat(columns.count) * Self.step - Theme.dayGap
        let height = 7 * Self.step - Theme.dayGap
        VStack(alignment: .leading, spacing: Theme.dayGap) {
            ZStack(alignment: .bottomLeading) {
                ForEach(columns.indices, id: \.self) { index in
                    if let month = monthStart(columns, index, calendar) {
                        Text(verbatim: formatter.shortMonthSymbols[month - 1]).font(Theme.small)
                            .foregroundStyle(Theme.textMuted).fixedSize()
                            .offset(x: CGFloat(index) * Self.step)
                    }
                }
            }
            .frame(width: width, height: Theme.Spacing.m, alignment: .bottomLeading)
            .padding(.leading, HabitGrid.labelColumn)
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
                Canvas { context, _ in
                    for (index, column) in columns.enumerated() {
                        for (row, day) in column.enumerated() {
                            guard let day else { continue }
                            let rect = CGRect(x: CGFloat(index) * Self.step, y: CGFloat(row) * Self.step, width: Theme.dayCell, height: Theme.dayCell)
                            let shape = Path(roundedRect: rect, cornerRadius: Theme.dayRadius, style: .continuous)
                            context.fill(shape, with: .color(DaySquare.fill(level(day)).opacity(faint(day) ? 0.4 : 1)))
                            let outline = hovered.map { calendar.isDate($0, inSameDayAs: day) } == true ? Theme.textMuted : ring(day)
                            if let outline {
                                context.stroke(Path(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), cornerRadius: Theme.dayRadius, style: .continuous),
                                               with: .color(outline), lineWidth: 1)
                            }
                        }
                    }
                }
                .frame(width: width, height: height)
                .contentShape(Rectangle())
                .onContinuousHover { phase in
                    switch phase {
                    case .active(let point): hovered = day(at: point, columns)
                    case .ended: hovered = nil
                    }
                }
                .gesture(SpatialTapGesture().onEnded { if let day = day(at: $0.location, columns) { tap(day) } })
                .accessibilityElement(children: .contain)
                .accessibilityChildren {
                    ForEach(columns.flatMap { $0.compactMap { $0 } }, id: \.self) { day in
                        Text(verbatim: describe(day)).accessibilityAddTraits(.isButton).accessibilityAction { tap(day) }
                    }
                }
            }
            HStack(spacing: Theme.Spacing.s) {
                Text(verbatim: hovered.map(describe) ?? " ").font(Theme.small).monospacedDigit().foregroundStyle(Theme.textMuted)
                    .lineLimit(1)
                    .accessibilityHidden(true)
                Spacer(minLength: Theme.Spacing.s)
                trailing()
            }
            .padding(.top, Theme.Spacing.xs)
            .frame(width: HabitGrid.labelColumn + width)
        }
    }

    /// The day under a point in the squares, if there is one (gaps count as the square before them).
    private func day(at point: CGPoint, _ columns: [[Date?]]) -> Date? {
        let column = Int(point.x / Self.step), row = Int(point.y / Self.step)
        guard point.x >= 0, point.y >= 0, columns.indices.contains(column), (0..<7).contains(row) else { return nil }
        return columns[column][row]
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
