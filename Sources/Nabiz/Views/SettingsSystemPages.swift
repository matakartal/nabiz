// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import Observation
import ServiceManagement
import Carbon.HIToolbox
import AVFoundation
import SwiftUI

struct GeneralPage: View {
    @AppStorage(Prefs.language) private var language = "system"
    @AppStorage(Prefs.refreshSeconds) private var refresh = 5
    @AppStorage(Prefs.notesApp) private var notesApp = "nabiz"
    @AppStorage(Prefs.notifications) private var notifications = false
    @AppStorage(Prefs.claudeSessionNotify) private var claudeNotify = true
    @AppStorage(Prefs.showInDock) private var dock = false
    @State private var login = SMAppService.mainApp.status == .enabled

    var body: some View {
        Form {
            Section {} header: { PageHeader(page: .general) }
            SettingsSection("general.language") {
                Picker(L("Dil", "Language"), selection: $language) {
                    Text(L("Sistem", "System")).tag("system")
                    Text(verbatim: "Türkçe").tag("tr")
                    Text(verbatim: "English").tag("en")
                }
                Toggle(L("Girişte aç", "Open at login"), isOn: Binding(get: { login }, set: { setLogin($0) }))
                Toggle(L("Dock'ta göster", "Show in Dock"), isOn: $dock)
            } footer: {
                Footnote(L("Dock'ta gösterince Nabız ⌘⇥ listesinde ve menü çubuğunda da kendi menüsüyle çıkar. Dock simgesine tıklamak paneli açar, sağ tıklamak kısayolları gösterir.",
                           "In the Dock, Nabız also shows in ⌘⇥ and gets its own menus in the menu bar. Clicking its icon opens the panel; right-clicking lists the shortcuts."))
            }
            SettingsSection("general.refresh") {
                Picker(L("Arka planda yenile", "Refresh in background"), selection: $refresh) {
                    ForEach([1, 2, 5, 10, 30], id: \.self) { Text(L("\($0) saniyede bir", "every \($0) s")).tag($0) }
                }
            } footer: {
                Footnote(L("Panel açıkken her 2 saniyede bir yenilenir. Seyrek yenileme pili korur.",
                       "While the panel is open it refreshes every 2 seconds. Slower refresh saves battery."))
            }
            SettingsSection("general.notes") {
                Picker(L("Notlar için", "For notes"), selection: $notesApp) {
                    Text(L("Nabız notları", "Nabız notes")).tag("nabiz")
                    Text(L("Apple Notlar", "Apple Notes")).tag("apple")
                }
            } footer: {
                Footnote(L("Not kısayolu, Notlar aracı ve \"Not olarak kaydet\" seçtiğin uygulamayı kullanır. Apple Notlar için macOS bir kez izin ister.",
                           "The notes shortcut, the Notes tool and \"Save as note\" use the app you pick. For Apple Notes, macOS asks once for permission."))
            }
            SettingsSection("general.notifications") {
                Toggle(L("Bildirimler", "Notifications"), isOn: Binding(get: { notifications }, set: { on in
                    notifications = on
                    if on { Notifier.shared.requestPermission() }
                }))
                Toggle(L("Claude Code izin isteyince", "When Claude Code needs permission"), isOn: $claudeNotify)
                    .disabled(!notifications)
            } footer: {
                Footnote(L("Bellek kritikleşince, işlemci 3 dakika %90'ın üstünde kalınca, disk 10 GB'ın altına inince, pil %10'a düşünce ve açık bir AI limiti hızlı bitince ya da kullanılmadan sıfırlanacakken haber verir. Her durum için bir kez.",
                           "Tells you when memory turns critical, the CPU stays above 90% for 3 minutes, the disk drops under 10 GB, the battery reaches 10%, and an AI limit you turned on burns fast or is about to reset unused. Once each time."))

            }
        }
        .formStyle(.grouped)
    }

    private func setLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            NSSound.beep()
        }
        login = SMAppService.mainApp.status == .enabled
    }
}

struct ShortcutsPage: View {
    @AppStorage(Prefs.hotkey) private var hotkey = true
    @AppStorage(Prefs.panelHotkey) private var panelHotkey = true
    @AppStorage(Prefs.clipboardHotkey) private var clipboardHotkey = true
    @AppStorage(Prefs.noteHotkey) private var noteHotkey = true
    @AppStorage(Prefs.dictationHotkey) private var dictationHotkey = false
    @AppStorage(Prefs.shotHotkey) private var shotHotkey = true
    @AppStorage(Prefs.recHotkey) private var recHotkey = true
    @AppStorage(Prefs.aiHotkey) private var aiHotkey = true
    @AppStorage(Prefs.aiChatHotkey) private var aiChatHotkey = true
    @AppStorage(Prefs.brightnessKeys) private var brightnessKeys = false

    var body: some View {
        Form {
            Section {} header: { PageHeader(page: .shortcuts) }
            SettingsSection("shortcuts.keys") {
                HotKeyRow(title: L("Başlatıcı", "Launcher"), shortcut: .launcher, enabled: $hotkey)
                HotKeyRow(title: L("Pano geçmişi", "Clipboard history"), shortcut: .clipboard, enabled: $clipboardHotkey)
                HotKeyRow(title: L("Notlar", "Notes"), shortcut: .note, enabled: $noteHotkey)
                HotKeyRow(title: L("AI sohbet", "AI chat"), shortcut: .aiChat, enabled: $aiChatHotkey)
                HotKeyRow(title: L("AI'a sor", "Ask AI"), shortcut: .ai, enabled: $aiHotkey)
                HotKeyRow(title: L("Panel", "Panel"), shortcut: .panel, enabled: $panelHotkey)
                HotKeyRow(title: L("Dikte", "Dictation"), shortcut: .dictation, enabled: $dictationHotkey)
                HotKeyRow(title: L("Ekran görüntüsü", "Screenshot"), shortcut: .screenshot, enabled: $shotHotkey)
                HotKeyRow(title: L("Ekran kaydı", "Screen recording"), shortcut: .record, enabled: $recHotkey)
                Button(L("Neler yapabilir?", "What can it do?")) { HelpWindow.show() }
            } header: {
                SectionTitle(L("Kısayollar", "Shortcuts"))
            } footer: {
                Footnote(L("Değiştirmek için kısayola tıkla ve yeni tuşlara bas (en az bir ⌘, ⌃ ya da ⌥ ile). ⎋ vazgeçer, ⌫ varsayılana döndürür. Pencere kısayolları Pencereler sayfasında; ekran görüntüsü ayarları kendi sayfasında. Dikte: kısayola bas, konuş, yeniden bas; söylediklerin imlecin olduğu yere yazılır.",
                           "Click a shortcut and press the new keys (with at least ⌘, ⌃ or ⌥). ⎋ cancels, ⌫ goes back to the default. Window shortcuts are on the Windows page; screenshot options have their own page. Dictation: press the shortcut, speak, press it again; your words land where the cursor is."))
            }
            SettingsSection("shortcuts.brightness") {
                Toggle(L("Parlaklık tuşları harici ekranı da ayarlasın", "Brightness keys work on external displays"), isOn: $brightnessKeys)
                    .onChange(of: brightnessKeys) { _, on in
                        if on && !Paster.isTrusted { Paster.requestTrust() }
                        Brightness.shared.refresh()
                    }
                if brightnessKeys { AccessibilityRow() }
                LabeledContent(L("Bulunan harici ekran", "External displays found")) {
                    let names = Brightness.shared.displays.filter { !$0.builtIn }.map(\.name)
                    Text(verbatim: names.isEmpty ? L("Yok", "None") : names.joined(separator: ", ")).foregroundStyle(Theme.textMuted)
                }
            } header: {
                SectionTitle(L("Ekran parlaklığı", "Display brightness"))
            } footer: {
                Footnote(L("Fare hangi ekrandaysa tuşlar onu ayarlar; yerleşik ekranda her zamanki gibi çalışır. ⇧⌥ ile daha ince adımlar. Harici ekranın kendi menüsünde DDC/CI açık olmalı. Panelde Ekranlar bölümü de her ekran için bir sürgü gösterir.",
                           "The keys change the display the pointer is on; on the built-in display they work as always. ⇧⌥ gives finer steps. The display's own menu must have DDC/CI on. The panel's Displays section also shows a slider for each display."))
            }
            KeyboardLanguageSection()
            HyperKeySection()
        }
        .formStyle(.grouped)
    }
}

