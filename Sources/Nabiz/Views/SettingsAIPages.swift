// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import Observation
import ServiceManagement
import Carbon.HIToolbox
import SwiftUI

struct AIPage: View {
    @AppStorage(Prefs.aiAsk) private var ask = true
    @AppStorage(Prefs.aiEngine) private var engine = AIEngine.auto.rawValue
    @State private var efforts: [String: String] = [:]
    @AppStorage(Prefs.aiHotkey) private var hotkey = true
    @AppStorage(Prefs.dictationHotkey) private var dictationHotkey = false
    @State private var models: [String: String] = [:]
    private let engines = AIEngines.shared

    var body: some View {
        Form {
            Section {} header: { PageHeader(page: .ai) }
            SettingsSection("ai.ask") {
                Toggle(L("Launcher'da AI'a sor", "Ask AI in the launcher"), isOn: $ask)
                Picker(L("Kim cevaplasın", "Who answers"), selection: $engine) {
                    ForEach(AIEngine.allCases) { option in
                        Text(verbatim: label(option)).tag(option.rawValue)
                    }
                }
                .disabled(!ask)
                if let current = engines.resolve(AIEngine(rawValue: engine) ?? .auto) {
                    let options = engines.models(for: current)
                    if options.count > 1 {
                        Picker(L("\(current.title) modeli", "\(current.title) model"), selection: modelBinding(current)) {
                            ForEach(options) { Text(verbatim: $0.title).tag($0.id) }
                        }
                        .disabled(!ask)
                    }
                    let levels = engines.efforts(for: current, model: current.chosenModel)
                    if !levels.isEmpty {
                        Picker(L("Düşünme", "Thinking"), selection: effortBinding(current)) {
                            if !levels.contains(where: \.recommended) { Text(L("Otomatik", "Auto")).tag("") }
                            ForEach(levels) { level in
                                Text(verbatim: level.title + (level.recommended ? L(" (önerilen)", " (recommended)") : "")
                                     + (level.warning.map { " · \($0)" } ?? "")).tag(level.id)
                            }
                        }
                        .disabled(!ask)
                    }
                }
                HotKeyRow(title: L("Hızlı soru", "Quick question"), shortcut: .ai, enabled: $hotkey)
                    .disabled(!ask)
            } header: {
                SectionTitle(L("AI'a sor", "Ask AI"))
            } footer: {
                Footnote(L("Launcher'da ? yaz ya da \(HotKey.label(.ai)) tuşla ve sor; seçili ya da kopyalanan metni özetle, çevir, düzelt. Claude, Codex ve Gemini bu Mac'te kurulu CLI'leri üzerinden, kendi aboneliğinle cevaplar; metin o şirkete gider. Cihaz içi model ücretsizdir ve metin bu Mac'ten çıkmaz. Daha uzun düşünme daha iyi ama daha yavaş cevaplar ve limitini daha hızlı harcar.",
                           "Type ? in the launcher or press \(HotKey.label(.ai)) and ask; summarise, translate or fix selected or copied text. Claude, Codex and Gemini answer through their CLIs on this Mac, with your own subscription; the text goes to that company. The on-device model is free and the text never leaves this Mac. Longer thinking answers better but slower and uses your limit faster."))
            }
            .onAppear { engines.refreshIfNeeded() }
            AICommandsSection()
        }
        .formStyle(.grouped)
    }

    private func effortBinding(_ engine: AIEngine) -> Binding<String> {
        Binding(get: { efforts[engine.rawValue] ?? engines.effectiveEffort(for: engine, model: engine.chosenModel) }, set: { level in
            engine.setChosenEffort(level)
            efforts[engine.rawValue] = level
        })
    }

    private func modelBinding(_ engine: AIEngine) -> Binding<String> {
        Binding(get: { models[engine.rawValue] ?? engine.chosenModel }, set: { model in
            engine.setChosenModel(model)
            models[engine.rawValue] = model
        })
    }

