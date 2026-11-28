// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import Observation
import ServiceManagement
import Carbon.HIToolbox
import SwiftUI

struct LauncherPage: View {
    @AppStorage(Prefs.hotkey) private var hotkey = true
    @AppStorage(Prefs.launcherApps) private var apps = true
    @AppStorage(Prefs.launcherClipboard) private var clips = true
    @AppStorage(Prefs.launcherWindows) private var windows = true
    @AppStorage(Prefs.launcherSearch) private var searchEngine = "g"
    private let store = LauncherStore.shared

    var body: some View {
        Form {
            Section {} header: { PageHeader(page: .launcher) }
            SettingsSection("launcher.main") {
                Toggle(L("⌃⌥Boşluk ile aç", "Open with ⌃⌥Space"), isOn: $hotkey)
                Toggle(L("Uygulamaları ara", "Search apps"), isOn: $apps)
                Toggle(L("Pano öğelerini göster", "Show clipboard items"), isOn: $clips)
                Toggle(L("Açık pencereleri göster", "Show open windows"), isOn: $windows)
                Button(L("Başlatıcıyı aç", "Open the launcher")) { LauncherPanel.shared.show() }
            } footer: {
                Footnote(L("Yaz: uygulama adı, komut (kilitle, uyut, sol yarı…), hesap (12*4, 100 usd, 5 km mi), \"25 dk\" zamanlayıcı ya da \"g kelime\" ile web araması. \"pencere\" tüm açık pencereleri listeler. ↑↓ seç, ↩ çalıştır, ⌘↩ ikinci işlem, esc kapat.",
                           "Type an app name, a command (lock, sleep, left half…), maths (12*4, 100 usd, 5 km mi), \"25 min\" for a timer or \"g words\" to search the web. \"windows\" lists every open window. ↑↓ to pick, ↩ to run, ⌘↩ for the second action, esc to close."))
            }
            SettingsSection("launcher.search") {
                Picker(L("Varsayılan arama motoru", "Default search engine"), selection: $searchEngine) {
                    ForEach(store.quicklinks.filter(\.takesQuery)) { link in Text(verbatim: link.name).tag(link.keyword) }
                }
            } footer: {
                Footnote(L("Başka sonuç olmayınca yazdığın bununla aranır. Kısaltmadan sonra Boşluk ya da ⇥ (\"gh\" ⇥) o bağlantıda arar.",
                           "What you type is searched here when nothing else matches. Space or ⇥ after a keyword (\"gh\" ⇥) searches that link instead."))
            }
            SettingsSection("launcher.quicklinks") {
                ForEach(store.quicklinks) { QuicklinkRow(link: $0) }
                HStack {
                    Button {
                        store.save(quicklink: Quicklink(keyword: "", name: L("Yeni bağlantı", "New link"), url: "https://"))
                    } label: { Label(L("Bağlantı ekle", "Add a link"), systemImage: "plus") }
                    Spacer()
                    Button(L("Varsayılanlar", "Defaults")) {
                        store.quicklinks.forEach(store.remove(quicklink:))
                        LauncherStore.defaultQuicklinks.forEach(store.save(quicklink:))
                    }
                }
            } header: {
                SectionTitle(L("Hızlı bağlantılar", "Quicklinks"))
            } footer: {
                Footnote(L("Adreste {query} yazan yere, kısaltmadan sonra yazdığın gelir: \"gh nabiz\" → GitHub'da nabiz araması.",
                           "{query} in the address is replaced by what you type after the keyword: \"gh nabiz\" searches GitHub for nabiz."))
            }
            BindingsSection()
            SettingsSection("launcher.aiCommands") {
                HStack {
                    Text(L("Kendi AI komutların", "Your own AI commands"))
                    Spacer()
                    Button(L("Ayarlar → AI'da", "In Settings → AI")) { SettingsWindow.show(.ai) }
                }
            }
        }
        .formStyle(.grouped)
    }
}

struct ExtensionsPage: View {
    var body: some View {
        Form {
            Section {} header: { PageHeader(page: .extensions) }
            ExtensionsSection()
            DownloadSection()
            FileShelfSection()
        }
        .formStyle(.grouped)
    }
}

/// Launcher rows given their own shortcut or alias (⌘K in the launcher → Set a shortcut / Set an alias).
struct BindingsSection: View {
    private let bindings = ItemBindings.shared

    var body: some View {
        SettingsSection("launcher.bindings") {
            if bindings.all.isEmpty {
                Text(L("Henüz yok.", "None yet.")).foregroundStyle(Theme.textMuted)
            }
            ForEach(bindings.all) { binding in
                HStack {
                    Text(verbatim: binding.title).lineLimit(1)
                    Spacer()
                    if let alias = binding.alias {
                        Button(alias) { bindings.askAlias(id: binding.id, title: binding.title) }
                            .buttonStyle(TextButtonStyle(color: Theme.textMuted))
                    }
                    if let combo = binding.combo {
                        Button(combo.label) { bindings.askCombo(id: binding.id, title: binding.title) }
                            .buttonStyle(TextButtonStyle(color: Theme.text)).monospacedDigit()
                    }
                    Button { bindings.remove(binding.id) } label: { Image(systemName: "minus.circle") }
                        .buttonStyle(TextButtonStyle(color: Theme.textMuted))
                        .help(L("Kaldır", "Remove"))
                }
            }
        } header: {
            SectionTitle(L("Kendi kısayolların ve takma adların", "Your shortcuts and aliases"))
        } footer: {
            Footnote(L("Başlatıcıda bir uygulama ya da komut seç, ⌘K'ya bas, \"Kısayol ata…\" ya da \"Takma ad ver…\" de. Kısayol her uygulamadayken çalışır; takma adı (örn. \"ss\") yazınca o satır en üste çıkar.",
                       "Pick an app or command in the launcher, press ⌘K and choose \"Set a shortcut…\" or \"Set an alias…\". The shortcut works from any app; type the alias (e.g. \"ss\") and that row comes first."))
        }
    }
}