struct ScreenshotPage: View {
    @AppStorage(Prefs.shotHotkey) private var shotHotkey = true
    @AppStorage(Prefs.shotAfter) private var shotAfter = "preview"
    @AppStorage(Prefs.shotWindowShadow) private var windowShadow = true
    @AppStorage(Prefs.recHotkey) private var recHotkey = true

    var body: some View {
        Form {
            Section {} header: { PageHeader(page: .screenshot) }
            SettingsSection("screenshot.keys") {
                HotKeyRow(title: L("Ekran görüntüsü", "Screenshot"), shortcut: .screenshot, enabled: $shotHotkey)
                Picker(L("Ekran görüntüsünden sonra", "After a screenshot"), selection: $shotAfter) {
                    Text(L("Köşede önizleme", "Thumbnail in the corner")).tag("preview")
                    Text(L("Düzenleyiciyi aç", "Open the editor")).tag("editor")
                    Text(L("Hiçbir şey", "Nothing")).tag("none")
                }
                Toggle(L("Pencere görüntülerinde gölge", "Shadow on window shots"), isOn: $windowShadow)
            } footer: {
                Footnote(L("Kısayola bas, alanı seç: önizlemeden düzenleyiciyi açar, ok, metin, bulanıklık ve çerçeve eklersin.",
                           "Press the shortcut and pick an area: from the thumbnail open the editor to add arrows, text, blur and a frame."))
            }
            ScreenshotPickerSection()
            ScreenshotShortcutsSection()
            ScreenshotSaveSection()
            ScreenshotHistorySection()
            SettingsSection("screenshot.record") {
                HotKeyRow(title: L("Ekran kaydı", "Screen recording"), shortcut: .record, enabled: $recHotkey)
                Button(L("Son kaydı aç", "Open the last recording")) { RecEditor.showLatest() }
            } header: {
                SectionTitle(L("Ekran kaydı", "Screen recording"))
            } footer: {
                Footnote(L("Kısayola bas: tüm ekran, pencere ya da alan ve ses seç, kayda başla. Bitirmek için menü çubuğundaki kırmızı noktaya ya da kısayola yeniden bas. Düzenleyici tıkladığın yerlere kendiliğinden yakınlaşır, imleci pürüzsüz ve büyük çizer; arka plan, kırpma ve MP4/GIF dışa aktarma orada.",
                           "Press the shortcut, pick the whole screen, a window or an area and the sound, and record. To stop, click the red dot in the menu bar or press the shortcut again. The editor zooms in where you clicked and draws the pointer smooth and large; background, trimming and MP4/GIF export are there."))
            }
            RecordingOptionsSection()
            RecordingsSection()
        }
        .formStyle(.grouped)
    }
}

/// How recordings start and what they leave out: privacy, the countdown, a longest length, camera and microphone.
struct RecordingOptionsSection: View {
    @AppStorage(Prefs.recHidePrivate) private var hidePrivate = true
    @AppStorage(Prefs.recCountdown) private var countdown = 3
    @AppStorage(Prefs.recMaxMinutes) private var maxMinutes = 0
    @AppStorage(Prefs.recCamera) private var camera = ""
    @AppStorage(Prefs.recMicrophone) private var microphone = ""
    @State private var cameras: [(id: String, name: String)] = []
    @State private var microphones: [(id: String, name: String)] = []

    var body: some View {
        SettingsSection("screenshot.recordOptions") {
            Toggle(L("Şifre uygulamaları ve bildirimler kayda girmesin", "Keep password apps and notifications out"), isOn: $hidePrivate)
            Picker(L("Başlamadan önce geri sayım", "Countdown before recording"), selection: $countdown) {
                Text(L("Yok", "None")).tag(0)
                ForEach([3, 5, 10], id: \.self) { Text(L("\($0) saniye", "\($0) seconds")).tag($0) }
            }
            Picker(L("En uzun süre", "Longest length"), selection: $maxMinutes) {
                Text(L("Sınırsız", "No limit")).tag(0)
                ForEach([5, 10, 30, 60], id: \.self) { Text(L("\($0) dakika", "\($0) minutes")).tag($0) }
            }
            Picker(L("Kamera", "Camera"), selection: $camera) {
                Text(L("Varsayılan", "Default")).tag("")
                ForEach(cameras, id: \.id) { Text(verbatim: $0.name).tag($0.id) }
            }
            if #available(macOS 15.0, *) {
                Picker(L("Mikrofon", "Microphone"), selection: $microphone) {
                    Text(L("Varsayılan", "Default")).tag("")
                    ForEach(microphones, id: \.id) { Text(verbatim: $0.name).tag($0.id) }
                }
            }
        } header: {
            SectionTitle(L("Kayıt seçenekleri", "Recording options"))
        } footer: {
            Footnote(L("1Password, Anahtar Zinciri gibi şifre uygulamaları, panoda hariç tuttuğun uygulamalar ve bildirim balonları kayıtta boş görünür; o pencereyi kendin seçersen kaydedilir. Kayıt sürerken menü çubuğundaki noktaya sağ tıkla: duraklat, silip yeniden kaydet ya da sil. Ekran kilitlenince kayıt duraklar, Mac uyuyunca biter; o ana kadarki kısım kalır.",
                       "Password apps such as 1Password and Keychain Access, the apps kept out of the clipboard and notification banners show as empty in recordings; a window you pick yourself is recorded. While recording, right-click the dot in the menu bar to pause, discard and record again, or discard. Locking the screen pauses, sleep stops; what was recorded is kept."))
        }
        .onAppear {
            cameras = RecCamera.devices.map { ($0.uniqueID, $0.localizedName) }
            microphones = AVCaptureDevice.DiscoverySession(deviceTypes: [.microphone, .external], mediaType: .audio, position: .unspecified)
                .devices.map { ($0.uniqueID, $0.localizedName) }
        }
    }
}

/// Past recordings: open one in the editor, show its file, or delete it; and clear out old ones in one go.
struct RecordingsSection: View {
    private let library = RecLibrary.shared

    var body: some View {
        SettingsSection("screenshot.library") {
            ForEach(library.entries.prefix(50)) { RecordingRow(entry: $0) }
            if library.loaded && library.entries.isEmpty {
                Text(L("Henüz kayıt yok.", "No recordings yet.")).foregroundStyle(Theme.textMuted)
            }
            if !library.entries.isEmpty {
                let old = RecLibrary.older(than: 30, in: library.entries)
                LabeledContent(L("Toplam \(library.entries.count) kayıt", "\(library.entries.count) recordings in all")) {
                    HStack(spacing: Theme.Spacing.m) {
                        Text(verbatim: Format.bytes(library.total)).monospacedDigit().foregroundStyle(Theme.textMuted)
                        Button(L("30 günden eskileri sil…", "Delete recordings older than 30 days…"), role: .destructive) {
                            library.deleteOlder(than: 30)
                        }
                        .disabled(old.isEmpty)
                        .help(old.isEmpty ? L("30 günden eski kayıt yok", "No recordings older than 30 days")
                                          : L("\(old.count) kayıt, \(Format.bytes(old.reduce(0) { $0 + $1.bytes }))",
                                              "\(old.count) recordings, \(Format.bytes(old.reduce(0) { $0 + $1.bytes }))"))
                    }
                }
            }
        } header: {
            SectionTitle(L("Geçmiş kayıtlar", "Past recordings"))
        } footer: {
            Footnote(L("Silinen kayıtlar Çöp Sepeti'ne gider. Dışa aktardığın videolar kalır.",
                       "Deleted recordings go to the Trash. Videos you exported stay."))
        }
        .onAppear { library.refresh() }
    }
}

