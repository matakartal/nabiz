// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import SwiftUI

/// Every habit's year as a grid of days, like GitHub's contribution graph: a column a week, darker for more done.
/// Clicking a square fills in a day you forgot (or clears one ticked by mistake).
@MainActor
enum HabitsWindow {
    private static var window: NSWindow?

    static func show() {
        if window == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: HabitsView()))
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.isMovableByWindowBackground = true
            window.isReleasedWhenClosed = false
            window.backgroundColor = .clear
            window.isOpaque = false
            window.minSize = NSSize(width: 420, height: 320)
            window.setContentSize(NSSize(width: 860, height: 560))
            window.setFrameAutosaveName("NabizHabits")
            if window.frame.origin == .zero { window.center() }
            self.window = window
        }
        window?.title = L("Nabız · Alışkanlıklar", "Nabız · Habits")
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
}

struct HabitsView: View {
    @AppStorage(Prefs.language) private var language = "system"
    private let store = HabitStore.shared

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: Theme.Spacing.m) {
                // Room for the window's close, minimise and zoom buttons.
                Color.clear.frame(width: Theme.Spacing.xxl * 2)
                Text(L("Alışkanlıklar", "Habits")).font(Theme.bodyStrong).foregroundStyle(Theme.text)
                Spacer(minLength: Theme.Spacing.s)
                Button(L("Düzenle…", "Edit…")) { SettingsWindow.show(.habits) }
                    .buttonStyle(TextButtonStyle(font: Theme.body, color: Theme.textMuted))
            }
            .padding(.horizontal, Theme.Spacing.l)
            .frame(height: Theme.Spacing.xxl + Theme.Spacing.m)
            Rectangle().fill(Theme.hairline).frame(height: 1)
            if store.habits.isEmpty {
                empty
            } else {
                GeometryReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: Theme.Spacing.xl) {
                            ForEach(store.habits) { HabitBlock(habit: $0, weeks: weeks(for: proxy.size.width)) }
                        }
                        .padding(Theme.Spacing.xl)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
        .frame(minWidth: 420, minHeight: 320)
        .background(MenuMaterial().ignoresSafeArea())
        .appearanceRoot(opaqueFill: Theme.surface)
        .id(language)
        .onAppear { store.refreshDay() }
    }

    /// As many weeks as fit, up to a year.
    private func weeks(for width: CGFloat) -> Int {
        let room = width - Theme.Spacing.xl * 2 - HabitGrid.labelColumn
        return min(53, max(8, Int(room / (Theme.dayCell + Theme.dayGap))))
    }

    private var empty: some View {
        VStack(spacing: Theme.Spacing.m) {
            Spacer()
            Image(systemName: "square.grid.3x3").font(Theme.title).foregroundStyle(Theme.textMuted)
            Text(L("Henüz alışkanlık yok", "No habits yet")).font(Theme.bodyStrong).foregroundStyle(Theme.text)
            Text(L("Her gün yapmak istediğin bir şey ekle; yaptığın günler burada yeşillenir.",
                   "Add something you want to do every day; the days you do it fill in here."))
                .font(Theme.small).foregroundStyle(Theme.textMuted).multilineTextAlignment(.center)
            Button(L("Alışkanlık ekle…", "Add a habit…")) { SettingsWindow.show(.habits) }
            Spacer()
        }
        .padding(Theme.Spacing.xl)
        .frame(maxWidth: .infinity)
    }
}

/// A habit's name, its streaks and its grid.
private struct HabitBlock: View {
    let habit: Habit
    let weeks: Int

    var body: some View {
        let streak = HabitDays.streak(habit, today: HabitStore.shared.today), longest = HabitDays.longest(habit), total = HabitDays.total(habit)
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            HStack(spacing: Theme.Spacing.s) {
                Image(systemName: habit.symbol).font(Theme.body).foregroundStyle(Theme.textMuted)
                    .frame(width: Theme.menuIcon)
                Text(verbatim: habit.title).font(Theme.bodyStrong).foregroundStyle(Theme.text).lineLimit(1)
                if habit.goal > 1 {
                    Text(L("günde \(habit.goal)", "\(habit.goal) a day")).font(Theme.small).foregroundStyle(Theme.textMuted)
                }
                Spacer(minLength: Theme.Spacing.s)
                Text(L("Seri \(streak) · En uzun \(longest) · Toplam \(total) gün",
                       "Streak \(streak) · Longest \(longest) · \(total) \(total == 1 ? "day" : "days") in all"))
                    .font(Theme.small).monospacedDigit().foregroundStyle(Theme.textMuted).lineLimit(1)
            }
            HabitGrid(habit: habit, weeks: weeks)
            if habit.goal > 1 { legend }
        }
        // As wide as the grid, so the streaks end over its last column.
        .fixedSize(horizontal: true, vertical: false)
    }
}

private extension HabitBlock {
    /// "Less ▢▢▢▢▢ More", for a habit done several times a day, where the shades mean something.
    var legend: some View {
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
    private let store = HabitStore.shared

    var body: some View {
        let calendar = Calendar.current
        let columns = HabitDays.weeks(weeks, today: store.today)
        let formatter = Self.formatter
        VStack(alignment: .leading, spacing: Theme.dayGap) {
            HStack(spacing: Theme.dayGap) {
                Color.clear.frame(width: Self.labelColumn - Theme.dayGap, height: 1)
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
                        Color.clear.frame(width: Self.labelColumn - Theme.dayGap, height: Theme.dayCell)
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

    private func square(_ day: Date) -> some View {
        let count = habit.count(on: day)
        return DaySquare(level: HabitDays.level(count: count, goal: habit.goal))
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
        return "\(date) · \(state)"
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

    // Made once per language: a grid asks for hundreds of dates.
    private static let formatters = ["tr_TR", "en_US"].map { make($0, template: nil) }
    private static let dayFormatters = ["tr_TR", "en_US"].map { make($0, template: "d MMMM yyyy EEEE") }
    private static var formatter: DateFormatter { formatters[Prefs.isTurkish ? 0 : 1] }
    private static var dayFormatter: DateFormatter { dayFormatters[Prefs.isTurkish ? 0 : 1] }

    private static func make(_ locale: String, template: String?) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: locale)
        if let template { formatter.setLocalizedDateFormatFromTemplate(template) }
        return formatter
    }
}
