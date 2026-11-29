// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation

/// The short "New in this version" list the panel shows once, until it's closed.
/// Change `id` whenever the list changes, so people who closed the old one see the new one.
@MainActor
enum WhatsNew {
    static let id = "1.13-windows"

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
            Item(id: "windows", symbol: "rectangle.split.2x2", title: L("Pencereler üst üste kurulur", "Window layouts that build up"),
                 detail: L("⌃⌥← sonra ⌃⌥↑ sol üst çeyrek; aynı ok ½ → ⅔ → ⅓; ⌃⌥G ekrandaki her pencereyi dizer.",
                           "⌃⌥← then ⌃⌥↑ is the top left quarter; the same arrow goes ½ → ⅔ → ⅓; ⌃⌥G arranges every window."),
                 keys: "") { SettingsWindow.show(.windows) },
            Item(id: "hyper", symbol: "capslock", title: L("Caps Lock bir Hyper tuşu", "Caps Lock as a Hyper key"),
                 detail: L("Basılıyken ⌃⌥⇧⌘, tek dokunuşta Escape; iki dokunuşla klavye dili değişir.",
                           "⌃⌥⇧⌘ while held, Escape when tapped; a double tap switches the keyboard language."),
                 keys: "") { SettingsWindow.show(.shortcuts) },
            Item(id: "selection", symbol: "text.cursor", title: L("Seçili metnin üstünde bir çubuk", "A bar over selected text"),
                 detail: L("Kopyala, ara, çevir, AI'a sor ya da bir nota ekle; her uygulamada.",
                           "Copy, search, translate, ask AI or add it to a note, in any app."),
                 keys: "") { SettingsWindow.show(.clipboard) },
            Item(id: "shelf", symbol: "tray", title: L("Dosya rafı", "File shelf"),
                 detail: L("Dosya sürüklerken imleci salla; raf açılır, dosyaları tutar.",
                           "Shake the pointer while dragging files; a shelf opens to hold them."),
                 keys: "") { SettingsWindow.show(.extensions) },
        ]
    }
}