/// The user's own AI prompts, run on the selected or copied text from the launcher or its ⌘K menu.
struct AICommandsSection: View {
    @AppStorage(Prefs.aiAsk) private var aiAsk = true
    private let store = AICommandStore.shared

    var body: some View {
        SettingsSection("ai.commands") {
            ForEach(store.commands) { command in
                AICommandRow(command: Binding(get: { store.commands.first { $0.id == command.id } ?? command },
                                              set: { new in
                                                  if let index = store.commands.firstIndex(where: { $0.id == command.id }) { store.commands[index] = new }
                                              }))
            }
            HStack {
                Button {
                    store.commands.append(AICommand(name: L("Yeni komut", "New command"), prompt: ""))
                } label: { Label(L("Komut ekle", "Add a command"), systemImage: "plus") }
                Spacer()
                if store.commands.isEmpty {
                    Button(L("Örnekleri ekle", "Add examples")) { store.commands = AICommand.examples }
                }
            }
        } header: {
            SectionTitle(L("Kendi AI komutların", "Your own AI commands"))
        } footer: {
            Footnote(aiAsk
                ? L("Seçili metinde (yoksa son kopyaladığında) çalışır. Başlatıcıda \"AI: ad\" olarak ve ⌘K menüsünde çıkar; ⌘K ile kısayol da atayabilirsin. İstemde {text} yazdığın yere metin gelir.",
                    "Runs on the selected text (or the last thing you copied). Shows in the launcher as \"AI: name\" and in the ⌘K menu; give it a shortcut with ⌘K. {text} in the prompt is replaced by the text.")
                : L("AI'a sor kapalı; Ayarlar → AI'dan aç.", "Ask AI is off; turn it on in Settings → AI."))
        }
    }
}

struct AICommandRow: View {
    @Binding var command: AICommand

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            HStack {
                TextField(L("Ad", "Name"), text: $command.name).labelsHidden()
                Button { AICommandStore.shared.commands.removeAll { $0.id == command.id } } label: { Image(systemName: "minus.circle") }
                    .buttonStyle(TextButtonStyle(color: Theme.textMuted))
            }
            TextField(L("İstem: ne yapsın?", "Prompt: what should it do?"), text: $command.prompt, axis: .vertical)
                .labelsHidden()
                .lineLimit(2...5)
        }
        .padding(.vertical, Theme.Spacing.xs)
    }
}

/// Files, Shortcuts and scripts in the launcher.
struct ExtensionsSection: View {
    @AppStorage(Prefs.launcherFiles) private var files = true
    @AppStorage(Prefs.launcherShortcuts) private var shortcuts = true
    private let extensions = Extensions.shared

    var body: some View {
        SettingsSection("extensions.files") {
            Toggle(L("Aramada dosyaları da göster", "Show files in searches"), isOn: $files)
            Toggle(L("Kestirmeler uygulamasındaki kestirmeleri göster", "Show your Shortcuts"), isOn: Binding(get: { shortcuts }, set: { on in
                shortcuts = on
                extensions.refreshIfNeeded(force: true)
            }))
            LabeledContent(L("Betikler", "Scripts")) {
                HStack(spacing: Theme.Spacing.m) {
                    Text(L("\(extensions.scripts.count) betik", "\(extensions.scripts.count) scripts")).foregroundStyle(Theme.textMuted)
                    Button(L("Klasörü aç", "Open folder")) { NSWorkspace.shared.open(Extensions.scriptsFolder) }
                    Button(L("Örnek ekle", "Add example")) { extensions.createSample() }
                }
            }
        } header: {
            SectionTitle(L("Dosyalar, kestirmeler ve betikler", "Files, Shortcuts and scripts"))
        } footer: {
            Footnote(L("\"/\" ile başlarsan yalnızca dosyalar aranır (Spotlight dizini). Betik klasörüne koyduğun her .sh, .py ya da çalıştırılabilir dosya başlatıcıda bir komut olur; yazdığı çıktı panoya kopyalanır. Başlık için ilk satırlara \"# @nabiz.title Adı\" yaz; \"# @nabiz.mode fullOutput\" çıktının tamamını başlatıcıda gösterir, \"compact\" yalnızca son satırını.",
                       "Start with \"/\" to search only files (Spotlight's index). Every .sh, .py or executable in the scripts folder becomes a launcher command; whatever it prints is copied. Add \"# @nabiz.title Name\" near the top for its title; \"# @nabiz.mode fullOutput\" shows all of the output in the launcher, \"compact\" only its last line."))
        }
        .onAppear { extensions.refreshIfNeeded(force: true) }
    }
}

/// Video downloads: quality, folder, and whether yt-dlp and ffmpeg are there.
struct DownloadSection: View {
    @AppStorage(Prefs.downloadQuality) private var quality = "best"
    @AppStorage(Prefs.downloadFolder) private var folder = ""
    private let downloader = Downloader.shared

