// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation

/// The short "New in this version" list the panel shows once, until it's closed.
/// Change `id` whenever the list changes, so people who closed the old one see the new one. It starts with the
/// version's major.minor: release.sh refuses a new minor version whose card wasn't written.
@MainActor
enum WhatsNew {
    static let id = "1.18-homebrew"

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
            Item(id: "homebrew", symbol: "mug", title: L("Homebrew tek tıkla güncel", "Homebrew up to date in one tap"),
                 detail: L("Yeni sürümü olan paketler panelde listelenir; Terminal açmadan tek tek ya da hepsini güncelle.",
                           "Packages with a newer version show in the panel; update one or all without opening Terminal."),
                 keys: "") { SettingsWindow.show(.developer, anchor: "developer.homebrew") },
            Item(id: "aichat", symbol: "bubble.left.and.text.bubble.right", title: L("Daha güvenilir AI sohbeti", "A more dependable AI chat"),
                 detail: L("Yazdığın mesaj kaybolmaz, cevaplar düzgün görünür ve hızlı akar, hatalar ne olduğunu açıkça söyler.",
                           "What you write is never lost, answers look right and stream fast, and errors say plainly what happened."),
                 keys: "⌃⌥I") { AIChatWindow.show() },
            Item(id: "usage", symbol: "chart.bar", title: L("Doğru AI limitleri ve maliyet", "Accurate AI limits and cost"),
                 detail: L("Devam ettirilen Claude Code oturumları iki kez sayılmaz; sıfırlanan limitler eski rakamla kalmaz.",
                           "Resumed Claude Code sessions aren't counted twice, and a limit that reset doesn't keep its old number."),
                 keys: "") { AIChatWindow.showLimits() },
        ]
    }
}
