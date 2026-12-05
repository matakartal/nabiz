// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation

/// The short "New in this version" list the panel shows once, until it's closed.
/// Change `id` whenever the list changes, so people who closed the old one see the new one. It starts with the
/// version's major.minor: release.sh refuses a new minor version whose card wasn't written.
@MainActor
enum WhatsNew {
    static let id = "1.19-pdf-editor"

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
            Item(id: "pdfeditor", symbol: "doc.richtext", title: L("PDF'i düzenle", "Edit a PDF"),
                 detail: L("Satırı yeniden yaz, metin, işaret, imza ekle, karart. Finder'da sağ tık → Hizmetler → Nabız ile Düzenle.",
                           "Retype a line, add text, marks or a signature, black out. In Finder: right-click → Services → Edit with Nabız."),
                 keys: "") { LauncherPanel.shared.show(.all, text: "pdf") },
            Item(id: "filetools", symbol: "photo.on.rectangle", title: L("Resim ve video araçları", "Picture and video tools"),
                 detail: L("Küçült, \"25mb\" yazıp boyutun altına indir, dönüştür, GIF yap, yüzleri gizle. Hiçbir şey yüklenmez.",
                           "Make smaller, type \"25mb\" to get under a size, convert, make a GIF, hide faces. Nothing is uploaded."),
                 keys: "") { LauncherPanel.shared.show(.all, text: L("resim", "image")) },
            Item(id: "texttools", symbol: "curlybraces", title: L("Metin araçları ve 2FA", "Text tools and 2FA"),
                 detail: L("Başlatıcıda json, regex, diff yaz; 2fa ile kurulum anahtarından kodu al.",
                           "Type json, regex or diff in the launcher; 2fa turns a setup key into the code."),
                 keys: "") { LauncherPanel.shared.show(.all, text: "json") },
        ]
    }
}
