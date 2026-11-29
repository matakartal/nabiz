// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation

/// The short "New in this version" list the panel shows once, until it's closed.
/// Change `id` whenever the list changes, so people who closed the old one see the new one.
@MainActor
enum WhatsNew {
    static let id = "1.15-habits"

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
            Item(id: "habits", symbol: "checkmark.circle", title: L("Her gün yaptıkların", "Habits, day by day"),
                 detail: L("Panelde tek tıkla işaretle; son yedi gün, seri ve GitHub gibi bir yıllık ızgara.",
                           "Tick them in the panel in one click; the last seven days, your streak and a year in a grid like GitHub's."),
                 keys: "") { SettingsWindow.show(.habits) },
            Item(id: "reading", symbol: "book", title: L("Kuran, Tevrat ve İncil okuma planı", "A reading plan for the Quran, Tevrat and İncil"),
                 detail: L("Kitabı indir, 30–365 güne böl; bugünkü okuma panelde, günün sözü en üstte.",
                           "Download a book and split it into 30–365 days; today's reading in the panel, a quote of the day on top."),
                 keys: "") { SettingsWindow.show(.quote) },
            Item(id: "launcher", symbol: "magnifyingglass", title: L("Kendini anlatan başlatıcı", "A launcher that explains itself"),
                 detail: L("Her komut ne yaptığını söyler; > hepsini listeler, ⌘K ya da sağ tık bir satırla başka neler yapılır gösterir.",
                           "Every command says what it does; > lists them all, ⌘K or a right-click shows what else a row can do."),
                 keys: "") { LauncherPanel.shared.show() },
            Item(id: "ticker", symbol: "text.line.last.and.arrowtriangle.forward", title: L("Sırayla değişen alt satır", "A bottom line that takes turns"),
                 detail: L("Panelin altında pil, hava, dünya saatleri, bugün yaptıkların ve ipuçları sırayla geçer.",
                           "The battery, the weather, world clocks, what Nabız did today and tips take turns at the bottom of the panel."),
                 keys: "") { SettingsWindow.show(.panel) },
        ]
    }
}
