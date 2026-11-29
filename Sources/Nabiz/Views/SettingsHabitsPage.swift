// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import SwiftUI

/// Settings → Habits: whether they show, the list (name, icon, times a day, order), adding one, and a reminder.
struct HabitsPage: View {
    @AppStorage(Prefs.showHabits) private var show = true
    @AppStorage(Prefs.habitRemind) private var remind = false
    @AppStorage(Prefs.habitRemindHour) private var hour = 21
    @State private var newName = ""
    @State private var newSymbol = "checkmark.circle"
    private let store = HabitStore.shared

    var body: some View {
        Form {
            Section {} header: { PageHeader(page: .habits) }
            SettingsSection("habits.main") {
                Toggle(L("Panelde göster", "Show in the panel"), isOn: $show)
                    .onChange(of: show) { store.scheduleReminder() }
                Button(L("Yıllık ızgarayı aç", "Open the year's grid")) { HabitsWindow.show() }
                    .disabled(store.habits.isEmpty)
            } footer: {
                Footnote(L("Her alışkanlık panelde bir satırdır: sağda son yedi gün, üstüne gelince Yaptım. Satıra tıklayınca GitHub'daki gibi yılın tamamı açılır; bir kareye tıklayıp unuttuğun bir günü doldurabilirsin. Hepsi bu Mac'te kalır.",
                           "Each habit is a row in the panel: the last seven days on the right, Done on hover. Click the row to see the whole year, like GitHub's graph; click a square to fill in a day you forgot. It all stays on this Mac."))
            }
            SettingsSection("habits.list") {
                ForEach(store.habits) { HabitEditRow(habit: $0, first: $0.id == store.habits.first?.id, last: $0.id == store.habits.last?.id) }
                HStack {
                    SymbolMenu(symbol: $newSymbol)
                    TextField("", text: $newName, prompt: Text(L("Yeni alışkanlık", "New habit"))).labelsHidden()
                        .onSubmit(addNew)
                    Button(L("Ekle", "Add"), action: addNew)
                        .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                Menu(L("Hazır olanlardan ekle", "Add a ready-made one")) {
                    if store.reading == nil {
                        Button(L("Okuma planı", "Reading plan")) { store.addReading() }
                        Divider()
                    }
                    ForEach(HabitStore.presets, id: \.symbol) { preset in
                        Button(L(preset.tr, preset.en)) { store.add(name: L(preset.tr, preset.en), symbol: preset.symbol, goal: preset.goal) }
                    }
                }
            } header: {
                SectionTitle(L("Alışkanlıklar", "Habits"))
            } footer: {
                Footnote(L("Günde birden çok kez yapılan bir şey için (8 bardak su gibi) sayıyı artır: kare her seferinde biraz koyulaşır. Okuma planı alışkanlığı Günün sözü'ndeki planla birlikte işler: birinde Okudum deyince öbürü de işaretlenir.",
                           "For something done more than once a day (8 glasses of water), raise the count: the square darkens a little each time. The reading plan habit works with the plan in Quote of the Day: Done in one ticks the other."))
            }
            SettingsSection("habits.remind") {
                Toggle(L("Kalan olursa hatırlat", "Remind me if any are left"), isOn: $remind)
                    .onChange(of: remind) {
                        if remind { Notifier.shared.requestPermission(keepSetting: true) }
                        store.scheduleReminder()
                    }
                if remind {
                    Picker(L("Saat", "Time"), selection: $hour) {
                        ForEach(6..<24, id: \.self) { Text(verbatim: String(format: "%02d:00", $0)).tag($0) }
                    }
                    .onChange(of: hour) { store.scheduleReminder() }
                }
            } header: {
                SectionTitle(L("Hatırlatma", "Reminder"))
            } footer: {
                Footnote(L("Seçtiğin saatte, o gün yapılmamış alışkanlıkları sayan tek bir bildirim. Hepsini yaptıysan gelmez.",
                           "One notification at your hour naming the habits not done that day. If you've done them all, it doesn't come."))
            }
        }
        .formStyle(.grouped)
    }

    private func addNew() {
        store.add(name: newName, symbol: newSymbol)
        newName = ""
        newSymbol = "checkmark.circle"
    }
}

/// A habit in the list: its icon and name to change, times a day, and a ⋯ menu to move or delete it.
private struct HabitEditRow: View {
    let habit: Habit
    let first: Bool
    let last: Bool
    @State private var confirmDelete = false
    private let store = HabitStore.shared

    var body: some View {
        HStack {
            SymbolMenu(symbol: binding(\.symbol))
            TextField(L("Ad", "Name"), text: binding(\.name)).labelsHidden()
            if habit.kind == .reading {
                Text(L("okuma planına bağlı", "follows the reading plan")).font(Theme.small).foregroundStyle(Theme.textMuted)
            } else {
                Stepper(value: binding(\.goal), in: 1...99) {
                    Text(L("günde \(habit.goal)", "\(habit.goal) a day")).monospacedDigit().foregroundStyle(Theme.textMuted)
                }
            }
            Menu {
                Button(L("Yukarı taşı", "Move up")) { store.move(habit.id, by: -1) }.disabled(first)
                Button(L("Aşağı taşı", "Move down")) { store.move(habit.id, by: 1) }.disabled(last)
                Divider()
                Button(L("Sil…", "Delete…"), role: .destructive) { confirmDelete = true }
            } label: {
                Image(systemName: "ellipsis")
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            .accessibilityLabel(L("Diğer", "More"))
        }
        .confirmationDialog(L("\"\(habit.name)\" silinsin mi?", "Delete \"\(habit.name)\"?"), isPresented: $confirmDelete) {
            Button(L("Sil", "Delete"), role: .destructive) { store.remove(habit.id) }
        } message: {
            let total = HabitDays.total(habit)
            Text(L("\(total) günlük geçmişi de silinir.", "Its history of \(total) \(total == 1 ? "day" : "days") goes too."))
        }
    }

    /// One field of this habit, written back to the store as it changes.
    private func binding<Value>(_ field: WritableKeyPath<Habit, Value>) -> Binding<Value> {
        Binding(get: { habit[keyPath: field] }, set: { value in
            var copy = habit
            copy[keyPath: field] = value
            store.update(copy)
        })
    }
}

/// Picks a habit's icon from a short list.
private struct SymbolMenu: View {
    @Binding var symbol: String

    var body: some View {
        Menu {
            Picker(L("Simge", "Icon"), selection: $symbol) {
                ForEach(HabitStore.symbols, id: \.self) { Image(systemName: $0).tag($0) }
            }
            .pickerStyle(.palette).labelsHidden()
        } label: {
            Image(systemName: symbol)
        }
        .menuStyle(.borderlessButton).fixedSize()
        // One width for every icon, so the names beside them line up.
        .frame(width: Theme.Spacing.xxl + Theme.Spacing.s, alignment: .leading)
        .accessibilityLabel(L("Simge", "Icon"))
    }
}
