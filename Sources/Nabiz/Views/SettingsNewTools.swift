// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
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

/// Settings → Shortcuts: the keyboard language follows the app.
struct KeyboardLanguageSection: View {
    @AppStorage(Prefs.inputPerApp) private var on = false
    @AppStorage(Prefs.inputLearn) private var learn = true
    @AppStorage(Prefs.inputHUD) private var hud = true
    @AppStorage(Prefs.inputDefault) private var fallback = ""
    @AppStorage(Prefs.inputSwitchKey) private var switchKey = ""
    @AppStorage(Prefs.hyperKey) private var hyper = false
    private let keyboards = KeyboardLanguage.shared

    var body: some View {
        SettingsSection("shortcuts.keyboard") {
            Picker(L("Klavye dilini değiştir", "Switch keyboard"), selection: Binding(get: { switchKey }, set: { key in
                switchKey = key
                if !key.isEmpty && !Paster.isTrusted { Paster.requestTrust() }
            })) {
                Text(L("Kapalı", "Off")).tag("")
                Text(L("Sağ ⌘'ye iki kez bas", "Double-tap right ⌘")).tag("rightCommand")
                Text(L("Sağ ⌥'ye iki kez bas", "Double-tap right ⌥")).tag("rightOption")
                Text(L("Caps Lock'a iki kez bas (Hyper açıkken)", "Double-tap Caps Lock (with Hyper on)")).tag("capsLock")
            }
            if switchKey == "capsLock" && !hyper {
                Text(L("Bunun için aşağıdaki Hyper tuşunu aç.", "Turn on the Hyper key below for this."))
                    .font(Theme.small).foregroundStyle(Theme.warning.fill)
            }
            Toggle(L("Klavye dili uygulamaya göre değişsin", "Keyboard language follows the app"), isOn: $on)
            if on {
                Toggle(L("Her uygulamada son kullandığını hatırla", "Remember the last one used in each app"), isOn: $learn)
                Picker(L("Yeni uygulamalarda", "In new apps"), selection: $fallback) {
                    Text(L("Değiştirme", "Leave it")).tag("")
                    ForEach(keyboards.sources) { Text(verbatim: $0.name).tag($0.id) }
                }
                Toggle(L("Değişince imlecin yanında göster", "Show it by the cursor when it changes"), isOn: $hud)
                ForEach(keyboards.rules.keys.sorted { appName($0) < appName($1) }, id: \.self) { bundle in
                    LabeledContent {
                        HStack(spacing: Theme.Spacing.s) {
                            Picker(appName(bundle), selection: Binding(get: { keyboards.rules[bundle] ?? "" },
                                                                       set: { keyboards.rules[bundle] = $0 })) {
                                ForEach(keyboards.sources) { Text(verbatim: $0.name).tag($0.id) }
                            }
                            .labelsHidden()
                            .fixedSize()
                            Button { keyboards.rules[bundle] = nil } label: { Image(systemName: "minus.circle") }
                                .buttonStyle(TextButtonStyle(color: Theme.textMuted))
                                .help(L("Sabitlemeyi kaldır", "Unpin"))
                                .accessibilityLabel(L("Sabitlemeyi kaldır", "Unpin"))
                        }
                    } label: {
                        Label { Text(verbatim: appName(bundle)) } icon: { AppIcon(bundle: bundle) }
                    }
                }
                HStack {
                    Menu(L("Bir uygulamaya sabitle", "Pin one to an app")) {
                        ForEach(runningApps, id: \.bundle) { app in
                            Button(app.name) { pin(app.bundle) }
                        }
                        Divider()
                        Button(L("Başka uygulama…", "Other app…")) { pickApp() }
                    }
                    .fixedSize()
                    Spacer()
                    if !keyboards.learned.isEmpty {
                        Button(L("Öğrendiklerini unut (\(keyboards.learned.count))", "Forget what it learned (\(keyboards.learned.count))")) {
                            keyboards.forgetLearned()
                        }
                    }
                }
                if KeyboardLanguage.systemSwitchesToo {
                    Text(L("macOS'un \"Belgenin giriş kaynağına otomatik geç\" ayarı da açık; ikisi birbirini değiştirebilir. Sistem Ayarları → Klavye → Giriş kaynakları'ndan kapat.",
                           "macOS's \"Automatically switch to a document's input source\" is on too, and the two may undo each other. Turn it off in System Settings → Keyboard → Input Sources."))
                        .font(Theme.small).foregroundStyle(Theme.warning.fill)
                }
                if keyboards.sources.count < 2 {
                    Button(L("Klavye ekle…", "Add a keyboard…")) {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension") { NSWorkspace.shared.open(url) }
                    }
                }
            }
        } header: {
            SectionTitle(L("Klavye dili", "Keyboard language"))
        } footer: {
            Footnote(L("Seçtiğin tuşa tek başına art arda iki kez basınca klavye bir önceki dile geçer (Türkçe Q ↔ ABC); tek basış ve o tuşla yaptığın kısayollar eskisi gibi çalışır. Uygulamaya göre değişim açıksa: bir uygulamaya geçince klavye o uygulamada en son kullandığın dile ya da sabitlediğine döner: Xcode'da ABC, Mesajlar'da Türkçe Q. Yalnızca hangi uygulamada hangi klavyenin kullanıldığı bu Mac'te tutulur; yazdıkların okunmaz. Şifre alanlarının kendiliğinden geçtiği ABC öğrenilmez. Başlatıcıda \"klavye\" yaz; \"Klavye dilini değiştir\"e ⌘K ile kısayol verebilirsin (Caps Lock + Boşluk gibi).",
                       "Tap the key you picked twice in a row on its own and the keyboard goes to the one before (Turkish Q ↔ ABC); a single tap and shortcuts with that key work as before. With per-app switching on: switch to an app and the keyboard goes back to the one you last used there, or the one you pinned: ABC in Xcode, Turkish Q in Messages. Only which keyboard each app used is kept, on this Mac; nothing you type is read. The ABC a password field switches to by itself is never learned. Type \"keyboard\" in the launcher; give \"Switch keyboard\" a shortcut with ⌘K (Caps Lock + Space, say)."))
        }
    }

    private func appName(_ bundle: String) -> String {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle)
            .map { FileManager.default.displayName(atPath: $0.path).replacingOccurrences(of: ".app", with: "") } ?? bundle
    }

    private var runningApps: [(name: String, bundle: String)] {
        NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && $0.bundleIdentifier != Bundle.main.bundleIdentifier }
            .compactMap { app in app.bundleIdentifier.map { (app.localizedName ?? $0, $0) } }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// Pinned to the keyboard in use now (changeable right after).
    private func pin(_ bundle: String) {
        keyboards.rules[bundle] = KeyboardLanguage.currentID() ?? keyboards.sources.first?.id
    }

    private func pickApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        NSApp.activate()
        guard panel.runModal() == .OK, let url = panel.url, let bundle = Bundle(url: url)?.bundleIdentifier else { return }
        pin(bundle)
    }
}

/// An app's own icon at the size of a settings row's symbol.
private struct AppIcon: View {
    let bundle: String

    var body: some View {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: Theme.menuIcon, height: Theme.menuIcon)
        } else {
            Image(systemName: "app")
        }
    }
}