    private func label(_ option: AIEngine) -> String {
        if option == .auto {
            return engines.resolved.map { "\(option.title) (\($0.title))" } ?? option.title
        }
        guard engines.searched || option == .onDevice, let problem = engines.problem(option) else { return option.title }
        return "\(option.title) — \(problem)"
    }
}

struct AIChatPage: View {
    @AppStorage(Prefs.aiHistory) private var history = true
    @AppStorage(Prefs.aiChatHotkey) private var chatHotkey = true
    @AppStorage(Prefs.aiClaudeSessions) private var claudeSessions = true
    @AppStorage(Prefs.aiAutoArchiveDays) private var autoArchiveDays = 7
    @AppStorage(Prefs.aiNotify) private var notify = true
    @AppStorage(Prefs.aiSuggest) private var suggest = true
    @AppStorage(Prefs.aiInstructions) private var instructions = ""
    @AppStorage(Prefs.aiReadsMac) private var readsMac = false
    @State private var confirmClear = false
    private let chats = AIChatStore.shared

    var body: some View {
        Form {
            Section {} header: { PageHeader(page: .aiChat) }
            SettingsSection("aiChat.open") {
                HStack {
                    Button { AIChatWindow.show() } label: { Label(L("Sohbet penceresini aç", "Open the chat window"), systemImage: "sparkles") }
                        .buttonStyle(.borderedProminent)
                    Spacer()
                }
                HotKeyRow(title: L("Sohbet penceresi", "Chat window"), shortcut: .aiChat, enabled: $chatHotkey)
            } header: {
                SectionTitle(L("Sohbet", "Chat"))
            } footer: {
                Footnote(L("Panelde AI → Sohbet, araçlarda \"AI sohbet\", menü çubuğu simgesine sağ tık ya da başlatıcıda \"sohbet\" ile de açılır.",
                           "Also from the panel (AI → Chat), the \"AI chat\" tool, a right-click on the menu bar item, or \"chat\" in the launcher."))
            }
            SettingsSection("aiChat.answers") {
                Toggle(L("Cevap gelince bildir", "Notify when an answer arrives"), isOn: $notify)
                Toggle(L("Claude sohbeti kendisi hatırlasın", "Let Claude remember the chat itself"), isOn: $claudeSessions)
                Toggle(L("Sonraki mesajı öner (⇥ ile al)", "Suggest the next message (⇥ to take it)"), isOn: $suggest)
                    .disabled(OnDeviceAI.problem != nil)
                    .help(OnDeviceAI.problem ?? L("Apple'ın cihaz içi modeli yazar; ücretsiz, metin bu Mac'ten çıkmaz.",
                                                   "Apple's on-device model writes it; free, and the text stays on this Mac."))
            } header: {
                SectionTitle(L("Cevaplar", "Answers"))
            } footer: {
                Footnote(L("Bildirim yalnızca başka bir uygulamadayken ya da başka bir sohbete bakarken gelir; tıklayınca sohbet açılır. Claude sohbeti hatırlarsa her mesajda yalnızca yeni mesaj gider: daha hızlı ve limitten daha az yer. Bunun için Claude, sohbetin bir kopyasını kendi klasöründe (~/.claude) tutar; kapatırsan her mesajda tüm sohbet yeniden gönderilir.",
                           "The notification comes only while you're in another app or another chat; clicking it opens the chat. When Claude remembers the chat, only your new message goes out each time: faster, and lighter on your limit. For that Claude keeps a copy of the chat in its own folder (~/.claude); turn it off to send the whole chat every time."))
            }
            SettingsSection("aiChat.mac") {
                Toggle(L("AI, Nabız'daki bilgilerimi ve bu Mac'i okuyabilsin", "Let the AI read my Nabız data and this Mac"), isOn: $readsMac)
            } header: {
                SectionTitle(L("Nabız ve bu Mac", "Nabız and this Mac"))
            } footer: {
                Footnote(L("Claude ve Codex, sorunca Nabız'daki her şeye bakabilir: şirketler ve ürünler (işler, kişiler, unvan, vergi ve banka bilgileri, kararlar, defterler, belgeler), notlar, yapılacaklar, takvim, alışkanlıklar, okuma, eski sohbetler, haftalık rapor, kısaltmalar, pano geçmişi, ekran görüntüleri, odak ve zamanlayıcılar, hava, pozisyonlar, ayarlar; bu Mac'in durumu, sağlığı ve geçmişi, AI limitleri, projeler, sunucular, portlar, piyasalar ve kurlar. Yalnızca okur; hiçbir şeyi açamaz, değiştiremez, çalıştıramaz. Şifre ya da anahtar gibi görünen şeyleri görmez. Bu açıkken Codex web'de arama yapmaz. Baktıkları şey sohbetle birlikte AI'a gider. Mesaj kutusunda modelin yanındaki «Nabız» düğmesiyle de açılıp kapanır.",
                           "When you ask, Claude and Codex can look at everything in Nabız: companies and products (work, people, legal, tax and bank details, decisions, notebooks, documents), notes, to-dos, the calendar, habits, reading, past chats, the weekly report, snippets, the clipboard history, screenshots, focus and timers, the weather, positions and settings; and this Mac's state, health and history, AI limits, projects, servers, ports, markets and rates. They only read; they can't open, change or run anything. What looks like a password or key stays out. While it's on, Codex doesn't search the web. What they look at goes to the AI with the chat. The “Nabız” button beside the model in the message box turns it on and off too."))
            }
            SettingsSection("aiChat.instructions") {
                TextEditor(text: $instructions)
                    .font(Theme.body)
                    .frame(minHeight: Theme.launcherRow * 3)
                    .scrollContentBackground(.hidden)
                    .padding(Theme.Spacing.xs)
                    .background(Theme.field, in: RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous))
            } header: {
                SectionTitle(L("Hakkında ve nasıl cevap versin", "About you and how to answer"))
            } footer: {
                Footnote(L("Her sohbette AI'a söylenir; örneğin \"Mac'te Swift yazıyorum, kısa cevap ver\". Bir klasörün kendi talimatları da olabilir: sohbet penceresinde klasörün menüsü → Talimatlar.",
                           "Told to the AI in every chat, for example \"I write Swift on a Mac, keep answers short\". A folder can have its own too: in the chat window, the folder's menu → Instructions."))
            }
            SettingsSection("aiChat.history") {
                Toggle(L("Sohbetleri sakla", "Keep chats"), isOn: Binding(get: { history }, set: { on in
                    history = on
                    if !on { chats.deleteAll() }
                }))
                Picker(L("Kullanılmayanı arşivle", "Archive unused chats"), selection: Binding(get: { autoArchiveDays }, set: { days in
                    autoArchiveDays = days
                    chats.archiveUnused()
                })) {
                    Text(L("Hiçbir zaman", "Never")).tag(0)
                    ForEach([7, 14, 30, 90], id: \.self) { days in
                        Text(L("\(days) gün sonra", "After \(days) days")).tag(days)
                    }
                }
                .disabled(!history)
                LabeledContent(L("Bugün kullanılan", "Used today")) {
                    Text(verbatim: chats.spentToday.line).monospacedDigit()
                }
                .help(L("Bugünkü tüm cevapların tokenları; tutar API fiyatıyla, aboneliğinden düşer, ayrıca ödenmez.",
                        "Tokens of all of today's answers; the amount is at API prices, it comes out of your plan, not billed."))
                HStack {
                    Text(L("\(chats.conversations.filter { !$0.messages.isEmpty }.count) sohbet", "\(chats.conversations.filter { !$0.messages.isEmpty }.count) chats"))
                        .foregroundStyle(Theme.textMuted)
                    Spacer()
                    Button(L("Tümünü sil…", "Delete all…"), role: .destructive) { confirmClear = true }
                        .disabled(chats.conversations.isEmpty)
                }
            } footer: {
                Footnote(L("Sohbetler bu Mac'te, pano geçmişiyle aynı anahtarla şifreli tutulur. Kapatırsan hepsi silinir. O kadar gün yazılmayan sohbet, hangi AI'la olursa olsun Arşiv'e geçer; sabitlenenler, klasördekiler ve okunmamış cevabı olanlar kalır. Arşivdeki bir sohbete yazınca listeye geri döner.",
                           "Chats are kept on this Mac, encrypted with the same key as the clipboard history. Turning this off deletes them. A chat no one has written in for that many days moves to the Archive, whichever AI it's with; pinned ones, foldered ones and ones with an unread answer stay. Writing in an archived chat brings it back."))
            }
            .onAppear { chats.loadIfNeeded() }
            .confirmationDialog(L("Tüm sohbetler silinsin mi?", "Delete all chats?"), isPresented: $confirmClear) {
                Button(L("Tümünü sil", "Delete all"), role: .destructive) { chats.deleteAll() }
            } message: {
                Text(L("Bu geri alınamaz.", "This can't be undone."))
            }
        }
        .formStyle(.grouped)
    }
}