    var body: some View {
        SettingsSection("extensions.downloads") {
            Picker(L("Video kalitesi", "Video quality"), selection: $quality) {
                Text(L("En iyi", "Best")).tag("best")
                Text(verbatim: "1080p").tag("1080")
                Text(verbatim: "720p").tag("720")
            }
            LabeledContent(L("Kayıt yeri", "Save to")) {
                HStack(spacing: Theme.Spacing.m) {
                    Text(verbatim: downloader.folder.lastPathComponent).foregroundStyle(Theme.textMuted)
                    Button(L("Değiştir…", "Change…")) {
                        let panel = NSOpenPanel()
                        panel.canChooseDirectories = true
                        panel.canChooseFiles = false
                        panel.directoryURL = downloader.folder
                        NSApp.activate()
                        if panel.runModal() == .OK, let url = panel.url { folder = url.path }
                    }
                }
            }
            LabeledContent("yt-dlp") {
                if downloader.ytdlp != nil {
                    Label(L("Kurulu", "Installed"), systemImage: "checkmark.circle.fill").foregroundStyle(Palette.green.mark)
                } else {
                    Button(downloader.installing ? L("Kuruluyor…", "Installing…") : L("Kur…", "Install…")) { downloader.install() }
                        .disabled(downloader.installing)
                }
            }
            LabeledContent("ffmpeg") {
                Text(downloader.ffmpeg != nil ? L("Kurulu: en iyi kalite ve MP3", "Installed: best quality and MP3")
                                              : L("Yok: en fazla 720p, ses M4A", "Missing: up to 720p, sound as M4A"))
                    .foregroundStyle(Theme.textMuted)
            }
        } header: {
            SectionTitle(L("Video indirme", "Video downloads"))
        } footer: {
            Footnote(L("Bir YouTube, X, Instagram, TikTok, Vimeo… bağlantısını başlatıcıya yapıştır ya da kopyalayıp Video indir aracına bas. yt-dlp ile indirilir. Yalnızca indirme hakkın olan içerik için kullan.",
                       "Paste a YouTube, X, Instagram, TikTok, Vimeo… link into the launcher, or copy it and tap the Download tool. yt-dlp does the downloading. Use it only for content you have the right to download."))
        }
    }
}

struct FocusPage: View {
    @AppStorage(Prefs.pomodoroWork) private var work = 25
    @AppStorage(Prefs.pomodoroShort) private var short = 5
    @AppStorage(Prefs.pomodoroLong) private var long = 15
    @AppStorage(Prefs.pomodoroLongEvery) private var every = 4
    @AppStorage(Prefs.pomodoroAuto) private var auto = true
    @AppStorage(Prefs.pomodoroFocus) private var withFocus = true
    @AppStorage(Prefs.focusHideOthers) private var hideOthers = false
    @AppStorage(Prefs.focusHideDesktop) private var hideDesktop = false
    @AppStorage(Prefs.focusBlocked) private var blocked = ""
    @AppStorage(Prefs.focusShortcutOn) private var shortcutOn = ""
    @AppStorage(Prefs.focusShortcutOff) private var shortcutOff = ""
    @AppStorage(Prefs.focusBlockSites) private var blockSites = false
    @AppStorage(Prefs.focusSites) private var sites = ""
    @State private var newSite = ""
    private let pomodoro = Pomodoro.shared

    private var siteList: [String] { SiteBlocker.shared.sites }

    /// "-" keeps an emptied list empty instead of going back to the defaults.
    private func setSites(_ list: [String]) { sites = list.isEmpty ? "-" : list.joined(separator: ",") }

    private func addSite() {
        guard let host = SiteBlocker.host(of: newSite)?.lowercased() else { return }
        let site = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        if !siteList.contains(site) { setSites(siteList + [site]) }
        newSite = ""
    }

