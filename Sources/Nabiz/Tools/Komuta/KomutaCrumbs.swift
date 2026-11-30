// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import Observation
import SwiftUI

// MARK: - Breadcrumbs

/// A breadcrumb's parent part: muted text that lights up under the pointer and goes there when clicked. The hover fill
/// reaches past the text, so the words stay where a plain label would put them.
struct CrumbButton: View {
    let title: String
    var symbol: String?
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) { CrumbLabel(title: title, symbol: symbol, hovering: hovering) }
            .buttonStyle(.plain)
            .onHover { hovering = $0 }
    }
}

/// A breadcrumb part with no page of its own (a sidebar group): a click lists the pages under it.
struct CrumbMenu<Content: View>: View {
    let title: String
    @ViewBuilder var content: () -> Content
    @State private var hovering = false

    var body: some View {
        Menu(content: content) { CrumbLabel(title: title, symbol: nil, hovering: hovering) }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
            .onHover { hovering = $0 }
    }
}

private struct CrumbLabel: View {
    let title: String
    let symbol: String?
    let hovering: Bool

    var body: some View {
        HStack(spacing: Theme.Spacing.xs) {
            if let symbol { Image(systemName: symbol) }
            Text(verbatim: title).lineLimit(1)
        }
        .font(Theme.body)
        .foregroundStyle(hovering ? Theme.text : Theme.textMuted)
        .background {
            RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous)
                .fill(hovering ? Theme.hover : .clear)
                .padding(.horizontal, -Theme.Spacing.xs)
                .padding(.vertical, -Theme.Spacing.xs / 2)
        }
        .contentShape(Rectangle())
    }
}

/// The "/" between two breadcrumb parts.
struct CrumbSeparator: View {
    var body: some View {
        Text(verbatim: "/").font(Theme.body).foregroundStyle(Theme.textMuted.opacity(0.6))
    }
}

// MARK: - Sheets

/// The sheets any part of Komuta can open (a page, its title bar's ⋯ menu, the overview), shown over the window by
/// `komutaSheets()` so each is in one place.
@MainActor
@Observable
final class KomutaSheets {
    static let shared = KomutaSheets()
    /// A habit being added (`Habit.new`) or changed.
    var habit: Habit?
    /// The markets, their alerts and the Hyperliquid account.
    var markets = false
    /// The books and the reading plans.
    var books = false
    /// Logging a weighing, from Health.
    var weight = false
    /// Choosing and ordering the overview's cards.
    var overview = false
}

extension View {
    /// Shows Komuta's shared sheets over this view: once, on the window's root.
    func komutaSheets() -> some View { modifier(KomutaSheetsModifier()) }
}

private struct KomutaSheetsModifier: ViewModifier {
    @Bindable private var sheets = KomutaSheets.shared

    func body(content: Content) -> some View {
        content
            .sheet(item: $sheets.habit) { HabitSheet(habit: $0) }
            .sheet(isPresented: $sheets.markets) { KomutaMarketsSheet() }
            .sheet(isPresented: $sheets.books) { KomutaBooksSheet() }
            .sheet(isPresented: $sheets.weight) { WeightSheet() }
            .sheet(isPresented: $sheets.overview) { OverviewEditorSheet() }
    }
}

// MARK: - Habit reminder in a menu

/// "Remind me if any are left" and its hour, for the habits page's ⋯ menu; the same settings as Settings → Habits.
struct HabitReminderMenu: View {
    var body: some View {
        Toggle(L("Kalanları hatırlat", "Remind me of what's left"), isOn: Binding(
            get: { Prefs.bool(Prefs.habitRemind) },
            set: { on in
                UserDefaults.standard.set(on, forKey: Prefs.habitRemind)
                if on { Notifier.shared.requestPermission(keepSetting: true) }
                HabitStore.shared.scheduleReminder()
            }))
        Picker(L("Hatırlatma saati", "Reminder time"), selection: Binding(
            get: { Prefs.int(Prefs.habitRemindHour) },
            set: { hour in
                UserDefaults.standard.set(hour, forKey: Prefs.habitRemindHour)
                HabitStore.shared.scheduleReminder()
            })) {
            ForEach(6..<24, id: \.self) { Text(verbatim: String(format: "%02d:00", $0)).tag($0) }
        }
        .disabled(!Prefs.bool(Prefs.habitRemind))
        Toggle(L("Panelde göster", "Show in the panel"), isOn: Binding(
            get: { Prefs.bool(Prefs.showHabits) },
            set: { on in
                UserDefaults.standard.set(on, forKey: Prefs.showHabits)
                HabitStore.shared.scheduleReminder()
            }))
    }
}

@MainActor
enum KomutaApps {
    /// Activity Monitor, for the Mac's pages.
    static func openActivityMonitor() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.ActivityMonitor") else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }
}
