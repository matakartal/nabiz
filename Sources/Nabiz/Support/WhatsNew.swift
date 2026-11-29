// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation

/// The short "New in this version" list the panel shows once, until it's closed.
/// Change `id` whenever the list changes, so people who closed the old one see the new one.
@MainActor
enum WhatsNew {
    static let id = "1.14-themes"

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
            Item(id: "themes", symbol: "paintpalette", title: L("Temalar ve kendi simgen", "Themes and an icon of your own"),
                 detail: L("Sekiz hazır tema, kendi temanı kaydet ve paylaş; simge vurgu rengini alır, rengi duvar kağıdından da seçebilirsin.",
                           "Eight ready-made themes, save and share your own; the icon takes the accent, which can come from the wallpaper."),
                 keys: "") { SettingsWindow.show(.appearance) },
            Item(id: "schedule", symbol: "circle.lefthalf.filled", title: L("Gündüz ve gece teması", "Day and night themes"),
                 detail: L("Tema saatle ya da macOS açık/koyu olunca kendiliğinden değişir; odakta başka bir tema.",
                           "The theme switches by the clock or with macOS light/dark, and another one while you focus."),
                 keys: "") { SettingsWindow.show(.appearance) },
            Item(id: "screenshots", symbol: "camera.viewfinder", title: L("Daha güçlü ekran görüntüsü", "Better screenshots"),
                 detail: L("Alanı ince ayarla, kayan sayfayı tek resimde yakala, hassas bilgiyi tek tıkla gizle.",
                           "Fine-tune the area, capture a scrolling page in one picture, hide sensitive info in one click."),
                 keys: "") { SettingsWindow.show(.screenshot) },
            Item(id: "speedup", symbol: "hare", title: L("Hızlandır", "Speed up"),
                 detail: L("Saatlerdir kullanmadığın ve çok bellek tutan uygulamaları tek dokunuşla kapatır; listendekilere dokunmaz.",
                           "One tap closes apps idle for hours that hold a lot of memory, never ones on your list."),
                 keys: "") { SettingsWindow.show(.advice) },
        ]
    }
}