    var body: some View {
        Form {
            Section {} header: { PageHeader(page: .focus) }
            SettingsSection("focus.pomodoro") {
                ValueStepper(L("Odak", "Focus"), L("\(work) dk", "\(work) min"), value: $work, in: 5...120, step: 5)
                ValueStepper(L("Kısa mola", "Short break"), L("\(short) dk", "\(short) min"), value: $short, in: 1...30)
                ValueStepper(L("Uzun mola", "Long break"), L("\(long) dk", "\(long) min"), value: $long, in: 5...60, step: 5)
                ValueStepper(L("Uzun mola sıklığı", "Long break every"), L("\(every) blokta bir", "\(every) blocks"), value: $every, in: 2...8)
                Toggle(L("Sıradaki blok kendiliğinden başlasın", "Start the next block by itself"), isOn: $auto)
                Toggle(L("Odak bloklarında odak modunu aç", "Turn on focus mode during focus blocks"), isOn: $withFocus)
                HStack {
                    Button(pomodoro.isActive ? (pomodoro.isRunning ? L("Duraklat", "Pause") : L("Devam et", "Resume")) : L("Başlat", "Start")) {
                        pomodoro.toggle()
                    }
                    if pomodoro.isActive { Button(L("Bitir", "Stop")) { pomodoro.stop() } }
                    Spacer()
                    Text(L("Bugün \(pomodoro.today.count) blok · \(pomodoro.today.minutes) dk", "Today \(pomodoro.today.count) blocks · \(pomodoro.today.minutes) min"))
                        .foregroundStyle(Theme.textMuted)
                }
            } header: {
                SectionTitle("Pomodoro")
            } footer: {
                Footnote(L("Kalan süre menü çubuğunda görünür; her geçişte ses ve bildirim gelir. Başlatıcıda \"pomodoro\" yaz ya da Araçlar'daki Pomodoro'ya bas.",
                           "The time left shows in the menu bar; each change plays a sound and posts a notification. Type \"pomodoro\" in the launcher, or tap Pomodoro in Tools."))
            }
            SettingsSection("focus.hide") {
                // Only apps on this Mac; the rest of the list waits in case they're installed later.
                ForEach(blockedList.filter { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) != nil }, id: \.self) { bundle in
                    HStack {
                        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) {
                            Image(nsImage: AppIndex.shared.icon(url.path)).resizable().frame(width: Theme.menuIcon, height: Theme.menuIcon)
                            Text(verbatim: FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: ""))
                        }
                        Spacer()
                        Button { setBlocked(blockedList.filter { $0 != bundle }) } label: { Image(systemName: "minus.circle") }
                            .buttonStyle(TextButtonStyle(color: Theme.textMuted))
                    }
                }
                HStack {
                    Button { addBlocked() } label: { Label(L("Uygulama ekle…", "Add an app…"), systemImage: "plus") }
                    Spacer()
                    Button(L("Varsayılanlar", "Defaults")) { blocked = "" }.disabled(blocked.isEmpty)
                }
                Toggle(L("Başlarken diğer uygulamaları da gizle", "Also hide other apps when it starts"), isOn: $hideOthers)
                Toggle(L("Masaüstü simgelerini gizle", "Hide desktop icons"), isOn: $hideDesktop)
            } header: {
                SectionTitle(L("Odak modunda gizlenenler", "Hidden during focus"))
            } footer: {
                Footnote(L("Bu uygulamalar odak boyunca arka planda bekler; öne gelirlerse yeniden gizlenir. Hiçbiri kapatılmaz, mesajların kaybolmaz. Varsayılan liste Slack, Discord, Telegram, WhatsApp, Mesajlar, Messenger, Teams ve Mail'dir; kurulu olanlar görünür.",
                           "These apps wait in the background during focus; if they come forward they're hidden again. Nothing is quit, no messages are lost. The default list is Slack, Discord, Telegram, WhatsApp, Messages, Messenger, Teams and Mail; the installed ones show."))
            }
            SettingsSection("focus.sites") {
                Toggle(L("Odak modunda siteleri engelle", "Block websites during focus"), isOn: $blockSites)
                ForEach(siteList, id: \.self) { site in
                    HStack {
                        Image(systemName: "globe").foregroundStyle(Theme.textMuted).frame(width: Theme.menuIcon)
                        Text(verbatim: site)
                        Spacer()
                        Button { setSites(siteList.filter { $0 != site }) } label: { Image(systemName: "minus.circle") }
                            .buttonStyle(TextButtonStyle(color: Theme.textMuted))
                    }
                }
                .disabled(!blockSites)
                HStack {
                    TextField(L("Site ekle", "Add a site"), text: $newSite, prompt: Text(verbatim: "news.ycombinator.com"))
                        .labelsHidden()
                        .onSubmit(addSite)
                    Button(L("Ekle", "Add"), action: addSite).disabled(SiteBlocker.host(of: newSite) == nil || newSite.isEmpty)
                    Button(L("Varsayılanlar", "Defaults")) { sites = "" }.disabled(sites.isEmpty)
                }
                .disabled(!blockSites)
            } header: {
                SectionTitle(L("Odak modunda engellenen siteler", "Websites blocked during focus"))
            } footer: {
                Footnote(L("Safari, Chrome, Arc, Brave, Edge ve Vivaldi'de eklenti gerekmeden çalışır: öndeki sekme bu sitelerden biriyse kısa bir \"Odaktasın\" sayfasına döner. macOS her tarayıcı için bir kez izin ister. Alt alan adları da engellenir (youtube.com → m.youtube.com).",
                           "Works in Safari, Chrome, Arc, Brave, Edge and Vivaldi with no extension: if the tab in front is one of these sites it turns into a short \"You're focusing\" page. macOS asks once per browser. Subdomains are blocked too (youtube.com → m.youtube.com)."))
            }
            SettingsSection("focus.macos") {
                TextField(L("Açarken çalışacak kestirme", "Shortcut to run when it starts"), text: $shortcutOn, prompt: Text(verbatim: "Odak Aç"))
                TextField(L("Kapatırken çalışacak kestirme", "Shortcut to run when it ends"), text: $shortcutOff, prompt: Text(verbatim: "Odak Kapat"))
            } header: {
                SectionTitle(L("macOS Odak (isteğe bağlı)", "macOS Focus (optional)"))
            } footer: {
                Footnote(L("macOS'un Rahatsız Etme / Odak modunu açmak için Kestirmeler'de \"Odak Ayarla\" eylemiyle iki kestirme yap ve adlarını buraya yaz.",
                           "To switch macOS Do Not Disturb / Focus too, make two shortcuts with the \"Set Focus\" action in Shortcuts and enter their names here."))
            }
        }
        .formStyle(.grouped)
    }

    private var blockedList: [String] {
        blocked.isEmpty ? FocusMode.defaultBlocked : blocked.split(separator: ",").map(String.init)
    }

    private func setBlocked(_ list: [String]) { blocked = list.joined(separator: ",") }

    private func addBlocked() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowsMultipleSelection = true
        NSApp.activate()
        guard panel.runModal() == .OK else { return }
        let bundles = panel.urls.compactMap { Bundle(url: $0)?.bundleIdentifier }
        setBlocked(Array(Set(blockedList + bundles)).sorted())
    }
}

struct QuicklinkRow: View {
    let link: Quicklink
    private let store = LauncherStore.shared