struct DictationPage: View {
    @AppStorage(Prefs.dictationHotkey) private var dictationHotkey = false
    @AppStorage(Prefs.dictationLanguage) private var dictationLanguage = "system"

    var body: some View {
        Form {
            Section {} header: { PageHeader(page: .dictation) }
            SettingsSection("dictation.main") {
                HotKeyRow(title: L("Dikte", "Dictation"), shortcut: .dictation, enabled: $dictationHotkey)
                Picker(L("Dikte dili", "Dictation language"), selection: $dictationLanguage) {
                    Text(L("Uygulama dili", "App language")).tag("system")
                    Text(verbatim: "Türkçe").tag("tr")
                    Text(verbatim: "English").tag("en")
                }
            } header: {
                SectionTitle(L("Dikte", "Dictation"))
            } footer: {
                Footnote(L("Kısayola bas, konuş, yine bas: söylediklerin imlecin olduğu yere yazılır. macOS dili biliyorsa ses bu Mac'ten çıkmaz. Menü çubuğu simgesine sağ tıklayıp \"Dikte et\" de diyebilirsin.",
                           "Press the shortcut, speak, press it again: your words are typed where the cursor is. When macOS knows the language the audio never leaves this Mac. Or right-click the menu bar item → \"Dictate\"."))
            }
        }
        .formStyle(.grouped)
    }
}

