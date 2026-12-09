// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import SwiftUI

/// "What can it do?": a short tour in four tabs (start, launcher, tools, shortcuts) with search across all of it.
/// Launcher examples open the launcher with that text, so trying something is one click.
@MainActor
enum HelpWindow {
    private static var window: NSWindow?

    static func show(_ tab: HelpTab = .start) {
        HelpState.shared.tab = tab
        HelpState.shared.query = ""
        if window == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: HelpView()))
            window.styleMask = [.titled, .closable, .resizable, .fullSizeContentView]
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.isMovableByWindowBackground = true
            window.isReleasedWhenClosed = false
            window.backgroundColor = .clear
            window.isOpaque = false
            window.minSize = NSSize(width: 600, height: 480)
            window.setContentSize(NSSize(width: 720, height: 640))
            window.center()
            self.window = window
        }
        window?.title = L("Nabız · Neler yapabilir?", "Nabız · What it can do")
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
}

enum HelpTab: String, CaseIterable, Identifiable {
    case start, launcher, tools, keys

    var id: String { rawValue }

    var title: String {
        switch self {
        case .start: L("Başlangıç", "Start")
        case .launcher: L("Başlatıcı", "Launcher")
        case .tools: L("Araçlar", "Tools")
        case .keys: L("Kısayollar", "Shortcuts")
        }
    }
}

@MainActor
@Observable
final class HelpState {
    static let shared = HelpState()
    var tab: HelpTab = .start
    var query = ""
}

/// One thing to learn: an example to try, a key combination, or a tool.
private struct HelpItem: Identifiable {
    var id: String { tab.rawValue + group + title + (example ?? "") + (keys ?? "") }
    let tab: HelpTab
    let group: String
    let title: String
    var detail = ""
    var keys: String?
    var example: String?
    var symbol: String?
    /// Other words it is found by ("hava" finds the weather tip).
    var words = ""
    /// Its shortcut is turned off in Settings: shown dimmed, never as if it worked.
    var off = false
    var open: (@MainActor () -> Void)?
}