    var body: some View {
        HStack(spacing: Theme.Spacing.s) {
            TextField(L("Kısaltma", "Keyword"), text: binding(\.keyword)).frame(width: 64)
            TextField(L("Ad", "Name"), text: binding(\.name)).frame(width: 88)
            TextField("https://…{query}", text: binding(\.url))
            Button { store.remove(quicklink: link) } label: { Image(systemName: "minus.circle") }
                .buttonStyle(TextButtonStyle(color: Theme.textMuted))
                .help(L("Sil", "Delete"))
        }
        .labelsHidden()
        .textFieldStyle(.roundedBorder)
    }

    private func binding(_ path: WritableKeyPath<Quicklink, String>) -> Binding<String> {
        Binding(get: { link[keyPath: path] }, set: { value in
            var copy = link
            copy[keyPath: path] = value
            store.save(quicklink: copy)
        })
    }
}

struct ClipboardPage: View {
    @AppStorage(Prefs.clipboardEnabled) private var enabled = true
    @AppStorage(Prefs.clipboardHotkey) private var hotkey = true
    @AppStorage(Prefs.clipboardSave) private var save = true
    @AppStorage(Prefs.clipboardLimit) private var limit = 200
    @AppStorage(Prefs.clipboardDays) private var days = 30
    @AppStorage(Prefs.clipboardExcluded) private var excluded = ""
    @AppStorage(Prefs.autoPaste) private var autoPaste = true
    private let history = ClipboardHistory.shared

    var body: some View {
        Form {
            Section {} header: { PageHeader(page: .clipboard) }
            SettingsSection("clipboard.history") {
                Toggle(L("Pano geçmişini tut", "Keep clipboard history"), isOn: $enabled)
                Toggle(L("⌃⌥V ile aç", "Open with ⌃⌥V"), isOn: $hotkey).disabled(!enabled)
                Toggle(L("Yeniden başlatınca da hatırla", "Remember after a restart"), isOn: Binding(get: { save }, set: { on in
                    save = on
                    history.save()
                }))
                .disabled(!enabled)
                Picker(L("En fazla", "Keep up to"), selection: $limit) {
                    ForEach([50, 100, 200, 500, 1000], id: \.self) { Text(L("\($0) öğe", "\($0) items")).tag($0) }
                }
                .disabled(!enabled)
                Picker(L("Silinme süresi", "Forget after"), selection: $days) {
                    Text(L("1 gün", "1 day")).tag(1)
                    Text(L("7 gün", "7 days")).tag(7)
                    Text(L("30 gün", "30 days")).tag(30)
                    Text(L("90 gün", "90 days")).tag(90)
                    Text(L("Hiç", "Never")).tag(0)
                }
                .disabled(!enabled)
            } footer: {
                Footnote(L("Metin, bağlantı, renk kodu, dosya ve 3 MB'a kadar görseller tutulur; sabitlenenler hiç silinmez. Şifre yöneticilerinin gizli işaretlediği kopyalar ve aşağıdaki uygulamalardan kopyalananlar hiç kaydedilmez. Her şey yalnızca bu Mac'te kalır.",
                           "Text, links, colour codes, files and images up to 3 MB are kept; pinned items are never removed. Copies password managers mark as secret, and anything copied in the apps below, are never saved. Everything stays on this Mac."))
            }
            SettingsSection("clipboard.paste") {
                Toggle(L("↩ ile yapıştır", "Paste with ↩"), isOn: $autoPaste)
                AccessibilityRow()
            } header: {
                SectionTitle(L("Yapıştırma", "Pasting"))
            } footer: {
                Footnote(L("Seçtiğini, imlecin olduğu uygulamaya doğrudan yapıştırır. Bunun için macOS'in Erişilebilirlik izni gerekir; izin yoksa yalnızca kopyalanır.",
                           "Pastes what you pick straight into the app with the cursor. macOS needs Accessibility permission for this; without it, the item is only copied."))
            }
            SettingsSection("clipboard.excluded") {
                ForEach(customExcluded, id: \.self) { bundle in
                    HStack {
                        Text(verbatim: appName(bundle))
                        Spacer()
                        Button { setExcluded(customExcluded.filter { $0 != bundle }) } label: { Image(systemName: "minus.circle") }
                            .buttonStyle(TextButtonStyle(color: Theme.textMuted))
                    }
                }
                Button { addExcluded() } label: { Label(L("Uygulama ekle…", "Add an app…"), systemImage: "plus") }
            } header: {
                SectionTitle(L("Kaydedilmeyen uygulamalar", "Apps never recorded"))
            } footer: {
                Footnote(L("Her zaman hariç: 1Password, Bitwarden, LastPass, Dashlane, KeePassXC, Anahtar Zinciri ve Parolalar.",
                           "Always left out: 1Password, Bitwarden, LastPass, Dashlane, KeePassXC, Keychain Access and Passwords."))
            }
            SettingsSection("clipboard.clear") {
                Button(L("Geçmişi temizle (\(history.items.filter { !$0.pinned }.count))…", "Clear history (\(history.items.filter { !$0.pinned }.count))…"),
                       role: .destructive) { clear() }
                    .disabled(history.items.allSatisfy(\.pinned))
            }
            SelectionBarSection()
        }
        .formStyle(.grouped)
    }

    private var customExcluded: [String] { excluded.split(separator: ",").map(String.init) }

    private func setExcluded(_ list: [String]) { excluded = list.joined(separator: ",") }