struct RecordingRow: View {
    let entry: RecLibrary.Entry
    @State private var hovering = false

    var body: some View {
        HStack(spacing: Theme.Spacing.s) {
            Text(verbatim: entry.created.formatted(date: .abbreviated, time: .shortened)).lineLimit(1)
            Text(verbatim: RecFormat.duration(entry.duration) + " · " + Format.bytes(entry.bytes))
                .font(Theme.small).monospacedDigit().foregroundStyle(Theme.textMuted).lineLimit(1)
            Spacer(minLength: Theme.Spacing.s)
            HStack(spacing: Theme.Spacing.m) {
                Button(L("Düzenleyicide aç", "Open in editor")) {
                    if let meta = RecStore.load(entry.id) { RecEditor.show(meta) }
                }
                Button(L("Göster", "Reveal")) { NSWorkspace.shared.activateFileViewerSelecting([RecStore.video(for: entry.id)]) }
                Button(L("Sil", "Delete"), role: .destructive) { RecLibrary.shared.delete(entry) }
                    .foregroundStyle(Theme.danger)
            }
            .buttonStyle(.borderless)
            .font(Theme.small)
            .opacity(hovering ? 1 : 0)
            .allowsHitTesting(hovering)
        }
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .accessibilityElement(children: .contain)
    }
}

struct MaintenancePage: View {
    @AppStorage(Prefs.autoBackup) private var autoBackup = false
    @AppStorage(Prefs.rustAutoClean) private var rustAutoClean = false
    @AppStorage(Prefs.rustAutoCleanDays) private var rustDays = 14

    var body: some View {
        Form {
            Section {} header: { PageHeader(page: .maintenance) }
            SettingsSection("maintenance.rust") {
                Toggle(L("Kullanılmayan Rust önbelleklerini otomatik sil", "Delete unused Rust build caches automatically"),
                       isOn: $rustAutoClean)
                Picker(L("Ne kadar süre derlenmediyse", "When not built for"), selection: $rustDays) {
                    ForEach([3, 7, 14, 30], id: \.self) { Text(L("\($0) gün", "\($0) days")).tag($0) }
                }
                .disabled(!rustAutoClean)
            } header: {
                SectionTitle(L("Otomatik temizlik", "Automatic clean-up"))
            } footer: {
                Footnote(L("Sadece cargo'nun işaretlediği target/ klasörleri silinir; kod, ayar ve Cargo.lock'a dokunulmaz. Son 10 dakikada derlenen proje atlanır. Taranan yerler: ~/Developer, ~/Projects, ~/code, ~/src.",
                           "Only target/ folders cargo marked as caches are deleted; code, settings and Cargo.lock are untouched. A project built in the last 10 minutes is skipped. Looks in ~/Developer, ~/Projects, ~/code, ~/src."))
            }
            SettingsSection("maintenance.backup") {
                HStack {
                    Button(L("Yedekle…", "Back up…")) { Backup.saveAs() }
                    Button(L("Yedekten yükle…", "Load a backup…")) { Backup.restore() }
                }
                Toggle(L("Her gün iCloud Drive'a yedekle", "Back up to iCloud Drive every day"), isOn: $autoBackup)
                    .disabled(Backup.iCloudFolder == nil)
                if autoBackup, let folder = Backup.iCloudFolder {
                    LabeledContent(Backup.lastAutoBackup.map { L("Son yedek: ", "Last backup: ") + $0.formatted(.relative(presentation: .named).locale(Format.locale)) }
                                   ?? L("Henüz yedek yok", "No backup yet")) {
                        Button(L("Klasörü göster", "Show folder")) {
                            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                            NSWorkspace.shared.open(folder)
                        }
                    }
                    if let failure = Backup.lastFailure {
                        Text(L("Son yedek alınamadı: \(failure)", "Last backup failed: \(failure)"))
                            .font(Theme.small).foregroundStyle(Theme.warning.mark)
                    }
                }
            } header: {
                SectionTitle(L("Yedek", "Backup"))
            } footer: {
                Footnote(L("Tek dosyada ayarlar, parçacıklar, bağlantılar, kendi kısayolların, pencere yerleşimleri, AI komutları, görevler ve notlar. Başka bir Mac'te \"Yedekten yükle\" ile aynı Nabız'a kavuşursun. Pano geçmişi ve oturum bilgileri hiç yedeklenmez. iCloud Drive'da son 10 yedek tutulur.",
                           "One file with settings, snippets, quicklinks, your shortcuts, window layouts, AI commands, schedules and notes. On another Mac, \"Load a backup\" gives you the same Nabız. The clipboard history and sign-ins are never included. iCloud Drive keeps the last 10."))
            }
            SettingsSection("maintenance.recordings") {
                LabeledContent(L("Ekran kayıtları", "Screen recordings")) {
                    HStack(spacing: Theme.Spacing.m) {
                        Text(verbatim: library.loaded ? Format.bytes(library.total) : "…").monospacedDigit().foregroundStyle(Theme.textMuted)
                        Button(L("Kayıtlar…", "Recordings…")) { SettingsWindow.show(.screenshot, anchor: "screenshot.library") }
                    }
                }
            } footer: {
                Footnote(L("Düzenleyicinin sakladığı kayıtlar. Dışa aktardığın videolar burada sayılmaz.",
                           "Recordings the editor keeps. Videos you exported aren't counted here."))
            }
            SettingsSection("maintenance.reset") {
                Button(L("Tüm ayarları sıfırla…", "Reset all settings…"), role: .destructive) { SettingsReset.confirm() }
            }
        }
        .formStyle(.grouped)
        .onAppear { library.refresh() }
    }

    private var library: RecLibrary { RecLibrary.shared }
}

struct MenuBarPage: View {
    @AppStorage(Prefs.barIcon) private var icon = true
    @AppStorage(Prefs.barSymbol) private var symbol = "gauge.with.dots.needle.33percent"
    @AppStorage(Prefs.barLabels) private var labels = true
    @AppStorage(Prefs.barStyle) private var style = "stacked"
    @AppStorage(Prefs.barMarket) private var marketOn = false
    @AppStorage(Prefs.barMarketID) private var barMarketID = ""
    @AppStorage(Prefs.watchedMarkets) private var watchedRaw = ""
    private var watchedMarkets: [String] { watchedRaw.split(separator: ",").map(String.init) }
    @AppStorage("ai.claude") private var claude = false
    @AppStorage("ai.codex") private var codex = false
    @AppStorage("ai.gemini") private var gemini = false
    @AppStorage("ai.grok") private var grok = false
    @AppStorage(Prefs.menuBarHider) private var hider = false
    @AppStorage(Prefs.menuBarHiderDelay) private var hiderDelay = 10
    @AppStorage(Prefs.claudeUsage) private var claudeUsage = true