struct AILimitsPage: View {
    @AppStorage("ai.claude") private var claude = false
    @AppStorage("ai.codex") private var codex = false
    @AppStorage("ai.gemini") private var gemini = false
    @AppStorage("ai.grok") private var grok = false
    @AppStorage(Prefs.aiRemaining) private var remaining = true
    @AppStorage(Prefs.aiBarAccount) private var barAccount = AIFeatured.tightest
    @AppStorage(Prefs.claudeUsage) private var claudeUsage = true
    @State private var statuslineCopied = false
    @State private var adding: AIProvider?
    @State private var newNickname = ""
    @State private var folderMessage = ""
    private let store = AILimitsStore.shared

    var body: some View {
        Form {
            Section {} header: { PageHeader(page: .aiLimits) }
            SettingsSection("aiLimits.providers") {
                ForEach(AIProvider.allCases) { provider in
                    Toggle(isOn: binding(provider)) {
                        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                            Text(verbatim: provider.name)
                            Text(verbatim: "\(provider.source) → \(provider.server)").font(Theme.small).foregroundStyle(Theme.textMuted)
                        }
                    }
                }
            } footer: {
                Footnote(L("Nabız, resmi CLI'lerin bu Mac'te zaten tuttuğu oturumu okur ve yalnızca o sağlayıcının kendi sunucusuna sorar. Oturum bilgisi saklanmaz ve başka bir yere gönderilmez; süresi dolan Gemini ve Grok oturumları CLI'nin yaptığı gibi yenilenir. macOS ilk okumada izin isteyebilir.",
                       "Nabız reads the sign-in the official CLIs already keep on this Mac and asks only that provider's own server. The sign-in is never stored or sent anywhere else; an expired Gemini or Grok sign-in is renewed the way the CLI does. macOS may ask for permission the first time."))
            }
            SettingsSection("aiLimits.accounts") {
                ForEach(store.accounts) { AIAccountRow(account: $0) }
                HStack(spacing: Theme.Spacing.m) {
                    Menu(L("Hesap ekle", "Add an account")) {
                        ForEach(AIProvider.allCases) { provider in
                            Button(provider.name) {
                                newNickname = ""
                                adding = provider
                            }
                        }
                    }
                    .fixedSize()
                    Button(L("Klasör ekle…", "Add a folder…")) { pickFolder() }
                    if !folderMessage.isEmpty {
                        Text(verbatim: folderMessage).font(Theme.small).foregroundStyle(Theme.textMuted)
                    }
                }
            } header: {
                SectionTitle(L("Hesaplar", "Accounts"))
            } footer: {
                Footnote(L("Aynı sağlayıcıdan ikinci bir hesap için Hesap ekle'yi seç, takma ad ver ve açılan Terminal'de o hesapla giriş yap; varsayılan oturumun olduğu gibi kalır. Nabız ~/.claude-*, ~/.codex-*, ~/.gemini-* ve ~/.grok-* klasörlerindeki oturumları kendisi bulur, iki yerde açık aynı hesabı bir kez gösterir. Takma ad yoksa panelde e-posta görünür.",
                           "For a second account of the same provider, choose Add an account, give it a nickname and sign in with that account in the Terminal that opens; your default sign-in stays as it is. Nabız finds the sign-ins in ~/.claude-*, ~/.codex-*, ~/.gemini-* and ~/.grok-* folders by itself and shows an account signed in twice only once. Without a nickname the panel shows the e-mail."))
            }
            .alert(L("\(adding?.shortName ?? "") hesabı ekle", "Add a \(adding?.shortName ?? "") account"), isPresented: addingShown) {
                TextField(L("Takma ad (ör. İş)", "Nickname (e.g. Work)"), text: $newNickname)
                Button(L("Terminal'de giriş yap", "Sign in in Terminal")) {
                    if let adding { store.addAccount(adding, nickname: newNickname) }
                }
                Button(L("Vazgeç", "Cancel"), role: .cancel) {}
            } message: {
                Text(L("Terminal açılır, giriş tarayıcıda yapılır. Bitince hesap burada ve panelde görünür.",
                       "Terminal opens and you sign in in the browser. Then the account shows up here and in the panel."))
            }
            SettingsSection("aiLimits.display") {
                Picker(L("Göster", "Show"), selection: $remaining) {
                    Text(L("Kalan", "What's left")).tag(true)
                    Text(L("Kullanılan", "What's used")).tag(false)
                }
                .pickerStyle(.segmented)
                Picker(L("Menü çubuğunda", "Menu bar shows"), selection: $barAccount) {
                    Text(L("En sıkı limit", "Tightest limit")).tag(AIFeatured.tightest)
                    ForEach(store.accounts.filter(store.isShown)) { account in
                        let nick = store.nickname(account)
                        Text(verbatim: "\(account.provider.shortName) · \(nick.isEmpty ? store.details(account) : nick)")
                            .tag(account.id)
                    }
                }
            } footer: {
                Footnote(L("Örnek: haftalık limitin %94'ü kullanıldıysa \"%6 kaldı\" ya da \"%94\" yazar. Çubuk da aynısını gösterir; kalanı seçersen harcadıkça kısalır.",
                           "Example: with 94% of the weekly limit used it reads \"6% left\" or \"94%\". The bar shows the same; with what's left it shrinks as you use it."))
            }
            SettingsSection("aiLimits.claudeCode") {
                Toggle(L("Claude Code kullanımı", "Claude Code usage"), isOn: $claudeUsage)
            } footer: {
                Footnote(L("Claude Code bölümünde bugün ve son 7 günde kaç token kullandığını ve bunun Claude API liste fiyatıyla ne tutacağını gösterir; oturumların ve limit pencerelerinin ipuçlarında da görünür. Claude Code'un bu Mac'teki konuşma kayıtlarından yalnızca token sayıları okunur, hiçbir şey gönderilmez. Aboneliğin bunu ayrıca ödemez; ne kadarlık kullanım aldığını gösterir.",
                           "Shows in the Claude Code section how many tokens you used today and in the last 7 days, and what that would cost at Claude API list prices; sessions and limit windows show it in their tooltips too. Only token counts are read from Claude Code's transcripts on this Mac, and nothing is sent. Your subscription doesn't pay this on top; it shows how much use you get."))
            }
            SettingsSection("aiLimits.statusline") {
                LabeledContent(L("Claude Code durum satırı", "Claude Code status line")) {
                    Button(statuslineCopied ? L("Kopyalandı", "Copied") : L("Ayarı kopyala", "Copy setup")) {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(Statusline.setupJSON, forType: .string)
                        statuslineCopied = true
                        Task {
                            try? await Task.sleep(for: .seconds(1.5))
                            statuslineCopied = false
                        }
                    }
                }
            } footer: {
                Footnote(L("Claude Code'un altında bu hesabın 5 saatlik ve haftalık limitini, bugünkü ve bu oturumdaki maliyeti gösterir. Kopyalanan satırı ~/.claude/settings.json dosyasına ekle. Nabız açıkken güncel kalır; limitler için Claude açık olmalı.",
                           "Shows this account's 5-hour and weekly limits and the cost today and in this session under Claude Code. Add the copied lines to ~/.claude/settings.json. It stays current while Nabız is running; limits need Claude turned on above."))
            }
            SettingsSection("aiLimits.grok") {
                LabeledContent("Grok") {
                    Text(L("Dönemlik kredi kullanımı", "Credits used this period")).foregroundStyle(Theme.textMuted)
                }
            } footer: {
                Footnote(L("Grok CLI oturumuyla, kredinin bu dönemde ne kadarının kullanıldığını ve ne zaman yenileneceğini gösterir. Takım hesaplarının kişisel kotası yoktur.",
                           "With the Grok CLI sign-in, shows how much of this period's credits is used and when they renew. Team accounts have no personal quota."))
            }
            SettingsSection("aiLimits.refresh") {
                HStack {
                    Button(L("Şimdi yenile", "Refresh now")) { store.refreshIfNeeded(force: true) }
                        .disabled(store.enabled.isEmpty || store.loading)
                    if store.loading { ProgressView().controlSize(.small) }
                }
            }
        }
        .formStyle(.grouped)
        // A sign-in finished in Terminal shows up as soon as you come back.
        .onAppear { store.refreshIfNeeded(rediscover: true) }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            store.refreshIfNeeded(rediscover: true)
        }
        .onChange(of: [claude, codex, gemini, grok]) { store.refreshIfNeeded() }
    }

    private var addingShown: Binding<Bool> {
        Binding(get: { adding != nil }, set: { if !$0 { adding = nil } })
    }

    private func pickFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.showsHiddenFiles = true
        panel.directoryURL = URL(fileURLWithPath: NSHomeDirectory())
        panel.message = L("CLI'nin klasörünü seç (CLAUDE_CONFIG_DIR, CODEX_HOME ya da GEMINI_CLI_HOME).",
                          "Choose the CLI's folder (CLAUDE_CONFIG_DIR, CODEX_HOME or GEMINI_CLI_HOME).")
        NSApp.activate()
        guard panel.runModal() == .OK, let url = panel.url else { return }
        folderMessage = store.addFolder(url.path).map { L("\($0.shortName) hesabı eklendi", "\($0.shortName) account added") }
            ?? L("Bu klasörde oturum yok", "No sign-in in this folder")
    }

    private func binding(_ provider: AIProvider) -> Binding<Bool> {
        switch provider {
        case .claude: $claude
        case .codex: $codex
        case .gemini: $gemini
        case .grok: $grok
        }
    }
}

