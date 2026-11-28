// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import SwiftUI

/// Settings → Shortcuts: Caps Lock as a Hyper key.
struct HyperKeySection: View {
    @AppStorage(Prefs.hyperKey) private var hyper = false
    @AppStorage(Prefs.hyperEscape) private var escape = true

    var body: some View {
        SettingsSection("shortcuts.hyper") {
            Toggle(L("Caps Lock Hyper tuşu olsun", "Caps Lock is a Hyper key"), isOn: Binding(get: { hyper }, set: { on in
                hyper = on
                if on && !Paster.isTrusted { Paster.requestTrust() }
            }))
            Toggle(L("Tek başına basınca Esc", "Pressed alone, it's Escape"), isOn: $escape)
                .disabled(!hyper)
            if hyper { AccessibilityRow() }
        } header: {
            SectionTitle(L("Hyper tuşu", "Hyper key"))
        } footer: {
            Footnote(L("Caps Lock'u basılı tutup bir harfe basınca ⌃⌥⇧⌘ ile basılmış olur (✦). Bunu hiçbir uygulama kullanmadığı için kendi kısayolların hiçbir şeyle çakışmaz: başlatıcıda bir uygulama ya da komutta ⌘K → Kısayol ver, sonra Caps Lock ile bir harfe bas. Açıkken Caps Lock büyük harf kilitlemez; Nabız'dan çıkınca eski hâline döner.",
                       "Hold Caps Lock and press a letter, and it's as if you pressed ⌃⌥⇧⌘ with it (✦). No app uses that, so your own shortcuts never clash: in the launcher, pick an app or command, ⌘K → Set shortcut, then press Caps Lock with a letter. While on, Caps Lock doesn't lock capitals; quitting Nabız gives it back."))
        }
    }
}

/// Settings → Clipboard: the bar over selected text.
struct SelectionBarSection: View {
    @AppStorage(Prefs.selectionBar) private var on = false

    var body: some View {
        SettingsSection("clipboard.selection") {
            Toggle(L("Metin seçince eylem çubuğu", "Action bar over selected text"), isOn: Binding(get: { on }, set: { value in
                on = value
                if value && !Paster.isTrusted { Paster.requestTrust() }
            }))
            if on { AccessibilityRow() }
        } header: {
            SectionTitle(L("Seçim çubuğu", "Selection bar"))
        } footer: {
            Footnote(L("Herhangi bir uygulamada fareyle metin seçince üstünde küçük bir çubuk çıkar: kopyala, web'de ara, bağlantıyı aç, hesabın sonucu, çevir, AI'a sor, büyük ya da küçük harf (seçilenin yerine yazılır). Yazmaya ya da başka yere tıklamaya başlayınca kaybolur. Şifre alanlarında ve hariç tuttuğun uygulamalarda çıkmaz.",
                       "Select text with the mouse in any app and a small bar appears over it: copy, search the web, open the link, the answer to a sum, translate, ask AI, upper or lower case (written over the selection). It goes away as soon as you type or click elsewhere. Never in password fields or the apps you left out."))
        }
    }
}

/// Settings → Extensions: the file shelf.
struct FileShelfSection: View {
    @AppStorage(Prefs.fileShelf) private var on = false

    var body: some View {
        SettingsSection("extensions.shelf") {
            Toggle(L("Sürüklerken sallayınca dosya rafı açılsın", "Shake while dragging to open the file shelf"), isOn: $on)
            Button(L("Rafı aç", "Open the shelf")) { FileShelf.shared.show() }
        } header: {
            SectionTitle(L("Dosya rafı", "File shelf"))
        } footer: {
            Footnote(L("Dosyaları sürüklerken fareyi sağa sola salla: imlecin altında bir raf açılır, dosyaları bırak. Sonra gideceği yeri bulup raftan hepsini ya da birini sürükle. Dosyalar yerinde kalır; raf yalnızca nerede olduklarını hatırlar. Başlatıcıda \"raf\" yazarak da açılır.",
                       "While dragging files, shake the pointer left and right: a shelf opens under it, drop them there. Then find where they go and drag them all, or one, out of the shelf. The files stay where they are; the shelf only remembers where. Type \"shelf\" in the launcher to open it too."))
        }
    }
}