    var body: some View {
        Form {
            Section {} header: { PageHeader(page: .menuBar) }
            SettingsSection("menuBar.preview") {
                MenuBarPreview(showIcon: icon, stacked: style != "line")
                Picker(L("Yerleşim", "Layout"), selection: $style) {
                    Text(L("İki satır", "Two lines")).tag("stacked")
                    Text(L("Tek satır", "One line")).tag("line")
                }
                .pickerStyle(.segmented)
            } header: {
                SectionTitle(L("Önizleme", "Preview"))
            }
            SettingsSection("menuBar.system", title: L("Sistem", "System")) {
                ForEach([MenuBarItem.cpu, .ram, .gpu, .swap, .network, .disk, .battery]) { BarToggle(item: $0) }
            }
            SettingsSection("menuBar.other") {
                BarToggle(item: .ai)
                BarToggle(item: .claudeCost)
                    .disabled(!claudeUsage)
                BarToggle(item: .market)
                if marketOn && !watchedMarkets.isEmpty {
                    Picker(L("Gösterilecek piyasa", "Market to show"), selection: $barMarketID) {
                        Text(L("İlk izlenen", "First watched")).tag("")
                        ForEach(watchedMarkets, id: \.self) { Text(verbatim: $0).tag($0) }
                    }
                }
                BarToggle(item: .currency)
                BarToggle(item: .weather)
            } header: {
                SectionTitle(L("Diğer", "Other"))
            } footer: {
                Footnote(claude || codex || gemini || grok
                    ? L("AI limiti, açık sağlayıcılar arasında en çok dolmuş olanı gösterir. Claude Code bugün, bugünkü kullanımın Claude API liste fiyatıyla ne tutacağını gösterir. Döviz kuru, izlenen ilk kuru gösterir.",
                        "AI limit shows the fullest window among the providers you turned on. Claude Code today shows what today's use would cost at Claude API list prices. Exchange rate shows the first watched rate.")
                    : L("AI limitini göstermek için önce AI limitleri sayfasından bir sağlayıcı aç.",
                        "To show an AI limit, first turn on a provider on the AI Limits page."))
            }
            SettingsSection("menuBar.hider") {
                Toggle(L("Kalabalık simgeleri gizle", "Hide crowded icons"), isOn: $hider)
                Picker(L("Kendiliğinden gizle", "Hide again"), selection: $hiderDelay) {
                    Text(L("5 saniye sonra", "After 5 seconds")).tag(5)
                    Text(L("10 saniye sonra", "After 10 seconds")).tag(10)
                    Text(L("30 saniye sonra", "After 30 seconds")).tag(30)
                    Text(L("1 dakika sonra", "After 1 minute")).tag(60)
                    Text(L("Hiç", "Never")).tag(0)
                }
                .disabled(!hider)
                Button(L("Nasıl kullanılır?", "How does it work?")) { MenuBarHider.shared.showHint() }
                    .disabled(!hider)
            } header: {
                SectionTitle(L("Simgeleri gizle", "Hide icons"))
            } footer: {
                Footnote(L("Nabız'ın soluna bir ok ve ince bir çizgi gelir. ⌘ basılı tutup gizlemek istediğin simgeleri çizginin soluna sürükle; oka tıklayınca gizlenir ve geri gelir. Kapatınca her simge yerinde kalır.",
                           "An arrow and a thin line appear left of Nabız. Hold ⌘ and drag the icons you want to hide to the left of the line; clicking the arrow hides them and brings them back. Turning it off leaves every icon where it was."))
            }
            SettingsSection("menuBar.icon") {
                Toggle(L("Simge", "Icon"), isOn: $icon)
                Picker(L("Simge biçimi", "Icon style"), selection: $symbol) {
                    ForEach(BarSymbol.all, id: \.self) { name in
                        Label { Text(verbatim: BarSymbol.title(name)) } icon: { Image(systemName: name) }.tag(name)
                    }
                }
                .disabled(!icon)
                Toggle(L("Etiketleri yaz (CPU, RAM…)", "Show labels (CPU, RAM…)"), isOn: $labels)
                    .disabled(style != "line")
            } footer: {
                Footnote(L("İki satırda etiket her zaman üstte durur. Hiçbiri seçili değilse yalnızca simge görünür. Bellek kritikleşince simge her zaman uyarıya döner.",
                           "Two lines always show the label on top. With nothing picked only the icon shows. When memory turns critical the icon always becomes a warning."))
            }
        }
        .formStyle(.grouped)
    }
}

struct BarToggle: View {
    let item: MenuBarItem
    @AppStorage private var on: Bool

    init(item: MenuBarItem) {
        self.item = item
        _on = AppStorage(wrappedValue: false, item.key)
    }

    var body: some View { Toggle(item.title, isOn: $on) }
}

/// The status item as it will look, refreshed every two seconds.
struct MenuBarPreview: View {
    let showIcon: Bool
    let stacked: Bool

    var body: some View {
        TimelineView(.periodic(from: .now, by: 2)) { _ in
            let text = MenuBarText.compose(monitor: SettingsWindow.monitor)
            let parts = MenuBarText.parts(monitor: SettingsWindow.monitor)
            let symbol = BarSymbol.current
            HStack(spacing: Theme.Spacing.xs) {
                if stacked {
                    let icon = (showIcon || parts.isEmpty) ? NSImage(systemSymbolName: symbol, accessibilityDescription: nil) : nil
                    Image(nsImage: MenuBarText.image(parts: parts, icon: icon, height: NSStatusBar.system.thickness))
                        .renderingMode(.template)
                } else {
                    if showIcon || text.isEmpty { Image(systemName: symbol) }
                    if !text.isEmpty { Text(verbatim: text).monospacedDigit().lineLimit(1) }
                }
            }
            .font(Theme.body)
            .foregroundStyle(Theme.text)
            .padding(.horizontal, Theme.Spacing.s)
            .padding(.vertical, Theme.Spacing.xs)
            .background(Theme.hover, in: Capsule())
            .frame(maxWidth: .infinity)
        }
    }
}

struct PanelPage: View {
    @AppStorage(Prefs.collapsible) private var collapsible = true
    @AppStorage(Prefs.accordion) private var accordion = false
    @AppStorage(Prefs.memoryAppCount) private var memoryCount = 5
    @AppStorage(Prefs.cpuAppCount) private var cpuCount = 3
    @AppStorage(Prefs.sectionOrder) private var order = ""

    var body: some View {
        Form {
            Section {} header: { PageHeader(page: .panel) }
            SettingsSection("panel.folding") {
                Toggle(L("Bölümler katlanabilsin", "Collapsible sections"), isOn: $collapsible)
                Toggle(L("Akordeon: aynı anda tek bölüm açık", "Accordion: one section open at a time"), isOn: $accordion)
                    .disabled(!collapsible)
            } header: {
                SectionTitle(L("Katlama", "Folding"))
            } footer: {
                Footnote(L("Paneldeki bir başlığa tıklayınca o bölüm açılır ya da kapanır. Kapalı bölümün başlığında kısa bir özet görünür.",
                           "Click a heading in the panel to open or close its section. A closed section shows a short summary in its heading."))
            }
            SettingsSection("panel.sections") {
                let ordered = PanelSection.ordered
                ForEach(ordered) { section in
                    SectionSettingRow(section: section, collapsible: collapsible,
                                      isFirst: section == ordered.first, isLast: section == ordered.last)
                }
            } header: {
                SectionTitle(L("Bölümler ve sıraları", "Sections and their order"))
            } footer: {
                HStack(spacing: Theme.Spacing.m) {
                    Button(L("Tümünü aç", "Expand all")) {
                        PanelSection.allCases.forEach { UserDefaults.standard.set(true, forKey: $0.expandedKey) }
                    }
                    .disabled(!collapsible || accordion)
                    Button(L("Tümünü kapat", "Collapse all")) {
                        PanelSection.allCases.forEach { UserDefaults.standard.set(false, forKey: $0.expandedKey) }
                    }
                    .disabled(!collapsible)
                    Spacer()
                    Button(L("Sırayı sıfırla", "Reset order")) { order = "" }
                        .disabled(order.isEmpty)
                }
                .padding(.horizontal, Theme.formInset)
            }
            SettingsSection("panel.tools") {
                ForEach(ToolKind.allCases) { ToolSettingRow(kind: $0) }
            } header: {
                SectionTitle(L("Araçlar", "Tools"))
            } footer: {
                Footnote(L("Kapattığın araçlar paneldeki ızgaradan kalkar.", "Tools you turn off leave the panel's grid."))
            }
            SettingsSection("panel.apps", title: L("Uygulama listesi", "App list")) {
                ValueStepper(L("Bellekte", "By memory"), L("ilk \(memoryCount)", "top \(memoryCount)"), value: $memoryCount, in: 1...10)
                ValueStepper(L("İşlemcide", "By CPU"), L("ilk \(cpuCount)", "top \(cpuCount)"), value: $cpuCount, in: 1...10)
            }
        }
        .formStyle(.grouped)
        .onChange(of: accordion) {
            // Turning accordion on keeps only the first open section open.
            guard accordion, let first = PanelSection.allCases.first(where: { $0.isExpanded }) else { return }
            first.setExpanded(true)
        }
    }
}