/// One account in Settings: who it is and where it lives, a nickname for the panel, and whether it is shown.
struct AIAccountRow: View {
    let account: AIAccount
    private let store = AILimitsStore.shared

    var body: some View {
        let status = store.statuses.first { $0.id == account.id }
        LabeledContent {
            HStack(spacing: Theme.Spacing.m) {
                TextField(L("Takma ad", "Nickname"), text: nickname, prompt: Text(L("Takma ad", "Nickname")))
                    .labelsHidden()
                    .frame(width: 120)
                Toggle(L("Göster", "Show"), isOn: shown).labelsHidden().toggleStyle(.switch)
            }
        } label: {
            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                Text(verbatim: [account.provider.name, status?.plan].compactMap { $0 }.joined(separator: " · "))
                Text(verbatim: store.details(account, email: status?.email))
                    .font(Theme.small).foregroundStyle(Theme.textMuted).lineLimit(1).truncationMode(.middle)
            }
        }
    }

    private var nickname: Binding<String> {
        Binding(get: { store.nickname(account) }, set: { store.setNickname($0, for: account) })
    }

    private var shown: Binding<Bool> {
        Binding(get: { store.isShown(account) }, set: { store.setShown($0, account) })
    }
}

/// MCP: AI apps use Nabız's tools through `Nabiz --mcp`.
struct MCPPage: View {
    @AppStorage(Prefs.mcpEnabled) private var enabled = false
    @AppStorage(Prefs.mcpCommands) private var commands = true
    @AppStorage(Prefs.mcpNotes) private var notes = true
    @AppStorage(Prefs.mcpClipboard) private var clipboard = false
    @AppStorage(Prefs.mcpClipboardNow) private var clipboardNow = false
    @AppStorage(Prefs.mcpScreen) private var screen = false
    @AppStorage(Prefs.mcpScripts) private var scripts = false
    @State private var message = ""
    @State private var working = false
    private let server = MCPServer.shared