struct HelpView: View {
    @AppStorage(Prefs.language) private var language = "system"
    @Bindable private var state = HelpState.shared
    @FocusState private var searching: Bool

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle().fill(Theme.hairline).frame(height: 1)
            ScrollView {
                Group {
                    if !state.query.trimmingCharacters(in: .whitespaces).isEmpty {
                        results
                    } else {
                        switch state.tab {
                        case .start: start
                        case .launcher: launcher
                        case .tools: tools
                        case .keys: keys
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(Theme.Spacing.xl)
            }
            .scrollIndicators(.never)
        }
        .ignoresSafeArea(edges: .top)
        .frame(minWidth: 600, minHeight: 480)
        .background(MenuMaterial().ignoresSafeArea())
        .appearanceRoot(opaqueFill: Theme.surface)
    }

    // MARK: Header

    /// The title sits in the title bar next to the window buttons; tabs and search under it. Content scrolls below,
    /// never behind them.
    private var header: some View {
        VStack(spacing: Theme.Spacing.m) {
            Text(L("Neler yapabilir?", "What Nabız can do")).font(Theme.bodyStrong).foregroundStyle(Theme.text)
                .frame(height: Theme.noteHeader - Theme.Spacing.s)
            HStack(spacing: Theme.Spacing.m) {
                Picker("", selection: $state.tab) {
                    ForEach(HelpTab.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                .disabled(!state.query.isEmpty)
                Spacer()
                HStack(spacing: Theme.Spacing.s) {
                    Image(systemName: "magnifyingglass").foregroundStyle(Theme.textMuted)
                    TextField(L("Ara: hesap, pano, kısayol…", "Search: maths, clipboard, keys…"), text: $state.query)
                        .textFieldStyle(.plain)
                        .focused($searching)
                        .onExitCommand { state.query = "" }
                    if !state.query.isEmpty {
                        Button { state.query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.textMuted) }
                            .buttonStyle(.plain)
                    }
                }
                .font(Theme.body)
                .padding(.horizontal, Theme.Spacing.s)
                .frame(width: 240, height: Theme.toolTile)
                .background(Theme.field, in: RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous))
                .background {
                    Button("") { searching = true }.keyboardShortcut("f", modifiers: .command).hidden()
                }
            }
            .padding(.horizontal, Theme.Spacing.xl)
        }
        .padding(.top, Theme.Spacing.xs)
        .padding(.bottom, Theme.Spacing.m)
    }

    // MARK: Tabs

    private var start: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xl) {
            Text(L("Nabız menü çubuğundan Mac'ini izler. Bir kısayol uzağında da bunlar var:",
                   "Nabız watches your Mac from the menu bar. One shortcut away, there's also:"))
                .font(Theme.body).foregroundStyle(Theme.textMuted)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: Theme.Spacing.m), GridItem(.flexible())], spacing: Theme.Spacing.m) {
                ForEach(Self.features) { FeatureCard(item: $0) }
            }
            section(L("Bilmekte fayda var", "Good to know")) {
                VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                    ForEach(Self.tips) { tip($0.symbol ?? "lightbulb", $0.title) }
                }
            }
        }
    }

    private var launcher: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xl) {
            section(L("Ön ekler", "Prefixes")) {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: Theme.Spacing.m), GridItem(.flexible())], alignment: .leading,
                          spacing: Theme.Spacing.s) {
                    prefix("=", L("yalnızca hesap; boşsa geçmiş", "maths only; empty shows history"))
                    prefix(">", L("yalnızca komutlar", "commands only"))
                    prefix("/", L("yalnızca dosyalar", "files only"))
                    prefix(":", L("emoji", "emoji"))
                    prefix("?", L("AI'a sor (Claude, Codex, Gemini, Apple)", "ask AI (Claude, Codex, Gemini, Apple)"))
                    prefix("g", L("Google'da ara (gh, yt, w…)", "search Google (gh, yt, w…)"))
                }
            }
            ForEach(groups(for: .launcher), id: \.self) { group in
                section(group) {
                    FlowLayout(spacing: Theme.Spacing.s) {
                        ForEach(items(.launcher, group)) { ExampleChip(item: $0) }
                    }
                }
            }
        }
    }

    private var tools: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xl) {
            ForEach(groups(for: .tools), id: \.self) { group in
                section(group) {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: Theme.Spacing.m), GridItem(.flexible())], alignment: .leading,
                              spacing: Theme.Spacing.m) {
                        ForEach(items(.tools, group)) { ToolCard(item: $0) }
                    }
                }
            }
        }
    }

    private var keys: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xl) {
            ForEach(groups(for: .keys), id: \.self) { group in
                section(group) {
                    VStack(spacing: Theme.Spacing.s) {
                        ForEach(items(.keys, group)) { KeyRow(item: $0) }
                    }
                }
            }
            Button(L("Kısayolları değiştir…", "Change shortcuts…")) { SettingsWindow.show(.shortcuts) }
        }
    }

    private var results: some View {
        let query = state.query.trimmingCharacters(in: .whitespaces)
        // Found in either language: "kayıt" finds Record in English too. Both lists are built in the same order.
        let here = Self.features + Self.tips + Self.all
        let other = Prefs.inLanguage(turkish: !Prefs.isTurkish) { Self.features + Self.tips + Self.all }
        let matches = { (item: HelpItem) in
            [item.title, item.detail, item.example ?? "", item.keys ?? "", item.group, item.words].contains { Fuzzy.contains(query, $0) }
        }
        let found = here.indices.filter { matches(here[$0]) || (other.count == here.count && matches(other[$0])) }.map { here[$0] }
        return VStack(alignment: .leading, spacing: Theme.Spacing.xl) {
            if found.isEmpty {
                VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                    Text(L("Burada bulunamadı. Başlatıcıda dene ya da AI'ya sor: ", "Nothing here. Try it in the launcher or ask the AI: ") + query)
                        .font(Theme.body).foregroundStyle(Theme.textMuted)
                    HStack(spacing: Theme.Spacing.m) {
                        Button(L("Başlatıcıda aç", "Open in the launcher")) { LauncherPanel.shared.show(text: query) }
                        Button(L("AI'ya sor", "Ask the AI")) {
                            LauncherPanel.shared.show(text: "? " + L("Nabız'da şunu nasıl yaparım: ", "How do I do this in Nabız: ") + query)
                        }
                    }
                }
            }
            ForEach(HelpTab.allCases) { tab in
                let here = found.filter { $0.tab == tab }
                if !here.isEmpty {
                    section(tab.title) {
                        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                            ForEach(here) { item in
                                if item.example != nil {
                                    ExampleChip(item: item)
                                } else if item.keys != nil && item.open == nil {
                                    KeyRow(item: item)
                                } else {
                                    ToolCard(item: item)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: Pieces

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            Text(verbatim: title).font(Theme.smallStrong).foregroundStyle(Theme.textMuted)
            content()
        }
    }

    private func tip(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.m) {
            Image(systemName: symbol).foregroundStyle(Theme.accent).frame(width: Theme.menuIcon)
            Text(verbatim: text).font(Theme.body).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func prefix(_ key: String, _ text: String) -> some View {
        HStack(spacing: Theme.Spacing.m) {
            Keycap(key)
            Text(verbatim: text).font(Theme.body).foregroundStyle(Theme.text)
        }
    }

    private func groups(for tab: HelpTab) -> [String] {
        var seen: [String] = []
        for item in Self.all where item.tab == tab && !seen.contains(item.group) { seen.append(item.group) }
        return seen
    }

    private func items(_ tab: HelpTab, _ group: String) -> [HelpItem] {
        Self.all.filter { $0.tab == tab && $0.group == group }
    }

    // MARK: Content

    /// A shortcut row that says when its switch is off.
    private static func shortcut(_ group: String, _ hotKey: HotKey.Shortcut, _ title: String) -> HelpItem {
        HelpItem(tab: .keys, group: group, title: title, keys: HotKey.label(hotKey), off: !HotKey.isOn(hotKey))
    }

    /// The start page's cards: what opens with a click, with its shortcut when that is on.
    private static var features: [HelpItem] {
        let group = L("Bir kısayol uzağında", "One shortcut away")
        func feature(_ symbol: String, _ title: String, _ hotKey: HotKey.Shortcut?, _ text: String, words: String = "",
                     open: @escaping @MainActor () -> Void) -> HelpItem {
            let keys = hotKey.flatMap { HotKey.isOn($0) ? HotKey.label($0) : nil } ?? ""
            return HelpItem(tab: .start, group: group, title: title, detail: text, keys: keys, symbol: symbol, words: words, open: open)
        }
        return [
            feature("square.grid.2x2", "Komuta", nil,
                    L("Günün tek pencerede: şirketler, notlar, yapılacaklar, takvim, sağlık, okuma ve AI sohbeti.",
                      "Your day in one window: companies, notes, to-dos, calendar, health, reading and the AI chat.")) { KomutaWindow.show() },
            feature("book.pages", L("Okuma", "Reading"), nil,
                    L("Günlük planla Kur'an, Tevrat ve İncil: kaldığın ayette açılır; işaretle, not al, AI'ya sor.",
                      "The Quran, the Tevrat and the İncil with a daily plan: opens where you left off; mark, note, ask the AI."),
                    words: "kuran bible quran") { KomutaWindow.show(.reading) },
            feature("sparkles", L("AI sohbet", "AI chat"), .aiChat,
                    L("Claude, Codex, Gemini, Grok ya da Apple'ın ücretsiz modeliyle sohbet; kendi aboneliklerinle.",
                      "Chat with Claude, Codex, Gemini, Grok or Apple's free model, on your own subscriptions.")) { AIChatWindow.show() },
            feature("magnifyingglass", L("Başlatıcı", "Launcher"), .launcher,
                    L("Uygulama aç, hesapla, para ve birim çevir, dosya ve emoji bul, komut çalıştır.",
                      "Open apps, calculate, convert money and units, find files and emoji, run commands.")) { LauncherPanel.shared.show() },
            feature("camera.viewfinder", L("Ekran görüntüsü", "Screenshot"), .screenshot,
                    L("Alan seç; ok, kutu, yazı, numara, bulanıklaştırma ve çerçeveyle düzenle.",
                      "Pick an area; mark it up with arrows, boxes, text, steps, blur and a frame.")) { Capture.run(.area) },
            feature("record.circle", L("Ekran kaydı", "Screen recording"), .record,
                    L("Ekranı, bir pencereyi ya da alanı kaydet; sonra kes, yakınlaştır, altyazı ekle.",
                      "Record the screen, a window or an area; then trim, zoom and add captions."), words: "video kayıt") { RecControl.toggle() },
            feature("doc.on.clipboard", L("Pano geçmişi", "Clipboard history"), .clipboard,
                    L("Kopyaladığın her şey burada: ara, sabitle, ↩ ile yapıştır.", "Everything you copied: search, pin, paste with ↩.")) {
                LauncherPanel.shared.show(.clipboard)
            },
            feature("note.text", L("Notlar", "Notes"), .note,
                    L("Komuta'da notlar ve yapılacaklar; kısayolla her uygulamanın üstünde de durur.",
                      "Notes and to-dos in Komuta; the shortcut floats them over any app.")) { NoteWindow.open() },
            feature("timer", "Pomodoro", nil,
                    L("Odak blokları ve molalar; odakta sohbet uygulamaları kendiliğinden gizlenir.",
                      "Focus blocks and breaks; chat apps hide themselves while you focus."), words: "odak focus") {
                LauncherPanel.shared.show(text: "pomodoro")
            },
            feature("menubar.rectangle", L("Panel", "Panel"), .panel,
                    L("İşlemci, bellek, AI limitleri, piyasalar, döviz ve araçlar.", "CPU, memory, AI limits, markets, rates and tools.")) {
                HotKey.togglePanel()
            },
        ]
    }

    private static var tips: [HelpItem] {
        let group = L("Bilmekte fayda var", "Good to know")
        func tip(_ symbol: String, _ text: String, words: String = "") -> HelpItem {
            HelpItem(tab: .start, group: group, title: text, symbol: symbol, words: words)
        }
        return [
            tip("command", L("Başlatıcıda bir satırı seçip ⌘K'ye bas: o satırla yapılabilecek her şey çıkar.",
                             "Select a row in the launcher and press ⌘K for everything you can do with it.")),
            tip("textformat", L("Panodaki metne ⌘K: BÜYÜK HARF, tek satır, JSON, Base64, QR kodu…",
                                "⌘K on copied text: UPPERCASE, one line, JSON, Base64, QR code…")),
            tip("doc.badge.gearshape", L("PDF ve görseller: Finder'da sağ tık → Hizmetler → Nabız ile düzenle, ya da kopyalayıp başlatıcıya \"pdf\" yaz. PDF'i düzenle (metni değiştir, yaz, vurgula, çiz, imzala, karart), birleştir, sayfaları sürükleyerek düzenle, küçült, sayfa ayır, taramayı aranabilir yap, filigran ve sayfa numarası ekle, şifre koy, JPEG/PNG/HEIC'e çevir, boyutlandır, \"500kb\" yazıp o boyutun altına indir, görselleri alt alta birleştir, yüzleri gizle, renklerini kopyala, konumu sil, arka planı kaldır.",
                                         "PDFs and pictures: right-click in Finder → Services → Edit with Nabız, or copy them and type \"pdf\" in the launcher. Edit a PDF (change its text, write, highlight, draw, sign, black out), merge, arrange pages by dragging, shrink, pick pages, make scans searchable, add a watermark or page numbers, lock, convert to JPEG/PNG/HEIC, resize, type \"500kb\" to get under that size, join pictures, hide faces, copy the colours, remove the location, cut out the background."),
                words: "pdf image görsel resim birleştir merge compress küçült exif heic yüz face renk color join"),
            tip("film", L("Videolar: Nabız ile düzenle → küçült, \"25mb\" yazıp o boyutun altına indir, \"0:10-0:45\" yazıp o kısmı kes, GIF yap, sesini ayır ya da kaldır. Her dosyada SHA-256 var; sitenin verdiği hash'i kopyalarsan dosyanın sağlam olup olmadığını söyler.",
                          "Videos: Edit with Nabız → make smaller, type \"25mb\" to get under that size, type \"0:10-0:45\" to keep that part, make a GIF, save or remove the sound. Every file has its SHA-256; copy the hash a site gives and it says whether the file matches."),
                words: "video gif mp4 mov küçült compress kırp trim kes cut ses sound audio hash sha256 checksum md5 doğrula verify"),
            tip("lock.shield", L("2FA kodu: başlatıcıya \"2fa\" ve sitenin kurulum anahtarını yaz (ya da otpauth:// bağlantısını yapıştır). QR kodundaysa görseli Nabız ile düzenle → QR kodunu oku. Anahtar saklanmaz.",
                                 "2FA code: type \"2fa\" and the site's setup key in the launcher (or paste its otpauth:// link). For a QR code, edit the picture with Nabız → Read the QR code. The key isn't kept."),
                words: "2fa otp totp authenticator doğrulama kodu iki adımlı qr"),
            tip("arrow.down.circle", L("Bir YouTube ya da Instagram bağlantısını başlatıcıya yapıştır: video ya da ses iner.",
                                       "Paste a YouTube or Instagram link into the launcher to save the video or its sound."), words: "indir download"),
            tip("questionmark.bubble", L("Başlatıcıda bir soru yaz ya da başına ? koy: AI cevaplar. \(HotKey.label(.ai)) seçili metni de alır.",
                                         "Type a question in the launcher, or start with ?: AI answers. \(HotKey.label(.ai)) takes the selected text too.")),
            tip("mic", L("Dikte: kısayola bas, konuş, yine bas; söylediklerin imlecin olduğu yere yazılır (Ayarlar → AI).",
                         "Dictation: press the shortcut, speak, press again; your words are typed at the cursor (Settings → AI)."), words: "ses voice"),
            tip("bubble.left.and.text.bubble.right", L("AI sohbetinde yazarken gönderdiğin mesaj sıraya girer; bir cevabın altındaki dal simgesi oradan yeni sohbet açar; uzun sohbeti ⋯ → Özetle ve sürdür ile hafiflet. Görsel ve PDF de ekleyebilirsin. Kısayolları Kısayollar sekmesinde.",
                                                       "In AI chat, what you send while it writes waits in a queue; the branch icon under an answer starts a new chat from there; lighten a long chat with ⋯ → Summarize and continue. Images and PDFs can be attached too. Its shortcuts are in the Shortcuts tab.")),
            tip("tray.full", L("AI sohbetinde modelin yanındaki Nabız düğmesi açıkken Claude ve Codex şirketlerine, notlarına, takvimine ve bu Mac'e salt okunur bakar; kapalıyken sıradan bir AI gibi cevap verir.",
                               "In the AI chat, with the Nabız button beside the model on, Claude and Codex read your companies, notes, calendar and this Mac (read-only); off, it answers like any AI.")),
            tip("cloud.sun", L("Hava durumu panelde: şehrini Ayarlar → Hava durumu'ndan seç, sıcaklığı menü çubuğuna da koy; başlatıcıda \"hava\" yaz.",
                               "Weather in the panel: pick your city in Settings → Weather, put the temperature in the menu bar too; type \"weather\" in the launcher.")),
            tip("quote.opening", L("Günün sözü: panelin en üstünde her gün bir söz; ünlülerden ve seçtiğin dinlerden (Ayarlar → Günün sözü).",
                                   "Quote of the day: a quote a day at the top of the panel, from famous people and the religions you pick (Settings → Quote of the Day).")),
            tip("book.pages", L("Kur'an'ı ya da Kutsal Kitap'ı indir, 30–365 günlük bir okuma planı başlat; panelde \"Bugünkü okuma\", başlatıcıda \"oku\". Komuta'da ayet numarasına tıkla ya da kelimeleri seç: renkle işaretle (⌘Y), altını çiz (⌘U), yer imi koy (⌘D), not al ya da AI'ya sor.",
                                "Download the Quran or the Bible and start a 30–365 day reading plan; \"Today's reading\" in the panel, \"read\" in the launcher. In Komuta, click a verse number or select words: highlight (⌘Y), underline (⌘U), bookmark (⌘D), add a note or ask the AI.")),
            tip("square.grid.3x3.fill", L("Alışkanlıklar: her gün yaptıklarına panelde tik at; GitHub'daki gibi yılın ızgarası Komuta → Sağlık'ta.",
                                          "Habits: tick what you did today in the panel; the year's grid, like GitHub's, is in Komuta → Health.")),
            tip("calendar", L("Takvimi aç: bugünkü toplantılar panelde, tek tıkla katıl. Komuta → Takvim'de \"yarın 15:00 kahve\" yazarak etkinlik ekle.",
                              "Turn on the calendar: today's meetings in the panel, one click to join. In Komuta → Calendar, type \"coffee tomorrow 3pm\" to add an event."),
                words: "toplantı meeting etkinlik event"),
            tip("hammer", L("Geliştirici temizliği: eski simülatörleri, derleme kopyalarını, node_modules'ları ve birleşmiş dalları bulur; silmeden önce yeniden bakar (Panel → Temizlik).",
                            "Developer clean-up finds old simulators, build copies, node_modules and merged branches, and checks again before it deletes (Panel → Clean-up)."),
                words: "xcode disk yer space"),
            tip("rectangle.split.2x1", L("Kendi pencere düzenlerini kur ve kısayol ver (Ayarlar → Pencereler).",
                                         "Make your own window layouts and give them shortcuts (Settings → Windows).")),
            tip("point.3.connected.trianglepath.dotted", L("Claude Code ya da Claude Desktop Nabız'ı kullanabilir (Ayarlar → MCP).",
                                                           "Claude Code or Claude Desktop can use Nabız (Settings → MCP).")),
            tip("cursorarrow.click.2", L("Menü çubuğundaki simgeye sağ tıkla: kısa bir menü açılır.", "Right-click the menu bar item for a short menu.")),
        ]
    }

    private static var all: [HelpItem] {
        func example(_ group: String, _ text: String, _ detail: String) -> HelpItem {
            HelpItem(tab: .launcher, group: group, title: text, detail: detail, example: text)
        }
        func key(_ group: String, _ keys: String, _ title: String) -> HelpItem {
            HelpItem(tab: .keys, group: group, title: title, keys: keys)
        }
        let maths = L("Hesap", "Maths"), money = L("Para ve kripto", "Money and crypto"), units = L("Birimler", "Units")
        let time = L("Saat ve tarih", "Time and dates"), commands = L("Komutlar", "Commands"), find = L("Arama", "Search")
        var list: [HelpItem] = [
            example(maths, "12*4", L("dört işlem", "arithmetic")), example(maths, "√2 * 3", L("kök", "roots")),
            example(maths, "sin 30", L("trigonometri (derece)", "trig (degrees)")), example(maths, "20% of 150", L("yüzde", "percent")),
            example(maths, "200 + %18", L("KDV ekle", "add tax")), example(maths, "5!", L("faktöriyel", "factorial")),
            example(maths, "17 mod 5", L("mod", "modulo")), example(maths, "255 hex", L("onaltılık", "hexadecimal")),
            example(money, "100 usd", L("TL ve diğer kurlar", "to your currencies")), example(money, "250 € tl", L("iki para", "two currencies")),
            example(money, "5 bin tl eur", L("Türkçe tutar", "Turkish amounts")), example(money, "0.5 btc", L("kripto", "crypto")),
            example(money, "1000 tl eth", L("TL'den kriptoya", "fiat to crypto")),
            example(units, "5 km mi", L("uzunluk", "length")), example(units, "120 km/h mph", L("hız", "speed")),
            example(units, "3 dönüm m2", L("alan", "area")), example(units, "2 gb mb", L("veri", "data")),
            example(units, "100 f c", L("sıcaklık", "temperature")), example(units, "2 l ml", L("hacim", "volume")),
            example(time, "tokyo", L("orada saat kaç", "time there")), example(time, "15:00 istanbul to new york", L("saat çevir", "convert a time")),
            example(time, "bugün + 3 hafta", L("tarih ekle", "add to a date")), example(time, "1.1.2027 ye kaç gün", L("kalan gün", "days left")),
            example(commands, "kilitle", L("ekranı kilitle", "lock the screen")), example(commands, "pomodoro", L("odak bloğu", "focus block")),
            example(commands, "sol yarı", L("pencere yerleşimi", "window layout")), example(commands, "25 dk", L("zamanlayıcı", "timer")),
            example(commands, "30 dk sonra uyut", L("uyku zamanlayıcı", "sleep timer")), example(commands, "ekran görüntüsü", L("ekran al", "screenshot")),
            example(commands, L("sunucuyu durdur", "stop server"), L("açık dev sunucusunu kapat", "stop a running dev server")),
            example(commands, L("menü çubuğu", "menu bar"), L("kalabalık simgeleri gizle", "hide crowded icons")),
            example(find, "g nabız", L("Google", "Google")), example(find, "gh swift", "GitHub"), example(find, "/rapor", L("dosya", "files")),
            example(find, ":ateş", "emoji"), example(find, "safari", L("uygulama", "app")),
            example("AI", L("? bu hata ne demek", "? what does this error mean"), L("soru sor", "ask a question")),
            example("AI", "?", L("seçili metni özetle, çevir, düzelt", "summarise, translate, fix selected text")),
        ]
        let everyday = L("Her gün", "Everyday"), more = L("Diğer araçlar", "More tools")
        list += ToolKind.allCases.map { kind in
            HelpItem(tab: .tools, group: ToolKind.everyday.contains(kind) ? everyday : more, title: kind.title, detail: kind.help, symbol: kind.symbol)
        }
        let anywhere = L("Her yerden", "Anywhere"), inLauncher = L("Başlatıcıda", "In the launcher"), inNotes = L("Notlarda", "In notes")
        let windows = L("Pencereler", "Windows"), shots = L("Ekran görüntüsü ve kayıt", "Screenshots and recording")
        let chat = L("AI sohbetinde", "In an AI chat")
        list += [
            shortcut(anywhere, .launcher, L("Başlatıcı", "Launcher")), shortcut(anywhere, .clipboard, L("Pano geçmişi", "Clipboard history")),
            shortcut(anywhere, .note, L("Notlar", "Notes")), shortcut(anywhere, .panel, L("Panel", "Panel")),
            shortcut(anywhere, .aiChat, L("AI sohbet penceresi", "AI chat window")),
            shortcut(anywhere, .ai, L("AI'a sor (seçili metinle)", "Ask AI (with the selected text)")),
            shortcut(anywhere, .dictation, L("Dikte", "Dictation")),
            shortcut(shots, .screenshot, L("Ekran görüntüsü (alan)", "Screenshot (area)")),
            shortcut(shots, .shotWindow, L("Ekran görüntüsü (pencere)", "Screenshot (window)")),
            shortcut(shots, .shotScreen, L("Ekran görüntüsü (tüm ekran)", "Screenshot (whole screen)")),
            shortcut(shots, .shotPrevious, L("Son alanı yeniden al", "The last area again")),
            shortcut(shots, .shotScroll, L("Kaydırarak uzun görüntü", "Scrolling capture")),
            shortcut(shots, .record, L("Ekran kaydını başlat ya da durdur", "Start or stop a screen recording")),
            key(chat, "⌘O", L("Sohbeti pencerede aç", "Open the chat in its window")),
            key(chat, "⌘R", L("Son cevabı yeniden yaz", "Write the last answer again")),
            key(chat, "⌘N", L("Yeni sohbet", "New chat")), key(chat, "esc", L("Cevabı durdur", "Stop the answer")),
            key(chat, "⌘F", L("Sohbette ara", "Find in the chat")), key(chat, "⌥⌘↑ ⌥⌘↓", L("Sorular arasında gez", "Move between questions")),
            key(chat, "⇧⌘C", L("Son cevabı kopyala", "Copy the last answer")), key(chat, "⇧⌘⌫", L("Sohbeti sil", "Delete the chat")),
            key(chat, "⌘1…9", L("Sohbetler arasında geç", "Switch chats")), key(chat, "⌘K", L("Sohbetlerde ara", "Search chats")),
            key(chat, "⌥⌘S", L("Yan sohbet aç", "Open a side chat")), key(chat, "⌥⌘U", L("Yapay zekâ limitleri", "AI limits")),
            key(chat, "⇧⌘'", L("Seçtiğin kısmı alıntıla", "Quote what you selected")), key(chat, "⇥", L("Gri öneriyi al", "Take the grey suggestion")),
            key(windows, "⌃⌥← → ↑ ↓", L("Pencereyi yarıya yerleştir; öbür ok çeyreğe indirir, aynı ok ½ → ⅔ → ⅓ yapar (Ayarlar → Pencereler)",
                                          "Snap the window to a half; the other arrow makes a quarter, the same one goes ½ → ⅔ → ⅓ (Settings → Windows)")),
            key(windows, "⌃⌥1 2 3 4", L("Çeyrekler: sol üst, sağ üst, sol alt, sağ alt", "Quarters: top left, top right, bottom left, bottom right")),
            key(windows, "⌃⌥↩", L("Ekranı kapla; yeniden basınca eski boyutu", "Maximize; press again for the size before")),
            key(windows, HotKey.label(.center), L("Pencereyi ortala", "Center the window")),
            key(windows, "⌃⌥⌫", L("Pencereyi eski yerine döndür", "Put the window back where it was")),
            key(windows, "⌃⌥⌘← →", L("Pencereyi öbür ekrana taşı", "Move the window to the other display")),
            key(anywhere, L("Caps Lock + tuş", "Caps Lock + key"), L("Hyper: ⌃⌥⇧⌘ ile basılmış olur, kendi kısayolların için (Ayarlar → Kısayollar)", "Hyper: as if pressed with ⌃⌥⇧⌘, for shortcuts of your own (Settings → Shortcuts)")),
            key(windows, "⌃⌥G", L("Bu ekrandaki bütün pencereleri diz", "Arrange every window on this screen")),
            key(anywhere, "🔅 🔆", L("Fare hangi harici ekrandaysa onun parlaklığı (Ayarlar → Kısayollar)", "The brightness of the external display under the pointer (Settings → Shortcuts)")),
            key(inLauncher, "↑ ↓", L("Seç", "Pick")), key(inLauncher, "↩", L("Çalıştır, aç ya da yapıştır", "Run, open or paste")),
            key(inLauncher, "⌘↩", L("İkinci eylem (kopyala, Finder'da göster…)", "Second action (copy, show in Finder…)")),
            key(inLauncher, "⌘K", L("Satırın tüm eylemleri", "Every action for the row")), key(inLauncher, "⇧⌘F", L("Favorilere ekle", "Add to favourites")),
            key(inLauncher, "⌘P", L("Pano öğesini sabitle", "Pin a clipboard item")), key(inLauncher, "⌘⌫", L("Pano öğesini sil", "Delete a clipboard item")),
            key(inLauncher, "⎋", L("Yazıyı sil, sonra kapat", "Clear the text, then close")),
            key(inNotes, "⌘N", L("Yeni not", "New note")), key(inNotes, "⌘P", L("Tüm notlar ve arama", "All notes and search")),
            key(inNotes, "⌘[ ⌘]", L("Önceki / sonraki not", "Previous / next note")), key(inNotes, "⌘L", L("Yapılacak kutusu ekle ya da işaretle", "Add or tick a checkbox")),
            key(inNotes, "⇧⌘L", L("Madde işareti", "Bullet")), key(inNotes, "⌘B ⌘I", L("Kalın, eğik", "Bold, italic")),
            key(inNotes, "⇧⌘C", L("Notu kopyala", "Copy the note")), key(inNotes, "⎋", L("Kapat", "Close")),
        ]
        // Window shortcuts go on and off together (Settings → Windows).
        let windowsOn = HotKey.isOn(.leftHalf)
        list = list.map { item in
            var item = item
            if item.group == windows { item.off = !windowsOn }
            return item
        }
        return list
    }
}

/// A key combination drawn as separate keys: ⌃ ⌥ Space.
struct Keycap: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        HStack(spacing: Theme.Spacing.xs / 2) {
            ForEach(Array(Self.split(text).enumerated()), id: \.offset) { _, key in
                Text(verbatim: key).font(Theme.smallStrong).monospacedDigit().foregroundStyle(Theme.text)
                    .padding(.horizontal, Theme.Spacing.xs + 1)
                    .frame(minWidth: Theme.menuRow - Theme.Spacing.xs, minHeight: Theme.menuRow - Theme.Spacing.xs)
                    .background(Theme.field, in: RoundedRectangle(cornerRadius: Theme.fieldRadius - 1, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: Theme.fieldRadius - 1, style: .continuous).strokeBorder(Theme.hairline))
            }
        }
    }

    /// "⌃⌥Space" → ⌃ ⌥ Space; "⌘[ ⌘]" → ⌘ [ ⌘ ].
    static func split(_ text: String) -> [String] {
        var keys: [String] = []
        for word in text.split(separator: " ") {
            var rest = ""
            for character in word {
                if "⌃⌥⇧⌘".contains(character) {
                    if !rest.isEmpty { keys.append(rest); rest = "" }
                    keys.append(String(character))
                } else {
                    rest.append(character)
                }
            }
            if !rest.isEmpty { keys.append(rest) }
        }
        return keys
    }
}

private struct FeatureCard: View {
    let item: HelpItem
    private var symbol: String { item.symbol ?? "sparkles" }
    private var title: String { item.title }
    private var keys: String { item.keys ?? "" }
    private var text: String { item.detail }
    @State private var hovering = false

    var body: some View {
        Button { item.open?() } label: {
            VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                HStack(spacing: Theme.Spacing.m) {
                    Image(systemName: symbol).font(Theme.title).foregroundStyle(.white)
                        .frame(width: Theme.settingsHeaderIcon - Theme.Spacing.s, height: Theme.settingsHeaderIcon - Theme.Spacing.s)
                        .background(Theme.accent, in: RoundedRectangle(cornerRadius: Theme.fieldRadius + 2, style: .continuous))
                    Text(verbatim: title).font(Theme.title).foregroundStyle(Theme.text)
                    Spacer(minLength: 0)
                    if !keys.isEmpty { Keycap(keys) }
                }
                Text(verbatim: text).font(Theme.body).foregroundStyle(Theme.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(L("Aç →", "Open →")).font(Theme.smallStrong).foregroundStyle(Theme.accent).opacity(hovering ? 1 : 0.7)
            }
            .padding(Theme.Spacing.l)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(hovering ? Theme.hover : Theme.track, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).strokeBorder(Theme.hairline))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

/// An example to try: click opens the launcher with it; hover shows what it gives.
private struct ExampleChip: View {
    let item: HelpItem
    @State private var hovering = false

    var body: some View {
        Button { LauncherPanel.shared.show(text: item.example ?? item.title) } label: {
            HStack(spacing: Theme.Spacing.s) {
                Text(verbatim: item.title).font(.system(.body, design: .monospaced).weight(.medium)).foregroundStyle(Theme.text)
                    .lineLimit(1).fixedSize()
                Text(verbatim: item.detail).font(Theme.small).foregroundStyle(Theme.textMuted).lineLimit(1)
            }
            .padding(.horizontal, Theme.Spacing.m)
            .frame(height: Theme.toolTile)
            .background(hovering ? Theme.hover : Theme.track, in: Capsule())
            .overlay(Capsule().strokeBorder(hovering ? Theme.accent.opacity(0.6) : Theme.hairline))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(Calculator.evaluate(item.example ?? "")?.text ?? L("Başlatıcıda dene", "Try it in the launcher"))
    }
}

private struct ToolCard: View {
    let item: HelpItem
    @State private var hovering = false

    var body: some View {
        if let open = item.open {
            Button { open() } label: { card.background(hovering ? Theme.hover : Theme.track, in: shape) }
                .buttonStyle(.plain)
                .onHover { hovering = $0 }
        } else {
            card.background(Theme.track, in: shape)
        }
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: Theme.radius, style: .continuous) }

    private var card: some View {
        HStack(alignment: .top, spacing: Theme.Spacing.m) {
            Image(systemName: item.symbol ?? "wrench").font(Theme.body).foregroundStyle(.white)
                .frame(width: Theme.settingsIcon + 4, height: Theme.settingsIcon + 4)
                .background(Theme.accent, in: RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous))
            VStack(alignment: .leading, spacing: Theme.Spacing.xs / 2) {
                Text(verbatim: item.title).font(Theme.bodyStrong).foregroundStyle(Theme.text)
                    .fixedSize(horizontal: false, vertical: true)
                if !item.detail.isEmpty {
                    Text(verbatim: item.detail).font(Theme.small).foregroundStyle(Theme.textMuted).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
            if let keys = item.keys, !keys.isEmpty { Keycap(keys) }
        }
        .padding(Theme.Spacing.m)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .contentShape(Rectangle())
    }
}

private struct KeyRow: View {
    let item: HelpItem

    var body: some View {
        HStack(spacing: Theme.Spacing.l) {
            Keycap(item.keys ?? "").frame(width: 150, alignment: .leading).opacity(item.off ? 0.4 : 1)
            Text(verbatim: item.title).font(Theme.body).foregroundStyle(item.off ? Theme.textMuted : Theme.text)
            Spacer(minLength: 0)
            if item.off {
                Text(L("kapalı", "off")).font(Theme.small).foregroundStyle(Theme.textMuted)
                    .help(L("Ayarlar → Kısayollar'dan açılır", "Turn it on in Settings → Shortcuts"))
            }
        }
    }
}

/// Lays children left to right and wraps them onto new lines.
struct FlowLayout: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > width {
                y += rowHeight + spacing
                x = 0
                rowHeight = 0
            }
            x += size.width + spacing
            widest = max(widest, x - spacing)
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: min(widest, width), height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                y += rowHeight + spacing
                x = bounds.minX
                rowHeight = 0
            }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