struct AdvicePage: View {
    @AppStorage(Prefs.showAdvice) private var showAdvice = true
    @State private var hidden = AdviceSnooze.count

    var body: some View {
        Form {
            Section {} header: { PageHeader(page: .advice) }
            SettingsSection("advice.show") {
                Toggle(L("Panelde önerileri göster", "Show suggestions in the panel"), isOn: $showAdvice)
            } footer: {
                Footnote(L("Paneldeki bir öneriye sağ tıklayınca onu bir günlüğüne, bir haftalığına ya da tamamen gizleyebilirsin. Gizlenen öneri daha ciddileşirse yine görünür.",
                           "Right-click a suggestion in the panel to hide it for a day, a week or for good. A hidden suggestion shows again if it gets more serious."))
            }
            SettingsSection("advice.kinds") {
                ForEach(AdviceKind.allCases) { AdviceKindRow(kind: $0) }
            } header: {
                SectionTitle(L("Ne zaman öneri gelsin", "When to suggest"))
            }
            .disabled(!showAdvice)
            SettingsSection("advice.security") {
                ForEach(SecurityCheck.Kind.allCases, id: \.self) { SecurityWatchRow(kind: $0) }
            } header: {
                SectionTitle(L("Güvenlik kontrolleri", "Security checks"))
            } footer: {
                Footnote(L("Güvenlik duvarı macOS'ta zaten kapalı gelir; evde modemin arkasında çoğu zaman gerekmez. Ortak Wi‑Fi'da sık çalışıyorsan aç.",
                           "The firewall ships off on macOS and is rarely needed behind a home router. Turn it on here if you often work on public Wi‑Fi."))
            }
            .disabled(!showAdvice || !AdviceKind.security.isOn)
            BoostNeverCloseSection()
            SettingsSection("advice.hidden") {
                HStack {
                    Text(hidden == 0 ? L("Gizlenen öneri yok", "No hidden suggestions") : L("\(hidden) öneri gizli", "\(hidden) hidden"))
                        .foregroundStyle(Theme.textMuted)
                    Spacer()
                    Button(L("Hepsini geri getir", "Show them again")) {
                        AdviceSnooze.clear()
                        hidden = 0
                        SettingsWindow.monitor?.adviceSettingsChanged()
                    }
                    .disabled(hidden == 0)
                }
            }
        }
        .formStyle(.grouped)
        .onAppear { hidden = AdviceSnooze.count }
    }
}

/// The apps "Speed up" (and the suggestions' Quit) never close.
struct BoostNeverCloseSection: View {
    @AppStorage(Prefs.boostNeverClose) private var list = ""

    var body: some View {
        SettingsSection("advice.boost") {
            ForEach(bundles, id: \.self) { bundle in
                HStack {
                    Text(verbatim: appName(bundle))
                    Spacer()
                    Button { save(bundles.filter { $0 != bundle }) } label: { Image(systemName: "minus.circle") }
                        .buttonStyle(TextButtonStyle(color: Theme.textMuted))
                        .accessibilityLabel(L("Listeden çıkar", "Remove from the list"))
                }
            }
            Button { add() } label: { Label(L("Uygulama ekle…", "Add an app…"), systemImage: "plus") }
        } header: {
            SectionTitle(L("Hızlandır: hiç kapatma", "Speed up: never close"))
        } footer: {
            Footnote(L("Hızlandır yalnızca 2 saattir kullanmadığın, 300 MB'tan fazla bellek tutan ve son 10 dakikada hiçbir iş yapmayan uygulamaları kapatır: ses çalan, mikrofonu açık olan, ekranda görünen, uykuyu engelleyen (dışa aktarma, indirme, build) ya da bir komut çalıştıranlar açık kalır. Finder, Claude ve şifre uygulamaları da hiç kapatılmaz.",
                       "Speed up only closes apps you haven't used for 2 hours that hold over 300 MB and did no work in the last 10 minutes: apps playing sound, using the microphone, showing on screen, keeping the Mac awake (an export, a download, a build) or running a command stay open. Finder, Claude and password apps are never closed either."))
        }
    }

    private var bundles: [String] { list.split(separator: ",").map(String.init) }
    private func save(_ bundles: [String]) { list = bundles.joined(separator: ",") }

    private func appName(_ bundle: String) -> String {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle)
            .map { FileManager.default.displayName(atPath: $0.path).replacingOccurrences(of: ".app", with: "") } ?? bundle
    }

    private func add() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowsMultipleSelection = true
        NSApp.activate()
        guard panel.runModal() == .OK else { return }
        save(Array(Set(bundles + panel.urls.compactMap { Bundle(url: $0)?.bundleIdentifier })).sorted())
    }
}

struct AdviceKindRow: View {
    let kind: AdviceKind
    @AppStorage private var on: Bool

    init(kind: AdviceKind) {
        self.kind = kind
        _on = AppStorage(wrappedValue: true, kind.prefKey)
    }

    var body: some View {
        Toggle(isOn: Binding(get: { on }, set: { on = $0; SettingsWindow.monitor?.adviceSettingsChanged() })) {
            VStack(alignment: .leading, spacing: Theme.Spacing.xs / 2) {
                Text(verbatim: kind.title)
                Text(verbatim: kind.detail).font(Theme.small).foregroundStyle(Theme.textMuted)
            }
        }
    }
}

struct SecurityWatchRow: View {
    let kind: SecurityCheck.Kind
    @AppStorage private var on: Bool

    init(kind: SecurityCheck.Kind) {
        self.kind = kind
        _on = AppStorage(wrappedValue: kind.watchedByDefault, kind.prefKey)
    }

    var body: some View {
        let state = SettingsWindow.monitor?.security.first { $0.kind == kind }
        Toggle(isOn: Binding(get: { on }, set: { on = $0; SettingsWindow.monitor?.adviceSettingsChanged() })) {
            HStack {
                Text(verbatim: SecurityCheck(kind: kind, on: true).title)
                Spacer()
                if let state {
                    Text(state.on ? L("açık", "on") : L("kapalı", "off"))
                        .font(Theme.small).foregroundStyle(state.on ? Theme.textMuted : Theme.warning.mark)
                }
            }
        }
    }
}

struct ToolSettingRow: View {
    let kind: ToolKind
    @AppStorage(Prefs.hiddenTools) private var hidden = ""

    var body: some View {
        Toggle(isOn: Binding(get: { !set.contains(kind.rawValue) }, set: { on in
            var list = set
            if on { list.remove(kind.rawValue) } else { list.insert(kind.rawValue) }
            hidden = ToolKind.allCases.map(\.rawValue).filter(list.contains).joined(separator: ",")
        })) {
            Label {
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: kind.title)
                    Text(verbatim: kind.help).font(Theme.small).foregroundStyle(Theme.textMuted)
                }
            } icon: {
                Image(systemName: kind.symbol)
            }
        }
    }

    private var set: Set<String> { Set(hidden.split(separator: ",").map(String.init)) }
}