    var body: some View {
        Form {
            Section {} header: { PageHeader(page: .mcp) }
            SettingsSection("mcp.server") {
                Toggle(L("MCP sunucusunu aç", "Turn on the MCP server"), isOn: $enabled)
                if enabled {
                    LabeledContent(L("Durum", "Status")) {
                        Text(verbatim: status).foregroundStyle(server.running ? Theme.text : Theme.textMuted)
                    }
                }
            } footer: {
                Footnote(L("Açıkken AI uygulamaları Nabız'a yalnızca bu Mac'te ve senin kullanıcınla bağlanabilir. İnternete hiçbir şey açılmaz.",
                           "While it's on, AI apps can reach Nabız only on this Mac and as your user. Nothing is opened to the internet."))
            }
            SettingsSection("mcp.permissions") {
                LabeledContent(L("Her zaman", "Always")) {
                    Text(L("Sistem durumu, AI limitleri, takvim, hesap, piyasa, kur, bildirim", "System status, AI limits, calendar, maths, markets, rates, notifications"))
                        .foregroundStyle(Theme.textMuted).multilineTextAlignment(.trailing)
                }
                Toggle(L("Mac'te işlem yapsın", "Act on the Mac"), isOn: $commands)
                Toggle(L("Betiklerimi ve Kestirmelerimi çalıştırsın", "Let AI apps run my scripts and Shortcuts"), isOn: $scripts)
                    .disabled(!commands)
                Toggle(L("Notları ve parçacıkları okuyup yazsın", "Read and write notes and snippets"), isOn: $notes)
                Toggle(L("Ekran görüntüsü ve kayıt alsın", "Take screenshots and recordings"), isOn: $screen)
                Toggle(L("Panodaki metni okusun", "Read what's on the clipboard now"), isOn: $clipboardNow)
                Toggle(L("Pano geçmişini okusun", "Read the clipboard history"), isOn: $clipboard)
            } header: {
                SectionTitle(L("Neleri kullanabilsin", "What it may use"))
            } footer: {
                Footnote(L("İşlemler: uygulama açma, pencere yerleştirme, ses, zamanlayıcı, odak modu. Kendi betiklerin ve Kestirmelerin her şeyi yapabildiği için, uyku ve kilitle birlikte ayrıca izin ister. Yeniden başlatma, kapatma, çöpü boşaltma gibi geri alınamayanlar hiçbir zaman çalıştırılmaz. Ekran kaydı hem işlem hem ekran izni ister. Ekran ve panoda şifre gibi şeyler olabilir; o yüzden bunlar kapalı başlar.",
                           "Actions: opening apps, placing windows, sound, timers, focus mode. Your own scripts and Shortcuts can do anything, so they need their own yes, as do sleep and lock. Things that can't be undone, like restart, shut down or emptying the Trash, are never run. Screen recordings need both actions and the screen. The screen and the clipboard may show things like passwords, so those start off."))
            }
            .disabled(!enabled)
            SettingsSection("mcp.connect") {
                HStack {
                    Button(L("Claude Code'a ekle", "Add to Claude Code")) {
                        working = true
                        Task {
                            message = await MCPSetup.addToClaudeCode()
                            working = false
                        }
                    }
                    .disabled(working)
                    Button(L("Claude Desktop'a ekle", "Add to Claude Desktop")) { message = MCPSetup.addToClaudeDesktop() }
                    Spacer()
                    if working { ProgressView().controlSize(.small) }
                }
                if !message.isEmpty {
                    Text(verbatim: message).foregroundStyle(Theme.textMuted).textSelection(.enabled)
                }
                LabeledContent(L("Komut", "Command")) {
                    HStack {
                        Text(verbatim: MCPSetup.claudeCodeCommand).font(.system(.caption, design: .monospaced)).lineLimit(2)
                            .textSelection(.enabled).foregroundStyle(Theme.textMuted)
                        Button { copy(MCPSetup.claudeCodeCommand) } label: { Image(systemName: "doc.on.doc") }
                            .buttonStyle(TextButtonStyle(color: Theme.textMuted)).help(L("Kopyala", "Copy"))
                    }
                }
                LabeledContent(L("Diğer uygulamalar (JSON)", "Other apps (JSON)")) {
                    Button(L("JSON'u kopyala", "Copy JSON")) { copy(MCPSetup.desktopJSON) }
                }
            } header: {
                SectionTitle(L("Bağla", "Connect"))
            } footer: {
                Footnote(L("Cursor, Windsurf, VS Code gibi uygulamalarda MCP ayarlarına JSON'u yapıştır. Nabız kapalıysa AI uygulaması onu arka planda açar.",
                           "In Cursor, Windsurf, VS Code and others, paste the JSON into their MCP settings. If Nabız isn't running, the AI app starts it in the background."))
            }
            .disabled(!enabled)
        }
        .formStyle(.grouped)
    }

    private var status: String {
        guard server.running else { return L("Başlatılamadı", "Couldn't start") }
        var parts = [L("Hazır", "Ready")]
        if let client = server.lastClient { parts.append(L("son bağlanan: \(client)", "last connected: \(client)")) }
        if let call = server.lastCall {
            parts.append("\(call.tool) · " + call.at.formatted(.relative(presentation: .named).locale(Format.locale)))
        }
        return parts.joined(separator: " · ")
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        message = L("Kopyalandı.", "Copied.")
    }
}