    private func appName(_ bundle: String) -> String {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle)
            .map { FileManager.default.displayName(atPath: $0.path).replacingOccurrences(of: ".app", with: "") } ?? bundle
    }

    private func addExcluded() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowsMultipleSelection = true
        NSApp.activate()
        guard panel.runModal() == .OK else { return }
        let bundles = panel.urls.compactMap { Bundle(url: $0)?.bundleIdentifier }
        setExcluded(Array(Set(customExcluded + bundles)).sorted())
    }

    private func clear() {
        let alert = NSAlert()
        alert.messageText = L("Pano geçmişi temizlensin mi?", "Clear the clipboard history?")
        alert.informativeText = L("Sabitlenenler dışındaki her şey silinir. Bu geri alınamaz.", "Everything except pinned items is deleted. This can't be undone.")
        alert.addButton(withTitle: L("Temizle", "Clear"))
        alert.addButton(withTitle: L("Vazgeç", "Cancel"))
        alert.buttons.first?.hasDestructiveAction = true
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        history.clear()
    }
}

/// Whether macOS lets Nabız paste and move windows, with a button to ask. Checked every two seconds while shown.
struct AccessibilityRow: View {
    var body: some View {
        TimelineView(.periodic(from: .now, by: 2)) { _ in
            LabeledContent(L("Erişilebilirlik izni", "Accessibility permission")) {
                if Paster.isTrusted {
                    Label(L("Verildi", "Granted"), systemImage: "checkmark.circle.fill").foregroundStyle(Palette.green.mark)
                } else {
                    HStack(spacing: Theme.Spacing.m) {
                        Text(L("Gerekli", "Needed")).foregroundStyle(Theme.warning.mark)
                        Button(L("İzin ver…", "Allow…")) {
                            Paster.requestTrust()
                            Paster.openAccessibilitySettings()
                        }
                    }
                }
            }
        }
    }
}

struct SnippetsPage: View {
    private let store = LauncherStore.shared
    @AppStorage(Prefs.snippetExpand) private var expand = false
    @AppStorage(Prefs.snippetPrefix) private var prefix = ";"

    var body: some View {
        Form {
            Section {} header: { PageHeader(page: .snippets) }
            SettingsSection("snippets.list") {
                if store.snippets.isEmpty {
                    Text(L("Henüz parçacık yok.", "No snippets yet.")).foregroundStyle(Theme.textMuted)
                }
                ForEach(store.snippets) { SnippetRow(snippet: $0) }
                Button {
                    store.save(snippet: Snippet(keyword: "", name: L("Yeni parçacık", "New snippet"), text: ""))
                } label: { Label(L("Parçacık ekle", "Add a snippet"), systemImage: "plus") }
            } footer: {
                Footnote(L("Başlatıcıda kısaltmayı ya da adını yaz, ↩ ile yapıştır. Metinde {date} bugünün tarihi, {time} saat, {clipboard} panodaki metin, {selection} seçili metin olur; {cursor} imlecin duracağı yer. {argument Ad} yapıştırmadan önce sorulur. Örnek: imza, adres, IBAN açıklaması, sık yazdığın yanıtlar.",
                           "Type the keyword or name in the launcher and press ↩ to paste. In the text, {date} becomes today's date, {time} the time, {clipboard} what's on the clipboard and {selection} the selected text; {cursor} is where the cursor ends up. {argument Name} is asked for before pasting. Good for a signature, an address, replies you write often."))
            }
            SettingsSection("snippets.expand") {
                Toggle(L("Her uygulamada genişlet", "Expand in any app"), isOn: Binding(get: { expand }, set: { on in
                    expand = on
                    if on && !Paster.isTrusted { Paster.requestTrust() }
                }))
                TextField(L("Ön ek", "Prefix"), text: $prefix).frame(maxWidth: Theme.paletteWidth / 2)
                    .disabled(!expand)
                AccessibilityRow()
            } footer: {
                Footnote(L("Ön eki ve kısaltmayı yazınca (\(prefix)tarih) yerine parçacık gelir. Şifre alanlarında ve şifre yöneticilerinde çalışmaz. Erişilebilirlik izni gerekir.",
                           "Type the prefix and a keyword (\(prefix)tarih) and it turns into the snippet. Never in password fields or password managers. Needs Accessibility permission."))
            }
        }
        .formStyle(.grouped)
    }
}

struct SnippetRow: View {
    let snippet: Snippet
    private let store = LauncherStore.shared

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            HStack(spacing: Theme.Spacing.s) {
                TextField(L("Kısaltma", "Keyword"), text: binding(\.keyword)).frame(width: 90)
                TextField(L("Ad", "Name"), text: binding(\.name))
                Button { store.remove(snippet: snippet) } label: { Image(systemName: "minus.circle") }
                    .buttonStyle(TextButtonStyle(color: Theme.textMuted))
                    .help(L("Sil", "Delete"))
            }
            .labelsHidden()
            .textFieldStyle(.roundedBorder)
            TextEditor(text: binding(\.text))
                .font(Theme.body)
                .frame(minHeight: Theme.launcherRow * 2)
                .scrollContentBackground(.hidden)
                .padding(Theme.Spacing.xs)
                .background(Theme.field, in: RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous))
        }
        .padding(.vertical, Theme.Spacing.xs)
    }

    private func binding(_ path: WritableKeyPath<Snippet, String>) -> Binding<String> {
        Binding(get: { snippet[keyPath: path] }, set: { value in
            var copy = snippet
            copy[keyPath: path] = value
            store.save(snippet: copy)
        })
    }
}

