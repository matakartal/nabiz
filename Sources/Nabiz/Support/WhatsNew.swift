// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation

/// The short "New in this version" list the panel shows once, until it's closed.
/// Change `id` whenever the list changes, so people who closed the old one see the new one.
@MainActor
enum WhatsNew {
    static let id = "1.12-claude-code"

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
            Item(id: "claude-code", symbol: "terminal", title: L("Claude Code oturumları ve maliyeti", "Claude Code sessions and cost"),
                 detail: L("İzin bekleyen oturumlar, bugünkü token ve API fiyatıyla değeri, 30 günlük grafik.",
                           "Sessions waiting for you, today's tokens and their API-price worth, a 30-day chart."),
                 keys: "") { SettingsWindow.show(.aiLimits) },
            Item(id: "positions", symbol: "chart.line.uptrend.xyaxis", title: L("Hyperliquid pozisyonları", "Hyperliquid positions"),
                 detail: L("Cüzdan adresini gir; pozisyonlar, kâr/zarar ve tasfiye fiyatı panelde. Salt okunur.",
                           "Enter a wallet address; positions, profit and liquidation price in the panel. Read-only."),
                 keys: "") { SettingsWindow.show(.markets) },
            Item(id: "top-hit", symbol: "magnifyingglass", title: L("Başlatıcıda en iyi sonuç ve pencereler", "Top hit and windows in the launcher"),
                 detail: L("En net eşleşme en üstte; açık bir pencereye başlığını yazarak geç.",
                           "The clearest match first; switch to an open window by typing its title."),
                 keys: "") { SettingsWindow.show(.launcher) },
            Item(id: "reads-mac", symbol: "sparkles", title: L("AI sohbet bu Mac'i okuyabilir", "AI chat can read this Mac"),
                 detail: L("İzin verirsen sistem durumu, takvim, notlar ve projelere bakar; hiçbir şeyi değiştirmez.",
                           "If you allow it, it looks at system status, calendar, notes and projects; it changes nothing."),
                 keys: "") { SettingsWindow.show(.aiChat) },
        ]
    }
}
