// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import SwiftUI

/// The habits section: one row a habit, the last seven days as small squares on the right, Done on hover. A click
/// opens the habits window with the whole year.
struct HabitsSection: View {
    let actions: PanelActions
    @Environment(\.panelOpen) private var panelOpen
    private let store = HabitStore.shared

    var body: some View {
        ForEach(store.habits) { HabitRow(habit: $0, actions: actions) }
            // A new day may have started since: the reminder names what's left today.
            .task(id: panelOpen) {
                guard panelOpen else { return }
                store.refreshDay()
                store.scheduleReminder()
            }
    }

    /// "2/3" when folded: done today out of all. All done is good news, so it takes the accent.
    static func summary(_ store: HabitStore) -> (text: String, color: Color) {
        let done = store.doneToday()
        return ("\(done)/\(store.habits.count)", done == store.habits.count ? Theme.accent : Theme.textMuted)
    }
}

private struct HabitRow: View {
    let habit: Habit
    let actions: PanelActions
    private let store = HabitStore.shared

    var body: some View {
        let today = store.today
        let count = habit.count(on: today)
        let done = habit.done(on: today)
        PanelRow(icon: .symbol(habit.symbol), title: habit.title, subtitle: subtitle(count: count, done: done, today: today),
                 action: {
                     actions.close()
                     HabitsWindow.show()
                 }) { hovering in
            if hovering {
                HStack(spacing: Theme.Spacing.m) {
                    if !done { InlineButton(habit.goal > 1 ? "+1" : L("Yaptım", "Done")) { store.tick(habit.id) } }
                    if store.canUndo(habit) { InlineButton(L("Geri al", "Undo")) { store.untick(habit.id) } }
                }
            } else {
                WeekStrip(habit: habit, today: today)
            }
        }
        .accessibilityHint(L("Yıllık ızgarayı açar", "Opens the year's grid"))
    }

    /// "3/8 · 5 days in a row": how far today is (for a goal above one) and the streak.
    private func subtitle(count: Int, done: Bool, today: Date) -> String {
        var parts: [String] = []
        if habit.goal > 1 && !done { parts.append("\(count)/\(habit.goal)") }
        let streak = HabitDays.streak(habit, today: today)
        if streak > 0 { parts.append(L("\(streak) gün üst üste", "\(streak) \(streak == 1 ? "day" : "days") in a row")) }
        return parts.joined(separator: " · ")
    }
}

/// The last seven days, oldest first, today on the right.
struct WeekStrip: View {
    let habit: Habit
    let today: Date

    var body: some View {
        let days = HabitDays.recent(7, today: today)
        HStack(spacing: Theme.dayGap) {
            ForEach(days, id: \.self) { day in
                DaySquare(level: HabitDays.level(count: habit.count(on: day), goal: habit.goal), size: Theme.dayCellSmall)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("Son 7 günde \(days.filter { habit.done(on: $0) }.count) gün", "\(days.filter { habit.done(on: $0) }.count) of the last 7 days"))
    }
}

/// One day: an empty square, or the accent from faint (started) to full (goal reached).
struct DaySquare: View {
    let level: Int
    var size: CGFloat = Theme.dayCell

    var body: some View {
        RoundedRectangle(cornerRadius: Theme.dayRadius, style: .continuous)
            .fill(Self.fill(level))
            .frame(width: size, height: size)
    }

    static func fill(_ level: Int) -> Color {
        switch level {
        case ...0: Theme.hover
        case 1: Theme.accent.opacity(0.3)
        case 2: Theme.accent.opacity(0.5)
        case 3: Theme.accent.opacity(0.75)
        default: Theme.accent
        }
    }
}