struct WindowsPage: View {
    @AppStorage(Prefs.windowHotkeys) private var hotkeys = false
    @AppStorage(Prefs.windowGap) private var gap = 0

    var body: some View {
        Form {
            Section {} header: { PageHeader(page: .windows) }
            SettingsSection("windows.shortcuts") {
                Toggle(L("Pencere kısayolları", "Window shortcuts"), isOn: Binding(get: { hotkeys }, set: { on in
                    hotkeys = on
                    if on && !Paster.isTrusted { Paster.requestTrust() }
                }))
                AccessibilityRow()
            } footer: {
                Footnote(L("Öndeki pencereyi taşır ve boyutlandırır. Bunun için Erişilebilirlik izni gerekir. Kısayolları kapalı olsa da başlatıcıda \"sol yarı\", \"dörde böl\" yazarak kullanabilirsin.",
                           "Moves and resizes the front window. This needs Accessibility permission. With shortcuts off you can still type \"left half\" or \"quarters\" in the launcher."))
            }
            SettingsSection("windows.layouts") {
                Picker(L("Pencere arası boşluk", "Gap between windows"), selection: $gap) {
                    Text(L("Yok", "None")).tag(0)
                    ForEach([4, 8, 12, 16, 24], id: \.self) { Text(verbatim: "\($0) pt").tag($0) }
                }
                ForEach(WindowAction.allCases.filter { $0.tiles == nil }) { action in ActionRow(action: action) }
            } header: {
                SectionTitle(L("Yerleşimler", "Layouts"))
            } footer: {
                Footnote(L("Oklar birbirinin üstüne kurulur: sol yarıdayken ⌃⌥↑ sol üst çeyreğe alır; çeyrekte oklar yandaki çeyreğe geçirir. Aynı oka yeniden basınca genişlik ½, ⅔, ⅓ olur. ⌃⌥↩ tam ekrandaki pencereyi, ⌃⌥⌫ her pencereyi Nabız taşımadan önceki yerine döndürür.",
                           "The arrows build on each other: on the left half, ⌃⌥↑ takes the top left quarter, and on a quarter the arrows step to the one beside it. The same arrow again makes it ½, ⅔ or ⅓ wide. ⌃⌥↩ on a full-screen window, and ⌃⌥⌫ on any, put it back where it was before Nabız moved it."))
            }
            SettingsSection("windows.tile") {
                ForEach(WindowAction.allCases.filter { $0.tiles != nil }) { action in ActionRow(action: action) }
            } header: {
                SectionTitle(L("Birden çok pencere", "Several windows"))
            } footer: {
                Footnote(L("Öndeki pencerenin ekranındaki pencereleri önden arkaya dizer: öndeki pencere sola ya da sol üste gelir. Küçültülmüş ve gizli pencerelere dokunmaz.",
                           "Arranges the windows on the front window's screen, front to back: the window in front goes left or top left. Minimized and hidden windows stay as they are."))
            }
            CustomLayoutsSection()
        }
        .formStyle(.grouped)
    }

    private struct ActionRow: View {
        let action: WindowAction

        var body: some View {
            LabeledContent {
                Text(verbatim: action.shortcut ?? L("Başlatıcıdan", "From the launcher"))
                    .monospacedDigit().foregroundStyle(Theme.textMuted)
            } label: {
                Label(action.title, systemImage: action.symbol)
            }
        }
    }
}

/// The user's own window positions, and sets of them applied together.
struct CustomLayoutsSection: View {
    private let store = WindowLayouts.shared

    var body: some View {
        SettingsSection("windows.custom") {
            ForEach(store.layouts) { layout in
                WindowLayoutRow(layout: Binding(get: { store.layouts.first { $0.id == layout.id } ?? layout },
                                                set: { new in
                                                    if let index = store.layouts.firstIndex(where: { $0.id == layout.id }) { store.layouts[index] = new }
                                                }))
            }
            HStack {
                Menu {
                    Button(L("Boş yerleşim", "Blank layout")) { store.add(WindowLayout(name: L("Yeni yerleşim", "New layout"))) }
                    Divider()
                    ForEach(WindowLayout.presets) { preset in
                        Button(preset.name) {
                            var copy = preset
                            copy.id = UUID()
                            store.add(copy)
                        }
                    }
                } label: {
                    Label(L("Yerleşim ekle", "Add a layout"), systemImage: "plus")
                }
                .fixedSize()
                Spacer()
            }
        } header: {
            SectionTitle(L("Kendi yerleşimlerin", "Your own layouts"))
        } footer: {
            Footnote(L("Ekranın yüzdesiyle: sol ve üstten uzaklık, genişlik ve yükseklik. Bir uygulama seçersen o uygulamanın penceresi yerleşir (kapalıysa açılır). Aynı düzen adını verdiğin yerleşimler \"Düzen: ad\" komutuyla birlikte uygulanır. Hepsi başlatıcıda çıkar; ⌘K ile kısayol atayabilirsin.",
                       "As shares of the screen: distance from the left and top, width and height. Pick an app to place that app's window (it opens if needed). Layouts with the same set name run together as \"Set: name\". All of them show in the launcher; give one a shortcut with ⌘K."))
        }
    }
}