/// "↑ ↓  Simulators   ☑ Open   [on]": its place in the panel, whether it shows, and whether it starts open.
struct SectionSettingRow: View {
    let section: PanelSection
    let collapsible: Bool
    var isFirst = false
    var isLast = false
    @AppStorage private var shown: Bool
    @AppStorage private var expanded: Bool

    init(section: PanelSection, collapsible: Bool, isFirst: Bool, isLast: Bool) {
        self.section = section
        self.collapsible = collapsible
        self.isFirst = isFirst
        self.isLast = isLast
        _shown = AppStorage(wrappedValue: true, section.showKey)
        _expanded = AppStorage(wrappedValue: true, section.expandedKey)
    }

    var body: some View {
        LabeledContent {
            HStack(spacing: Theme.Spacing.l) {
                Toggle(L("Açık", "Open"), isOn: Binding(get: { expanded }, set: { section.setExpanded($0) }))
                    .toggleStyle(.checkbox)
                    .disabled(!shown || !collapsible)
                Toggle(section.title, isOn: $shown).labelsHidden().toggleStyle(.switch).controlSize(.small)
            }
        } label: {
            HStack(spacing: Theme.Spacing.s) {
                MoveButtons(up: isFirst ? nil : { PanelSection.move(section, by: -1) },
                            down: isLast ? nil : { PanelSection.move(section, by: 1) })
                Image(systemName: section.symbol).foregroundStyle(Theme.textMuted).frame(width: Theme.menuIcon)
                Text(verbatim: section.title)
            }
        }
    }
}

/// Two small arrows that move a row up or down; a missing action greys its arrow out.
struct MoveButtons: View {
    let up: (() -> Void)?
    let down: (() -> Void)?

    var body: some View {
        HStack(spacing: Theme.Spacing.xs / 2) {
            Button { up?() } label: { Image(systemName: "chevron.up") }.disabled(up == nil)
            Button { down?() } label: { Image(systemName: "chevron.down") }.disabled(down == nil)
        }
        .buttonStyle(TextButtonStyle(font: Theme.small, color: Theme.textMuted))
        .help(L("Sırasını değiştir", "Change its place"))
    }
}

/// The calendar: on/off (macOS asks for access), which calendars, and the heads-up.
struct CalendarPage: View {
    @AppStorage(Prefs.calendarEnabled) private var enabled = false
    @AppStorage(Prefs.calendarHidden) private var hidden = ""
    @AppStorage(Prefs.calendarAlert) private var alert = true
    @AppStorage(Prefs.remindersEnabled) private var remindersOn = false
    private let agenda = CalendarAgenda.shared

    var body: some View {
        Form {
            Section {} header: { PageHeader(page: .calendar) }
            SettingsSection("calendar.main") {
                Toggle(L("Takvimi göster", "Show the calendar"), isOn: $enabled)
                if enabled && agenda.denied {
                    HStack {
                        Text(L("Nabız'ın takvim izni kapalı.", "Nabız has no calendar access."))
                        Spacer()
                        Button(L("İzni aç…", "Allow…")) {
                            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars")!)
                        }
                    }
                }
                Toggle(L("Toplantıdan 1 dk önce bildir", "Notify 1 min before a meeting"), isOn: $alert).disabled(!enabled)
                Toggle(L("Bugünün hatırlatıcılarını da göster", "Show today's reminders too"), isOn: $remindersOn).disabled(!enabled)
                if enabled && remindersOn && Reminders.shared.denied {
                    HStack {
                        Text(L("Nabız'ın Hatırlatıcılar izni kapalı.", "Nabız has no access to Reminders."))
                        Spacer()
                        Button(L("İzni aç…", "Allow…")) { Reminders.shared.openPrivacy() }
                    }
                }
            } footer: {
                Footnote(L("Panelde bugünün kalan etkinlikleri görünür; görüntülü toplantı bağlantısı (Zoom, Meet, Teams, Webex, FaceTime…) olana tıklayınca katılırsın. Başlatıcıda \"takvim\" ya da \"katıl\" yaz; hatırlatıcı eklemek için \"hatırlat yarın 10'da …\". Takvim yalnızca bu Mac'te okunur.",
                           "The panel shows what's left today; click one with a call link (Zoom, Meet, Teams, Webex, FaceTime…) to join. Type \"calendar\" or \"join\" in the launcher, or \"remind tomorrow 10:00 …\" to add a reminder. The calendar is read only on this Mac."))
            }
            if enabled && agenda.authorized {
                SettingsSection("calendar.calendars") {
                    ForEach(agenda.calendars, id: \.id) { calendar in
                        Toggle(isOn: Binding(get: { !hiddenSet.contains(calendar.id) }, set: { show in
                            var set = hiddenSet
                            if show { set.remove(calendar.id) } else { set.insert(calendar.id) }
                            hidden = set.sorted().joined(separator: ",")
                            agenda.reload()
                        })) {
                            HStack(spacing: Theme.Spacing.s) {
                                Circle().fill(calendar.color).frame(width: 8, height: 8)
                                Text(verbatim: calendar.title)
                            }
                        }
                    }
                } header: {
                    SectionTitle(L("Takvimler", "Calendars"))
                }
            }
        }
        .formStyle(.grouped)
        .onAppear { agenda.update(); agenda.reload() }
    }

    private var hiddenSet: Set<String> { Set(hidden.split(separator: ",").map(String.init)) }
}

struct AboutPage: View {
    /// Read once; cleared after reporting so the button goes away.
    @State private var lastCrash = CrashReporter.latest
    @State private var copiedLog = false

    private func copyLog() {
        Task {
            // Reading the log can take a moment; off the main thread.
            let text = await Task.detached(priority: .userInitiated) { Log.report() }.value
            ClipboardHistory.shared.writeOwn(text)
            copiedLog = true
            try? await Task.sleep(for: .seconds(2))
            copiedLog = false
        }
    }

