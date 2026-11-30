// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import SwiftUI

extension Habit {
    /// A blank habit for the new-habit sheet; not in the list until it's saved.
    static var new: Habit { Habit(name: "", symbol: "checkmark.circle") }
}

/// Adding or changing a habit without leaving Komuta: its name, icon and times a day, or deleting it.
struct HabitSheet: View {
    @State var habit: Habit
    @State private var confirmDelete = false
    @Environment(\.dismiss) private var dismiss
    private let store = HabitStore.shared

    var body: some View {
        let exists = store.habits.contains { $0.id == habit.id }
        KomutaSheet(title: exists ? L("Alışkanlığı düzenle", "Edit habit") : L("Yeni alışkanlık", "New habit"),
                    height: exists ? 360 : 340,
                    canSave: !habit.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                    save: {
                        if exists {
                            store.update(habit)
                        } else {
                            store.add(name: habit.name, symbol: habit.symbol, goal: habit.goal)
                        }
                    }) {
            if !exists {
                Menu(L("Hazır olanlardan seç", "Pick a ready-made one")) {
                    if store.reading == nil {
                        Button(L("Okuma planı", "Reading plan")) {
                            store.addReading()
                            dismiss()
                        }
                        Divider()
                    }
                    ForEach(HabitStore.presets, id: \.symbol) { preset in
                        Button(L(preset.tr, preset.en)) {
                            habit.name = L(preset.tr, preset.en)
                            habit.symbol = preset.symbol
                            habit.goal = preset.goal
                        }
                    }
                }
            }
            TextField(L("Ad", "Name"), text: $habit.name, prompt: Text(L("Spor, su iç, kitap oku…", "Exercise, drink water, read…")))
            LabeledContent(L("Simge", "Icon")) { SymbolGrid(symbol: $habit.symbol) }
            if habit.kind == .reading {
                LabeledContent(L("Sayılan", "Counted"), value: L("okuma planından", "from the reading plan"))
            } else {
                Stepper(L("Günde \(habit.goal) kez", "\(habit.goal) \(habit.goal == 1 ? "time" : "times") a day"), value: $habit.goal, in: 1...99)
            }
            if exists {
                Section {
                    Button(L("Alışkanlığı sil…", "Delete habit…"), role: .destructive) { confirmDelete = true }
                        .buttonStyle(.plain)
                        .foregroundStyle(Theme.danger)
                }
            }
        }
        .confirmationDialog(L("\"\(habit.title)\" silinsin mi?", "Delete \"\(habit.title)\"?"), isPresented: $confirmDelete) {
            Button(L("Sil", "Delete"), role: .destructive) {
                store.remove(habit.id)
                dismiss()
            }
        } message: {
            let total = HabitDays.total(habit)
            Text(L("\(total) günlük geçmişi de silinir.", "Its history of \(total) \(total == 1 ? "day" : "days") goes too."))
        }
    }
}

/// The icons a habit can take, all in view: a click picks one.
private struct SymbolGrid: View {
    @Binding var symbol: String
    private static let size = CGSize(width: 28, height: 24)

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(Self.size.width), spacing: Theme.Spacing.xs), count: 8),
                  spacing: Theme.Spacing.xs) {
            ForEach(HabitStore.symbols, id: \.self) { name in
                let picked = name == symbol
                Button { symbol = name } label: {
                    Image(systemName: name)
                        .font(Theme.body)
                        .foregroundStyle(picked ? Theme.accent : Theme.textMuted)
                        .frame(width: Self.size.width, height: Self.size.height)
                        .background(picked ? Theme.hover : .clear, in: RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: name))
                .accessibilityAddTraits(picked ? .isSelected : [])
            }
        }
        .fixedSize()
    }
}

/// A page of choices opened over Komuta (the markets, the books) instead of sending you to Settings; Done closes it.
struct KomutaFormSheet<Content: View>: View {
    let title: String
    var width: CGFloat = 560
    var height: CGFloat = 640
    @ViewBuilder var content: () -> Content
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            Text(verbatim: title).font(Theme.bodyStrong).foregroundStyle(Theme.text)
                .padding(.top, Theme.Spacing.l)
            content()
                .scrollContentBackground(.hidden)
            HStack {
                Spacer()
                Button(L("Bitti", "Done")) { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, Theme.Spacing.xl)
            .padding(.bottom, Theme.Spacing.l)
        }
        .frame(width: width, height: height)
    }
}