struct WindowLayoutRow: View {
    @Binding var layout: WindowLayout

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            HStack(spacing: Theme.Spacing.m) {
                LayoutPreview(layout: layout)
                TextField(L("Ad", "Name"), text: $layout.name).labelsHidden()
                Button(L("Dene", "Try")) { WindowLayouts.shared.apply(layout) }
                    .help(L("Öndeki pencereye (şu an bu pencere) ya da seçtiğin uygulamaya uygular.", "Applies it to the front window (this one right now) or to the app you picked."))
                Button { WindowLayouts.shared.remove(layout.id) } label: { Image(systemName: "minus.circle") }
                    .buttonStyle(TextButtonStyle(color: Theme.textMuted))
            }
            HStack(spacing: Theme.Spacing.m) {
                PercentField(L("Sol", "Left"), value: $layout.x)
                PercentField(L("Üst", "Top"), value: $layout.y)
                PercentField(L("Genişlik", "Width"), value: $layout.width, range: 5...100)
                PercentField(L("Yükseklik", "Height"), value: $layout.height, range: 5...100)
            }
            HStack(spacing: Theme.Spacing.m) {
                Menu(layout.appName ?? L("Öndeki pencere", "Front window")) {
                    Button(L("Öndeki pencere", "Front window")) { layout.app = nil }
                    Divider()
                    ForEach(runningApps, id: \.bundle) { app in Button(app.name) { layout.app = app.bundle } }
                    Divider()
                    Button(L("Başka uygulama…", "Other app…")) { pickApp() }
                }
                .fixedSize()
                TextField(L("Düzen adı (isteğe bağlı)", "Set name (optional)"), text: $layout.set)
                    .labelsHidden()
            }
        }
        .padding(.vertical, Theme.Spacing.xs)
    }

    private var runningApps: [(bundle: String, name: String)] {
        NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && $0.bundleIdentifier != Bundle.main.bundleIdentifier }
            .compactMap { app in app.bundleIdentifier.map { ($0, app.localizedName ?? $0) } }
            .sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
    }

    private func pickApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        NSApp.activate()
        guard panel.runModal() == .OK, let url = panel.url, let bundle = Bundle(url: url)?.bundleIdentifier else { return }
        layout.app = bundle
    }
}

/// "Left 0%" with a stepper, 5% at a time.
struct PercentField: View {
    let title: String
    @Binding var value: Int
    var range: ClosedRange<Int> = 0...95

    init(_ title: String, value: Binding<Int>, range: ClosedRange<Int> = 0...95) {
        self.title = title
        _value = value
        self.range = range
    }

    var body: some View {
        HStack(spacing: Theme.Spacing.xs) {
            Text(verbatim: title).foregroundStyle(Theme.textMuted)
            Stepper(value: $value, in: range, step: 5) {
                Text(verbatim: L("%\(value)", "\(value)%")).monospacedDigit()
            }
        }
        .fixedSize()
    }
}

/// The screen as a small rectangle with the window drawn in it.
struct LayoutPreview: View {
    let layout: WindowLayout

    var body: some View {
        let size = CGSize(width: 40, height: 26)
        let frame = layout.frame(in: CGRect(origin: .zero, size: size))
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 3).strokeBorder(Theme.textMuted.opacity(0.6), lineWidth: 1)
            RoundedRectangle(cornerRadius: 2).fill(Theme.accent)
                .frame(width: max(frame.width - 2, 2), height: max(frame.height - 2, 2))
                .offset(x: frame.minX + 1, y: size.height - frame.maxY + 1)
        }
        .frame(width: size.width, height: size.height)
    }
}

/// One global shortcut: on/off, and a button that records a new key combination.
struct HotKeyRow: View {
    let title: String
    let shortcut: HotKey.Shortcut
    @Binding var enabled: Bool
    @State private var recording = false
    @State private var label = ""
    @State private var monitor: Any?

    var body: some View {
        LabeledContent(title) {
            HStack(spacing: Theme.Spacing.m) {
                Button { recording ? stop() : start() } label: {
                    Text(verbatim: recording ? L("Tuşlara bas…", "Press keys…") : label)
                        .font(Theme.bodyStrong).monospacedDigit()
                        .foregroundStyle(recording ? Theme.accent : Theme.text)
                        .frame(minWidth: 96)
                }
                .disabled(!enabled)
                Toggle(title, isOn: $enabled).labelsHidden().toggleStyle(.switch).controlSize(.small)
            }
        }
        .onAppear { label = HotKey.label(shortcut) }
        .onDisappear { stop() }
    }

    private func start() {
        recording = true
        HotKey.suspend(true)
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let keyCode = Int(event.keyCode), flags = event.modifierFlags, characters = event.charactersIgnoringModifiers
            let done = MainActor.assumeIsolated { record(keyCode, flags, characters) }
            return done ? nil : event
        }
    }

    private func record(_ keyCode: Int, _ flags: NSEvent.ModifierFlags, _ characters: String?) -> Bool {
        if keyCode == 53 { stop(); return true }
        if keyCode == 51 && HotKey.modifiers(flags).carbon == 0 {
            HotKey.set(shortcut, nil)
            label = HotKey.label(shortcut)
            stop()
            return true
        }
        let modifiers = HotKey.modifiers(flags)
        // A plain letter would fire while typing anywhere; it needs ⌘, ⌃ or ⌥ (F-keys may stand alone).
        let isFunctionKey = (96...122).contains(keyCode)
        guard modifiers.carbon & (cmdKey | controlKey | optionKey) != 0 || isFunctionKey else {
            NSSound.beep()
            return true
        }
        let combo = HotKey.Combo(keyCode: keyCode, modifiers: modifiers.carbon,
                                 label: modifiers.symbols + HotKey.keyName(keyCode, characters))
        HotKey.set(shortcut, combo)
        label = combo.label
        stop()
        return true
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        recording = false
        HotKey.suspend(false)
    }
}
