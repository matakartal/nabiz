// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation

/// The short "New in this version" list the panel shows once, until it's closed.
/// Change `id` whenever the list changes, so people who closed the old one see the new one. It starts with the
/// version's major.minor: release.sh refuses a new minor version whose card wasn't written.
@MainActor
enum WhatsNew {
    static let id = "1.17-komuta"

    struct Item: Identifiable {
        let id: String
        let symbol: String
        let title: String
        let detail: String
        let keys: String
        let open: @MainActor () -> Void
    }

    /// Not on a fresh install (the welcome window already introduces the app), and not once closed.
    static func shouldShow(seen: String, onboarded: Bool) -> Bool {
        onboarded && seen != id && !items.isEmpty
    }

    static var items: [Item] {
        [
            Item(id: "komuta", symbol: "square.grid.2x2", title: L("Komuta: her şey tek pencerede", "Komuta: everything in one window"),
                 detail: L("Günün özeti, notlar, yapılacaklar, takvim, şirketler, sağlık ve AI sohbeti; arama hepsini bulur.",
                           "Your day's brief, notes, to-dos, the calendar, companies, health and the AI chat; search finds it all."),
                 keys: "") { KomutaWindow.show() },
            Item(id: "reading", symbol: "book.pages", title: L("Okurken işaretle, AI'ya sor", "Mark as you read, ask the AI"),
                 detail: L("Ayetleri renkle işaretle, not al; kaldığın yerde açılır, yan çizgi sayfada nerede olduğunu gösterir.",
                           "Paint verses, add notes; it opens where you left off, and a line beside the page shows where you are."),
                 keys: "") { KomutaWindow.show(.reading) },
            Item(id: "todos", symbol: "checklist", title: L("Günlü saatli yapılacaklar", "To-dos with days and times"),
                 detail: L("\"faturayı öde yarın 10:00 !\" yaz: günü, saati ve önceliği anlaşılır, vaktinde hatırlatır.",
                           "Type \"pay the bill tomorrow 10:00 !\": the day, time and priority are understood, and it reminds you on time."),
                 keys: "") { KomutaWindow.show(.todos) },
            Item(id: "notifications", symbol: "bell.badge", title: L("Daha akıllı bildirimler", "Smarter notifications"),
                 detail: L("Tıklayınca ilgili yeri açar, aynı uyarıyı tekrar tekrar göndermez; hepsini tek düğmeyle kapatabilirsin.",
                           "A click opens what it's about, the same alert doesn't keep coming, and one switch turns them all off."),
                 keys: "") { SettingsWindow.show(.general) },
        ]
    }
}