    var body: some View {
        VStack(spacing: Theme.Spacing.m) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 64, height: 64)
            Text(verbatim: "Nabız").font(Theme.title).foregroundStyle(Theme.text)
            Text(verbatim: L("Sürüm", "Version") + " " + (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"))
                .font(Theme.small).foregroundStyle(Theme.textMuted)
            UpdateRow()
            Text(L("Mac'inin nabzını menü çubuğunda tutar. Açık kaynak, GPLv3 lisansı.",
                   "Keeps your Mac's pulse in the menu bar. Open source, GPLv3 license."))
                .font(Theme.body).foregroundStyle(Theme.text).multilineTextAlignment(.center)
            Text(L("Ölçümler Mac'inde yapılır. Döviz kurları Avrupa Merkez Bankası'ndan (frankfurter.dev) gelir; AI limitleri yalnızca açtığın sağlayıcıların kendi sunucularından okunur.",
                   "Everything is measured on your Mac. Rates come from the European Central Bank (frankfurter.dev); AI limits are read only from the providers you turn on, from their own servers."))
                .font(Theme.small).foregroundStyle(Theme.textMuted).multilineTextAlignment(.center)
            HStack(spacing: Theme.Spacing.l) {
                Button(L("Neler yapabilir?", "What can it do?")) { HelpWindow.show() }
                Button(copiedLog ? L("Kopyalandı", "Copied") : L("Günlüğü kopyala", "Copy the log")) { copyLog() }
                    .help(L("Bu açılıştan beri Nabız'ın kaydettiği hataları panoya kopyalar; bir sorunu bildirirken ekle. Yazdığın, kopyaladığın ya da sorduğun şeyler içinde olmaz.",
                            "Copies the problems Nabız noted since it opened, to add when you report one. What you type, copy or ask is never in it."))
                if let crash = lastCrash {
                    Button(L("Son çökmeyi bildir (\(crash.date.formatted(date: .abbreviated, time: .omitted)))",
                             "Report the last crash (\(crash.date.formatted(date: .abbreviated, time: .omitted)))")) {
                        CrashReporter.report(crash.url)
                        lastCrash = nil
                    }
                }
            }
            .font(Theme.small)
        }
        .padding(Theme.Spacing.xxl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct UpdateRow: View {
    private let updater = Updater.shared

    var body: some View {
        if let release = updater.available {
            Button(updater.installing ? L("Güncelleniyor…", "Updating…") : L("\(release.version) sürümüne güncelle…", "Update to \(release.version)…")) {
                updater.offer()
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.accent)
            .disabled(updater.installing)
        } else {
            Button(updater.status == .checking ? L("Denetleniyor…", "Checking…") : L("Güncellemeleri denetle", "Check for updates")) {
                updater.check(force: true)
            }
            .disabled(updater.status == .checking)
        }
        switch updater.status {
        case .upToDate:
            Text(L("Güncelsin (\(Updater.current))", "You're up to date (\(Updater.current))"))
                .font(Theme.small).foregroundStyle(Palette.green.mark)
        case .failed(let reason):
            Text(L("Denetlenemedi: \(reason)", "Couldn't check: \(reason)"))
                .font(Theme.small).foregroundStyle(Theme.warning.mark)
        default:
            EmptyView()
        }
        if let checked = updater.checkedAt {
            Text(verbatim: L("Son denetim: ", "Last checked ") + checked.formatted(.relative(presentation: .named).locale(Format.locale)))
                .font(Theme.small).foregroundStyle(Theme.textMuted)
        }
        if let error = updater.lastError {
            Text(verbatim: error).font(Theme.small).foregroundStyle(Theme.warning.mark)
        }
    }
}

struct AppearancePage: View {
    @AppStorage(Prefs.accentColor) private var accent = "green"
    @AppStorage(Prefs.customAccent) private var customHex = "#1DB954"
    @AppStorage(Prefs.panelStyle) private var style = "material"
    @AppStorage(Prefs.panelWidth) private var width = 320
    @AppStorage(Prefs.textSize) private var textSize = "normal"
    @AppStorage(Prefs.fontDesign) private var fontDesign = "standard"
    @AppStorage(Prefs.density) private var density = "normal"
    @AppStorage(Prefs.meterStyle) private var meterStyle = "thin"
    @AppStorage(Prefs.appearanceMode) private var mode = "system"
    @AppStorage(Prefs.barColors) private var barColors = false
    @AppStorage(Prefs.barAnimate) private var barAnimate = true

    var body: some View {
        Form {
            Section {} header: { PageHeader(page: .appearance) }
            SettingsSection("appearance.accent") {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(Theme.settingsIcon + Theme.Spacing.s), spacing: Theme.Spacing.s),
                                         count: 9), alignment: .leading, spacing: Theme.Spacing.s) {
                    ForEach(AccentChoice.swatches) { Swatch(choice: $0, selected: accent == $0.rawValue) { accent = $0.rawValue } }
                }
                .padding(.vertical, Theme.Spacing.xs)
                LabeledContent(L("Sistemin vurgu rengi", "System accent colour")) {
                    Swatch(choice: .system, selected: accent == AccentChoice.system.rawValue) { accent = $0.rawValue }
                }
                LabeledContent(L("Kendi rengin", "Your own colour")) {
                    HStack(spacing: Theme.Spacing.m) {
                        if accent == AccentChoice.custom.rawValue {
                            Text(verbatim: customHex.uppercased()).font(Theme.small).monospacedDigit().foregroundStyle(Theme.textMuted)
                        }
                        ColorPicker("", selection: customBinding, supportsOpacity: false).labelsHidden()
                    }
                }
            } header: {
                SectionTitle(L("Vurgu rengi", "Accent colour"))
            } footer: {
                Footnote(L("Göstergeler, düğmeler, açık araçlar, başlatıcı ve grafikler bu rengi alır. Turuncu ve kırmızı uyarılar için ayrıldı; çok açık bir renk seçersen yazılar zor okunabilir.",
                           "Meters, buttons, active tools, the launcher and charts take this colour. Orange and red are kept for warnings; a very light colour can make text hard to read."))
            }
            SettingsSection("appearance.theme", title: L("Tema", "Theme")) {
                Picker(L("Görünüm", "Appearance"), selection: $mode) {
                    Text(L("Sistem", "System")).tag("system")
                    Text(L("Açık", "Light")).tag("light")
                    Text(L("Koyu", "Dark")).tag("dark")
                }
                .pickerStyle(.segmented)
                Picker(L("Arka plan", "Background"), selection: $style) {
                    Text(L("Buzlu cam", "Frosted")).tag("material")
                    Text(L("Opak", "Opaque")).tag("opaque")
                }
                .pickerStyle(.segmented)
            }
            SettingsSection("appearance.text", title: L("Yazı", "Text")) {
                Picker(L("Yazı tipi", "Typeface"), selection: $fontDesign) {
                    Text(L("Standart", "Standard")).tag("standard")
                    Text(L("Yuvarlak", "Rounded")).font(.system(.body, design: .rounded)).tag("rounded")
                    Text(L("Eşit aralıklı", "Monospaced")).font(.system(.body, design: .monospaced)).tag("mono")
                }
                .pickerStyle(.segmented)
                Picker(L("Yazı boyutu", "Text size"), selection: $textSize) {
                    Text(L("Normal", "Normal")).tag("normal")
                    Text(L("Büyük", "Large")).tag("large")
                }
                .pickerStyle(.segmented)
            }
            SettingsSection("appearance.panel", title: L("Panel", "Panel")) {
                Picker(L("Genişlik", "Width"), selection: $width) {
                    Text(L("Dar", "Narrow")).tag(300)
                    Text(L("Normal", "Normal")).tag(320)
                    Text(L("Geniş", "Wide")).tag(360)
                }
                .pickerStyle(.segmented)
                Picker(L("Satırlar", "Rows"), selection: $density) {
                    Text(L("Sıkı", "Compact")).tag("compact")
                    Text(L("Normal", "Normal")).tag("normal")
                    Text(L("Ferah", "Roomy")).tag("roomy")
                }
                .pickerStyle(.segmented)
                Picker(L("Çubuklar", "Bars"), selection: $meterStyle) {
                    Text(L("İnce", "Thin")).tag("thin")
                    Text(L("Kalın", "Thick")).tag("thick")
                }
                .pickerStyle(.segmented)
            }
            SettingsSection("appearance.menuBar") {
                Toggle(L("Değerleri renklendir", "Colour the values"), isOn: $barColors)
                Toggle(L("Değişen rakamları kaydır", "Roll changing digits"), isOn: $barAnimate)
            } header: {
                SectionTitle(L("Menü çubuğu", "Menu bar"))
            } footer: {
                Footnote(L("Dikkat isteyen değer turuncu ya da kırmızı olur (yoğun CPU, sıkışık bellek, azalan pil, biten AI limiti); bol kalan AI limiti yeşil, piyasalar yükselişte yeşil, düşüşte kırmızı. Her şey yolundaysa menü çubuğu sade kalır. Simge biçimi Menü çubuğu sayfasında.",
                           "A value that needs attention turns orange or red (busy CPU, tight memory, low battery, an AI limit running out); an AI limit with plenty left is green, markets go green when up and red when down. When all is well the menu bar stays plain. The icon style is on the Menu Bar page."))
            }
            SettingsSection("appearance.reset") {
                Button(L("Görünümü sıfırla", "Reset appearance")) {
                    for key in [Prefs.accentColor, Prefs.customAccent, Prefs.panelStyle, Prefs.panelWidth, Prefs.textSize, Prefs.fontDesign,
                                Prefs.density, Prefs.meterStyle, Prefs.appearanceMode, Prefs.barColors, Prefs.barAnimate] {
                        UserDefaults.standard.removeObject(forKey: key)
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    /// The colour well: picking a colour also makes it the accent.
    private var customBinding: Binding<Color> {
        Binding(get: { Color(hex: customHex) ?? Palette.green.fill }, set: { color in
            guard let rgb = NSColor(color).usingColorSpace(.sRGB) else { return }
            customHex = String(format: "#%02X%02X%02X", Int((rgb.redComponent * 255).rounded()),
                               Int((rgb.greenComponent * 255).rounded()), Int((rgb.blueComponent * 255).rounded()))
            accent = AccentChoice.custom.rawValue
        })
    }
}

/// One accent colour: a dot, ringed and ticked when chosen.
struct Swatch: View {
    let choice: AccentChoice
    let selected: Bool
    let pick: (AccentChoice) -> Void

    var body: some View {
        Button { pick(choice) } label: {
            Circle().fill(choice.color)
                .frame(width: Theme.settingsIcon, height: Theme.settingsIcon)
                .overlay {
                    if selected { Image(systemName: "checkmark").font(Theme.smallStrong).foregroundStyle(.white) }
                }
                .padding(Theme.Spacing.xs / 2)
                .overlay(Circle().strokeBorder(selected ? choice.color : .clear, lineWidth: 2))
        }
        .buttonStyle(.plain)
        .help(choice.title)
        .accessibilityLabel(choice.title)
    }
}

struct SchedulesPage: View {
    private let scheduler = Scheduler.shared

    var body: some View {
        Form {
            Section {} header: { PageHeader(page: .schedules) }
            SettingsSection("schedules.list") {
                if scheduler.tasks.isEmpty {
                    Text(L("Henüz görev yok. Aşağıdan hazır bir tane ekle ya da kendin oluştur.",
                           "No tasks yet. Add a ready-made one below, or make your own."))
                        .foregroundStyle(Theme.textMuted)
                }
                ForEach(scheduler.tasks) { TaskRow(task: $0) }
            } header: {
                SectionTitle(L("Görevler", "Tasks"))
            } footer: {
                Footnote(L("Görev seçtiğin saatte kendiliğinden çalışır ve kısa bir bildirim gönderir. Mac o saatte uykudaysa 6 saat içinde uyanınca telafi edilir; daha geç olursa bir sonraki güne kalır.",
                           "A task runs on its own at the time you set and posts a short notification. If the Mac was asleep, it catches up within 6 hours of waking; later than that it waits for its next day."))
            }
            SettingsSection("schedules.add", title: L("Ekle", "Add")) {
                Menu {
                    ForEach(ScheduledAction.allCases) { action in
                        Button { scheduler.add(ScheduledTask(action: action, hour: 9, minute: 0)) } label: {
                            Label(action.title, systemImage: action.symbol)
                        }
                    }
                } label: {
                    Label(L("Yeni görev", "New task"), systemImage: "plus")
                }
                ForEach(Scheduler.presets.filter { preset in !scheduler.tasks.contains { $0.action == preset.action } }, id: \.action) { preset in
                    Button { scheduler.add(preset) } label: {
                        HStack {
                            Image(systemName: preset.action.symbol).frame(width: Theme.menuIcon)
                            Text(verbatim: preset.action.title)
                            Spacer()
                            Text(verbatim: "\(WeekdayChips.summary(preset.weekdays)) \(preset.timeText)").foregroundStyle(Theme.textMuted)
                            Image(systemName: "plus.circle").foregroundStyle(Theme.accent)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .formStyle(.grouped)
    }
}

/// One task: on/off, what it does, when, which days, and a menu to run it now or delete it.
struct TaskRow: View {
    let task: ScheduledTask
    private let scheduler = Scheduler.shared

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            HStack(spacing: Theme.Spacing.s) {
                Toggle("", isOn: binding(\.enabled)).labelsHidden().toggleStyle(.switch).controlSize(.small)
                Image(systemName: task.action.symbol).foregroundStyle(task.enabled ? Theme.accent : Theme.textMuted)
                    .frame(width: Theme.menuIcon)
                Text(verbatim: task.action.title).font(Theme.bodyStrong)
                Spacer()
                DatePicker("", selection: timeBinding, displayedComponents: .hourAndMinute).labelsHidden().fixedSize()
                Menu {
                    Button(L("Şimdi çalıştır", "Run now")) { scheduler.runNow(task) }
                    Divider()
                    Button(L("Sil", "Delete"), role: .destructive) { scheduler.remove(task) }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
            }
            if task.action == .reminder {
                TextField(L("Hatırlatma metni", "Reminder text"), text: binding(\.note))
            }
            WeekdayChips(days: binding(\.weekdays)).fixedSize()
            HStack {
                if task.enabled, let next = task.next() {
                    Text(L("Sıradaki: ", "Next: ") + next.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened).locale(Format.locale)))
                        .font(Theme.small).foregroundStyle(Theme.textMuted)
                }
            }
        }
        .padding(.vertical, Theme.Spacing.xs)
        .opacity(task.enabled ? 1 : 0.6)
    }

    private func binding<Value>(_ path: WritableKeyPath<ScheduledTask, Value>) -> Binding<Value> {
        Binding(get: { task[keyPath: path] }, set: { value in
            var copy = task
            copy[keyPath: path] = value
            scheduler.update(copy)
        })
    }

    private var timeBinding: Binding<Date> {
        Binding(get: {
            Calendar.current.date(bySettingHour: task.hour, minute: task.minute, second: 0, of: Date()) ?? Date()
        }, set: { date in
            var copy = task
            copy.hour = Calendar.current.component(.hour, from: date)
            copy.minute = Calendar.current.component(.minute, from: date)
            // Changing the time starts it afresh from now.
            copy.lastRun = Date()
            scheduler.update(copy)
        })
    }
}

/// Seven toggles, Monday first: "Pzt Sal Çar Per Cum Cmt Paz".
struct WeekdayChips: View {
    @Binding var days: Set<Int>
    private static let order = [2, 3, 4, 5, 6, 7, 1]

    var body: some View {
        HStack(spacing: Theme.Spacing.xs) {
            ForEach(Self.order, id: \.self) { day in
                let on = days.contains(day)
                Button {
                    if on { if days.count > 1 { days.remove(day) } } else { days.insert(day) }
                } label: {
                    Text(verbatim: Self.name(day)).font(Theme.small)
                        .lineLimit(1)
                        .fixedSize()
                        .foregroundStyle(on ? .white : Theme.textMuted)
                        .padding(.horizontal, Theme.Spacing.s)
                        .padding(.vertical, Theme.Spacing.xs / 2)
                        .background(on ? Theme.accent : Theme.hover, in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }

    static func name(_ day: Int) -> String {
        let symbols = Format.locale.identifier.hasPrefix("tr")
            ? ["Paz", "Pzt", "Sal", "Çar", "Per", "Cum", "Cmt"] : ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
        return symbols[(day - 1) % 7]
    }

    /// "Her gün", "Hafta içi", or the day names.
    static func summary(_ days: Set<Int>) -> String {
        if days.count == 7 { return L("Her gün", "Every day") }
        if days == Set(2...6) { return L("Hafta içi", "Weekdays") }
        if days == [1, 7] { return L("Hafta sonu", "Weekends") }
        return order.filter(days.contains).map(name).joined(separator: " ")
    }
}
