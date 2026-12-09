// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation

/// The short "New in this version" list the panel shows once, until it's closed.
/// Change `id` whenever the list changes, so people who closed the old one see the new one. It starts with the
/// version's major.minor: release.sh refuses a new minor version whose card wasn't written.
@MainActor
enum WhatsNew {
    static let id = "1.20-trim-sign-rename"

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
            Item(id: "trim", symbol: "scissors", title: L("Video kırp", "Trim a video"),
                 detail: L("Videoyu kopyala, saklamak istediğin kısmı yaz: 0:10-0:45. Saniyeler içinde, kalite kaybı olmadan.",
                           "Copy a video and type the part to keep: 0:10-0:45. Done in seconds, nothing lost."),
                 keys: "") { LauncherPanel.shared.show(.all, text: "video") },
            Item(id: "sign", symbol: "signature", title: L("İmzala ve gönder", "Sign and send"),
                 detail: L("PDF araçlarında imzanı son sayfaya koyar ve yeni bir e-postaya ekler.",
                           "In the PDF tools, puts your signature on the last page and attaches it to a new e-mail."),
                 keys: "") { LauncherPanel.shared.show(.all, text: "pdf") },
            Item(id: "rename", symbol: "character.cursor.ibeam", title: L("Toplu yeniden adlandır", "Rename many files"),
                 detail: L("Dosyaları kopyala, rename Tatil ### ya da rename date yaz; tek tıkla geri alınır.",
                           "Copy files and type rename Holiday ### or rename date; one click puts the names back."),
                 keys: "") { LauncherPanel.shared.show(.all, text: "rename") },
        ]
    }
}
