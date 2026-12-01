// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import SwiftUI

/// Komuta: the day, the Mac and the money in one window, on the shell Settings, the AI chat and Okuma share.
@MainActor
enum KomutaWindow {
    private static var window: NSWindow?
    private static var observers: [NSObjectProtocol] = []
    static let state = KomutaState()

    static func show(_ page: KomutaPage? = nil) {
        if let page { state.go(page) }
        guard let monitor = SettingsWindow.monitor else { return }
        if window == nil {
            let hosting = NSHostingController(rootView: KomutaView(state: state, monitor: monitor))
            // The window sets its own size: without this, SwiftUI measures the whole page for a preferred and minimum
            // size on every step of a resize, which made dragging the edge stutter.
            hosting.sizingOptions = []
            let window = NSWindow(contentViewController: hosting)
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
            WindowChrome.apply(window)
            window.isReleasedWhenClosed = false
            window.minSize = NSSize(width: 820, height: 560)
            window.setContentSize(NSSize(width: 1100, height: 760))
            window.setFrameAutosaveName("NabizKomuta")
            if window.frame.origin == .zero { window.center() }
            watch(window, monitor: monitor)
            self.window = window
        }
        window?.title = "Komuta"
        // From a shortcut while another app is in front, Nabız has to take the front itself.
        if let front = NSWorkspace.shared.frontmostApplication, front != NSRunningApplication.current {
            NSRunningApplication.current.activate(from: front, options: [])
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
        window?.orderFrontRegardless()
        monitor.komutaVisible = true
    }

    /// Komuta is open on `page`.
    static func isShowing(_ page: KomutaPage) -> Bool { window?.isVisible == true && state.page == page }

    /// Komuta is the window you're typing in.
    static var isKey: Bool { window?.isKeyWindow == true }

    static func close() { window?.performClose(nil) }

    /// The readings keep the panel's pace only while the window can be seen: hidden behind others, in the Dock or
    /// closed, Nabız goes back to its background rate.
    private static func watch(_ window: NSWindow, monitor: Monitor) {
        let names = [NSWindow.didChangeOcclusionStateNotification, NSWindow.didMiniaturizeNotification,
                     NSWindow.didDeminiaturizeNotification, NSWindow.willCloseNotification]
        observers = names.map { name in
            NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { [weak window, weak monitor] _ in
                MainActor.assumeIsolated {
                    guard let window, let monitor else { return }
                    let closing = name == NSWindow.willCloseNotification
                    let visible = !closing && window.isVisible && !window.isMiniaturized && window.occlusionState.contains(.visible)
                    if monitor.komutaVisible != visible { monitor.komutaVisible = visible }
                }
            }
        }
    }
}

/// The sidebar's groups, each under a small heading.
enum KomutaGroup: String, CaseIterable, Identifiable {
    case life, companies, tools, mac, money, reports

    var id: String { rawValue }

    var title: String {
        switch self {
        case .life: L("Hayat", "Life")
        case .companies: L("Şirketler", "Companies")
        case .tools: L("Araçlar", "Tools")
        case .mac: "Mac"
        case .money: L("Para", "Money")
        case .reports: L("Raporlar", "Reports")
        }
    }

    var pages: [KomutaPage] { KomutaPage.fixed.filter { $0.group == self } }

    /// The Mac, money and reports aren't listed in the sidebar: the overview carries them, and its rows open their pages
    /// (as does the breadcrumb's group menu).
    var inSidebar: Bool { self == .life || self == .companies || self == .tools }
}

/// One page of Komuta: the fixed ones in the sidebar's order, then each company and product you add.
enum KomutaPage: Hashable, Identifiable {
    case overview, chat, notes, todos, habits, wellbeing, reading, calendar, companies, tools, health, apps, developer, history, markets, weekly
    case company(UUID)
    case product(UUID, UUID)

    static let fixed: [KomutaPage] = [.overview, .chat, .notes, .todos, .habits, .wellbeing, .reading, .calendar, .companies,
                                       .tools, .health, .apps, .developer, .history, .markets, .weekly]

    /// The name `--komuta <name>` takes.
    var name: String {
        switch self {
        case .overview: "overview"
        case .habits: "habits"
        case .reading: "reading"
        case .calendar: "calendar"
        case .wellbeing: "wellbeing"
        case .companies: "companies"
        case .tools: "tools"
        case .health: "health"
        case .apps: "apps"
        case .developer: "developer"
        case .history: "history"
        case .markets: "markets"
        case .chat: "chat"
        case .notes: "notes"
        case .todos: "todos"
        case .weekly: "weekly"
        case .company: "company"
        case .product: "product"
        }
    }

    init?(name: String) {
        guard let page = Self.fixed.first(where: { $0.name == name }) else { return nil }
        self = page
    }

    var id: String {
        switch self {
        case .company(let id): "company:\(id)"
        case .product(let company, let id): "product:\(company):\(id)"
        default: name
        }
    }

    var group: KomutaGroup? {
        switch self {
        // The chat sits at the top with the overview, used as often as it is.
        case .overview, .chat, .notes, .todos: nil
        case .habits, .wellbeing, .reading, .calendar: .life
        case .companies, .company, .product: .companies
        case .tools: .tools
        case .health, .apps, .developer, .history: .mac
        case .markets: .money
        case .weekly: .reports
        }
    }

    @MainActor var title: String {
        switch self {
        case .overview: L("Genel bakış", "Overview")
        case .habits: L("Alışkanlıklar", "Habits")
        case .reading: L("Okuma", "Reading")
        case .calendar: L("Takvim", "Calendar")
        case .wellbeing: L("Sağlık", "Health")
        case .companies: L("Şirketler", "Companies")
        case .tools: L("Tüm araçlar", "All tools")
        // "Health" is yours now (Life → Health); the Mac's own page says how the Mac is.
        case .health: L("Durum", "Status")
        case .apps: L("Uygulamalar", "Apps")
        case .developer: L("Geliştirici", "Developer")
        case .history: L("Geçmiş", "History")
        case .markets: L("Piyasalar", "Markets")
        case .chat: L("Sohbet", "Chat")
        case .notes: L("Notlar", "Notes")
        case .todos: L("Yapılacaklar", "To-dos")
        case .weekly: L("Haftalık rapor", "Weekly report")
        case .company(let id): CompanyStore.shared.company(id)?.name ?? L("Şirket", "Company")
        case .product(let company, let id): CompanyStore.shared.product(id, in: company)?.name ?? L("Ürün", "Product")
        }
    }

    /// What the bar shows before the title: the group, or the company a product belongs to.
    @MainActor var parentTitle: String? {
        if case .product(let company, _) = self { return CompanyStore.shared.company(company)?.name }
        return group?.title
    }

    var subtitle: String {
        switch self {
        case .overview, .reading, .chat, .notes, .company, .product: ""
        case .todos: L("Her nottaki yapılacaklar bir arada; burada işaretle, notunda da işaretlensin.", "Every note's to-dos together; tick one here and it's ticked in its note.")
        case .habits: L("Bugün ne yaptın, son bir yılın ızgarası.", "What you did today, and a year of days.")
        case .calendar: L("Önümüzdeki yedi gün.", "The next seven days.")
        case .wellbeing: L("Ekran başında geçen zaman, uyku, su ve molalar.", "Time at the screen, sleep, water and breaks.")
        case .companies: L("Şirketlerin ve ürünlerin, belgeleriyle.", "Your companies and products, with their documents.")
        case .tools: L("Menü çubuğundaki araçların hepsi; sağ tıkla kenar çubuğuna sabitle.", "Every tool from the menu bar; right-click one to pin it to the sidebar.")
        case .health: L("İşlemci, bellek, disk, pil ve öneriler.", "Processor, memory, disk, battery and suggestions.")
        case .apps: L("En çok bellek ve işlemci kullananlar.", "What uses the most memory and processor.")
        case .developer: L("Projeler, Docker, simülatörler ve sunucular.", "Projects, Docker, simulators and servers.")
        case .history: L("İşlemci, bellek, grafik ve AI limiti; son saat, gün ve hafta.", "CPU, memory, graphics and the AI limit over the last hour, day and week.")
        case .markets: L("İzlediğin piyasalar, pozisyonlar ve döviz.", "Markets you watch, positions and exchange rates.")
        case .weekly: L("Haftan bir bakışta.", "Your week at a glance.")
        }
    }

    var symbol: String {
        switch self {
        case .overview: "square.grid.2x2"
        case .habits: "checkmark.circle"
        case .reading: "book"
        case .calendar: "calendar"
        case .wellbeing: "heart"
        case .companies, .company: "building.2"
        case .product: "app"
        case .tools: "wrench.and.screwdriver"
        case .health: "waveform.path.ecg"
        case .apps: "macwindow"
        case .developer: "hammer"
        case .history: "chart.xyaxis.line"
        case .markets: "chart.line.uptrend.xyaxis"
        case .chat: "bubble.left.and.bubble.right"
        case .notes: "note.text"
        case .todos: "checklist"
        case .weekly: "doc.text.magnifyingglass"
        }
    }

    /// More words the sidebar's search finds the page by.
    var keywords: String {
        switch self {
        case .overview: L("bugün özet dikkat ana sayfa", "today summary attention home")
        case .habits: L("seri hedef gün ızgara", "streak goal day grid")
        case .reading: L("kitap kuran incil tevrat plan", "book quran bible plan")
        case .calendar: L("etkinlik toplantı ajanda", "event meeting agenda")
        case .wellbeing: L("sağlık uyku su kilo mola ekran süresi", "health sleep water weight break screen time")
        case .companies: L("şirket ürün belge künye app store github", "company product document app store github")
        case .health: L("işlemci bellek disk pil güvenlik öneri cpu ram", "processor memory disk battery security suggestion cpu ram")
        case .apps: L("uygulama süreç bellek işlemci kapat", "app process memory cpu quit")
        case .developer: L("proje git docker simülatör sunucu port", "project git docker simulator server port")
        case .history: L("geçmiş grafik işlemci bellek hafta claude maliyet", "history chart cpu memory week claude cost")
        case .markets: L("piyasa kripto hisse döviz kur pozisyon", "market crypto stock currency rate position")
        case .notes: L("not yazı markdown yüzen", "note text markdown floating")
        case .todos: L("yapılacak görev liste todo işaret", "todo task list checklist tick")
        case .chat: L("yapay zeka ai sohbet soru claude codex gemini grok apple limit kullanım abonelik",
                      "ai chat question claude codex gemini grok apple limit usage subscription")
        case .weekly: L("rapor hafta özet pazar", "report week summary sunday")
        case .tools: L("araç zamanlayıcı pomodoro odak ekran görüntüsü kayıt pano şifre uuid ip hız disk renk karanlık", "tool timer pomodoro focus screenshot record clipboard password uuid ip speed disk color dark")
        case .company: L("şirket künye belge kişi karar", "company details document person decision")
        case .product: L("ürün uygulama klasör", "product app folder")
        }
    }
}

/// A sheet over Komuta: adding or changing a company, a product or one of a company's things.
enum KomutaEdit: Identifiable, Hashable {
    case newCompany
    case company(UUID)
    case newProduct(UUID)
    case product(UUID, UUID)
    case link(UUID, UUID?)
    case person(UUID, UUID?)
    case task(UUID, UUID)
    case expiry(UUID, String)

    var id: String {
        switch self {
        case .newCompany: "new"
        case .company(let id): "c:\(id)"
        case .newProduct(let id): "np:\(id)"
        case .product(let company, let id): "p:\(company):\(id)"
        case .link(let company, let id): "l:\(company):\(id?.uuidString ?? "new")"
        case .person(let company, let id): "pe:\(company):\(id?.uuidString ?? "new")"
        case .task(let company, let id): "t:\(company):\(id)"
        case .expiry(let company, let file): "e:\(company):\(file)"
        }
    }
}

/// What the window shows, with back and forward like the chat and Okuma.
@MainActor
@Observable
final class KomutaState {
    private(set) var page: KomutaPage = .overview
    private var back: [KomutaPage] = []
    private var forward: [KomutaPage] = []
    var query = ""
    /// How many times Refresh was asked for: its button turns once for each.
    var refreshes = 0
    /// The sheet open over the window, if any.
    var editing: KomutaEdit?
    /// The calendar page's view and day, kept while you look at other pages.
    let calendar = KomutaCalendarModel()

    var canGoBack: Bool { !back.isEmpty }
    var canGoForward: Bool { !forward.isEmpty }

    func go(_ next: KomutaPage) {
        guard next != page else { return }
        back.append(page)
        forward = []
        page = next
    }

    func goBack() {
        guard let previous = back.popLast() else { return }
        forward.append(page)
        page = previous
    }

    func goForward() {
        guard let next = forward.popLast() else { return }
        back.append(page)
        page = next
    }

    /// After a company or product is deleted: off its page, and out of the history.
    func forget(_ removed: (KomutaPage) -> Bool) {
        back.removeAll(where: removed)
        forward.removeAll(where: removed)
        if removed(page) { page = .overview }
    }
}

struct KomutaView: View {
    @Bindable var state: KomutaState
    let monitor: Monitor
    /// The reading page's own place and history.
    var reader: ReaderState = ReaderWindow.state
    /// The chat page's chats, draft and history.
    var chat: AIChatState = AIChatWindow.state
    @AppStorage("komutaSidebarVisible") private var sidebarVisible = true
    @AppStorage("komutaSidebarWidth") private var sidebarWidth = 240.0
    @AppStorage(Prefs.language) private var language = "system"

    var body: some View {
        UnifiedSplitView(sidebarVisible: $sidebarVisible, sidebarWidth: $sidebarWidth) {
            KomutaSidebar(state: state, monitor: monitor)
        } detail: {
            page
                .id(state.page)
                .transition(.opacity)
        } sidebarBar: {
            BarButton(symbol: "sidebar.left", help: L("Kenar çubuğu (⌃⌘S)", "Sidebar (⌃⌘S)")) { toggleSidebar() }
            BarButton(symbol: "chevron.left", help: L("Geri (⌘[)", "Back (⌘[)")) { goBack() }
                .disabled(!canGoBack).opacity(canGoBack ? 1 : 0.35)
            BarButton(symbol: "chevron.right", help: L("İleri (⌘])", "Forward (⌘])")) { goForward() }
                .disabled(!canGoForward).opacity(canGoForward ? 1 : 0.35)
        } detailBar: {
            switch state.page {
            case .reading: ReaderBar(state: reader)
            case .chat: AIChatBar(state: chat)
            case .calendar: KomutaCalendarBar(model: state.calendar)
            case .notes: KomutaNotesBar()
            case .todos: KomutaTodosBar()
            default: KomutaTitleBar(state: state, refresh: refresh)
            }
        }
        .frame(minWidth: 820, minHeight: 560)
        .komutaSheets()
        .background(MenuMaterial().ignoresSafeArea())
        .appearanceRoot(opaqueFill: Theme.surface)
        .id(language)
        .task(id: monitor.komutaVisible) { await keepFresh() }
        .onChange(of: state.page, initial: true) { openReadingIfNew() }
        .sheet(item: $state.editing) { KomutaEditor(edit: $0, state: state) }
        .background {
            Group {
                Button("") { toggleSidebar() }.keyboardShortcut("s", modifiers: [.command, .control])
                Button("") { goBack() }.keyboardShortcut("[", modifiers: .command)
                Button("") { goForward() }.keyboardShortcut("]", modifiers: .command)
                Button("") { refresh() }.keyboardShortcut("r", modifiers: .command)
            }
            .hidden()
        }
    }

    @ViewBuilder private var page: some View {
        switch state.page {
        case .overview: KomutaOverview(state: state, monitor: monitor)
        case .habits: KomutaHabitsPage()
        case .reading: ReaderContent(state: reader)
        case .calendar: KomutaCalendarPage(model: state.calendar)
        case .wellbeing: KomutaWellbeingPage()
        case .companies: KomutaCompaniesPage(state: state)
        case .tools: KomutaToolsPage(state: state)
        case .health: KomutaHealthPage(monitor: monitor)
        case .apps: KomutaAppsPage(monitor: monitor)
        case .developer: KomutaDeveloperPage(monitor: monitor)
        case .history: HistoryView()
        case .markets: KomutaMarketsPage()
        case .chat: AIChatContent(state: chat)
        case .notes: KomutaNotesContent()
        case .todos: KomutaTodosPage(state: state)
        case .weekly: KomutaWeeklyPage()
        case .company(let id): KomutaCompanyPage(id: id, state: state)
        case .product(let company, let id): KomutaProductPage(company: company, id: id, state: state)
        }
    }

    // Back and forward walk the reading page's steps (chapter to chapter) and the chat page's chats while one is
    // open, then Komuta's pages.
    private var canGoBack: Bool {
        switch state.page {
        case .reading: reader.canGoBack || state.canGoBack
        case .chat: chat.canGoBack || state.canGoBack
        default: state.canGoBack
        }
    }

    private var canGoForward: Bool {
        switch state.page {
        case .reading: reader.canGoForward || state.canGoForward
        case .chat: chat.canGoForward || state.canGoForward
        default: state.canGoForward
        }
    }

    private func goBack() {
        if state.page == .reading && reader.canGoBack { reader.goBack() } else if state.page == .chat && chat.canGoBack { chat.goBack() } else { state.goBack() }
    }

    private func goForward() {
        if state.page == .reading && reader.canGoForward {
            reader.goForward()
        } else if state.page == .chat && chat.canGoForward {
            chat.goForward()
        } else {
            state.goForward()
        }
    }

    /// The reading page opened from the sidebar the first time: today's reading of the plan you have. The chat page:
    /// the chats read, and a new chat when none is open.
    private func openReadingIfNew() {
        if state.page == .chat {
            AIChatWindow.prepare()
            if chat.selection == nil && chat.conversation == nil { chat.newChat() }
            chat.focusComposer += 1
        }
        guard state.page == .reading, !reader.visited else { return }
        reader.go(.today(ReadingStore.shared.plan?.book ?? .quran))
    }

    private func toggleSidebar() {
        withAnimation(.easeOut(duration: 0.2)) { sidebarVisible.toggle() }
    }

    /// Everything the pages show, asked again now (⌘R).
    private func refresh() {
        state.refreshes += 1
        Task { await monitor.refreshForPanel() }
        AILimitsStore.shared.refreshIfNeeded(force: true)
        MarketStore.shared.refreshWatched(maxAge: 0)
        ProjectStore.shared.refresh(force: true)
        DockerStore.shared.refresh()
        HabitStore.shared.refreshDay()
        Task { await ReadingStore.shared.refresh() }
    }

    /// While the window can be seen: what the panel asks for when it opens, then the prices every few seconds. The
    /// monitor itself already samples at the panel's pace (`watching`).
    private func keepFresh() async {
        guard monitor.komutaVisible else { return }
        AILimitsStore.shared.refreshIfNeeded()
        WeatherStore.shared.refreshIfNeeded()
        HabitStore.shared.refreshDay()
        await ReadingStore.shared.refresh()
        if Prefs.bool(Prefs.showPositions) { PositionStore.shared.refresh(maxAge: 10, fullScanAge: 60) }
        while !Task.isCancelled && monitor.komutaVisible {
            MarketStore.shared.refreshWatched(maxAge: 5)
            try? await Task.sleep(for: .seconds(5))
        }
    }
}

/// "Life / Habits" on the left of the bar, each part before the page's own name clickable: a company or "Companies"
/// goes there, a sidebar group lists its pages. Refresh and a ⋯ menu of what this page can do on the right.
private struct KomutaTitleBar: View {
    let state: KomutaState
    let refresh: () -> Void
    private let sheets = KomutaSheets.shared

    var body: some View {
        HStack(spacing: Theme.Spacing.s) {
            crumbs
            Text(verbatim: state.page.title).font(Theme.bodyStrong).foregroundStyle(Theme.text).lineLimit(1)
                .contentTransition(.opacity)
            Spacer(minLength: 0)
            HStack(spacing: BarButton.spacing) {
                BarButton(symbol: "arrow.clockwise", help: L("Yenile (⌘R)", "Refresh (⌘R)"), turns: state.refreshes, action: refresh)
                BarMenu(symbol: "ellipsis", help: L("Daha fazla", "More")) {
                    pageActions
                    Divider()
                    Button(L("Paneldeki bölümler…", "Panel sections…"), systemImage: "list.bullet.rectangle") { SettingsWindow.show(.panel) }
                    Button(L("Ayarlar…", "Settings…"), systemImage: "gearshape") { SettingsWindow.show(nil) }
                }
            }
        }
    }

    /// The parts before the page's name, each followed by "/".
    @ViewBuilder private var crumbs: some View {
        switch state.page {
        case .overview, .companies:
            EmptyView()
        case .company:
            CrumbButton(title: KomutaPage.companies.title) { state.go(.companies) }
            CrumbSeparator()
        case .product(let company, _):
            CrumbButton(title: KomutaPage.companies.title) { state.go(.companies) }
            CrumbSeparator()
            if let name = CompanyStore.shared.company(company)?.name {
                CrumbButton(title: name) { state.go(.company(company)) }
                CrumbSeparator()
            }
        default:
            if let group = state.page.group {
                CrumbMenu(title: group.title) {
                    ForEach(group.pages) { page in
                        Toggle(isOn: Binding(get: { state.page == page }, set: { _ in state.go(page) })) {
                            Label(page.title, systemImage: page.symbol)
                        }
                    }
                }
                CrumbSeparator()
            }
        }
    }

    /// What this page can do, above the Settings items every page shares.
    @ViewBuilder private var pageActions: some View {
        switch state.page {
        case .company(let id):
            Button(L("Şirketi düzenle…", "Edit company…"), systemImage: "pencil") { state.editing = .company(id) }
            Button(L("Ürün ekle…", "Add a product…"), systemImage: "plus") { state.editing = .newProduct(id) }
            Button(L("Belge klasörü seç…", "Choose the documents folder…"), systemImage: "folder") { KomutaFolders.pickDocuments(for: id) }
            Divider()
            Button(L("Şirketi sil…", "Delete company…"), systemImage: "trash", role: .destructive) { KomutaFolders.deleteCompany(id, state: state) }
        case .product(let company, let id):
            Button(L("Ürünü düzenle…", "Edit product…"), systemImage: "pencil") { state.editing = .product(company, id) }
            Divider()
            Button(L("Ürünü sil…", "Delete product…"), systemImage: "trash", role: .destructive) {
                KomutaFolders.deleteProduct(id, in: company, state: state)
            }
        case .overview:
            Button(L("Genel bakışı düzenle…", "Edit the overview…"), systemImage: "slider.horizontal.3") { sheets.overview = true }
            Divider()
            Button(L("Alışkanlık ekle…", "Add a habit…"), systemImage: "checkmark.circle") { sheets.habit = .new }
            Button(L("Şirket ekle…", "Add a company…"), systemImage: "building.2") { state.editing = .newCompany }
            Button(L("Piyasaları düzenle…", "Edit markets…"), systemImage: "chart.line.uptrend.xyaxis") { sheets.markets = true }
        case .companies:
            Button(L("Şirket ekle…", "Add a company…"), systemImage: "building.2") { state.editing = .newCompany }
        case .habits:
            Button(L("Alışkanlık ekle…", "Add a habit…"), systemImage: "plus") { sheets.habit = .new }
            Divider()
            HabitReminderMenu()
        case .markets:
            Button(L("Piyasaları düzenle…", "Edit markets…"), systemImage: "slider.horizontal.3") { sheets.markets = true }
        case .health, .apps:
            Button(L("Etkinlik İzleyicisi'ni aç", "Open Activity Monitor"), systemImage: "waveform.path.ecg") { KomutaApps.openActivityMonitor() }
            Button(L("Öneri ayarları…", "Suggestion settings…"), systemImage: "lightbulb") { SettingsWindow.show(.advice) }
        case .developer:
            Button(L("Etkinlik İzleyicisi'ni aç", "Open Activity Monitor"), systemImage: "waveform.path.ecg") { KomutaApps.openActivityMonitor() }
            Button(L("Geliştirici ayarları…", "Developer settings…"), systemImage: "hammer") { SettingsWindow.show(.developer) }
        case .history:
            Button(L("Etkinlik İzleyicisi'ni aç", "Open Activity Monitor"), systemImage: "waveform.path.ecg") { KomutaApps.openActivityMonitor() }
        case .reading:
            Button(L("Kitaplar ve okuma planı…", "Books and reading plan…"), systemImage: "books.vertical") { sheets.books = true }
        case .wellbeing:
            Button(L("Su ekle", "Add a glass of water"), systemImage: "drop") { LifeStore.shared.addWater(1) }
            Button(L("Kilo gir…", "Log weight…"), systemImage: "scalemass") { KomutaSheets.shared.weight = true }
            Divider()
            WellbeingMenu()
        case .chat, .notes, .todos, .calendar, .weekly, .tools:
            EmptyView()
        }
    }
}

// MARK: - Sidebar

/// The sidebar's foot: a + menu to start something new from any page, help, and Settings.
private struct KomutaSidebarFooter: View {
    let state: KomutaState
    private let sheets = KomutaSheets.shared

    var body: some View {
        VStack(spacing: 0) {
            Rectangle().fill(Theme.hairline).frame(height: 1)
            HStack(spacing: BarButton.spacing) {
                BarMenu(symbol: "plus", help: L("Yeni", "New")) {
                    Button(L("Not", "Note"), systemImage: "note.text") {
                        state.go(.notes)
                        KomutaNotes.new()
                    }
                    Button(L("Yapılacak", "To-do"), systemImage: "checklist") {
                        state.go(.todos)
                        // The field is there once the page is.
                        Task { @MainActor in
                            try? await Task.sleep(for: .milliseconds(150))
                            TodoPageState.shared.focusAdd += 1
                        }
                    }
                    Divider()
                    Button(L("Alışkanlık…", "Habit…"), systemImage: "checkmark.circle") { sheets.habit = .new }
                    Button(L("Şirket…", "Company…"), systemImage: "building.2") { state.editing = .newCompany }
                }
                Spacer(minLength: 0)
                BarButton(symbol: "questionmark.circle", help: L("Yardım", "Help")) { HelpWindow.show() }
                BarButton(symbol: "gearshape", help: L("Ayarlar", "Settings")) { SettingsWindow.show(.komuta) }
            }
            .padding(.horizontal, Theme.sidebarInset)
            .padding(.vertical, Theme.Spacing.s)
        }
    }
}


/// A group's small heading that folds its rows away with a click; the chevron shows while pointed at, or always when
/// the group is shut so it is clear something is hidden.
private struct KomutaGroupHeader: View {
    let title: String
    let expanded: Bool
    let toggle: () -> Void
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 0) {
            Text(verbatim: title).font(Theme.smallStrong).foregroundStyle(Theme.textMuted)
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(Theme.small.weight(.semibold))
                .foregroundStyle(Theme.textMuted)
                .rotationEffect(.degrees(expanded ? 90 : 0))
                .opacity(hovering || !expanded ? 1 : 0)
                .padding(.trailing, Theme.Spacing.xs)
        }
        .padding(.leading, Theme.Spacing.xs)
        .padding(.top, Theme.Spacing.m)
        .padding(.bottom, Theme.Spacing.xs)
        .contentShape(Rectangle())
        .onTapGesture(perform: toggle)
        .onHover { over in withAnimation(.easeOut(duration: 0.12)) { hovering = over } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityAddTraits([.isHeader, .isButton])
        .accessibilityValue(expanded ? L("Açık", "Expanded") : L("Kapalı", "Collapsed"))
        .accessibilityAction(named: expanded ? L("Kapat", "Collapse") : L("Aç", "Expand"), toggle)
    }
}

/// Laid out like Settings' sidebar: the search, then one list with small headings, each row a 22 pt icon tile and the
/// name, with a short value on the right where there is one worth knowing.
private struct KomutaSidebar: View {
    @Bindable var state: KomutaState
    let monitor: Monitor
    /// The search result ↑↓ have lit.
    @State private var highlighted = 0
    /// The groups folded shut, by their raw values, kept between launches.
    @AppStorage("komutaCollapsedGroups") private var collapsedRaw = ""
    @AppStorage(KomutaTools.pinnedKey) private var pinnedTools = KomutaTools.defaultPinned

    private var collapsedGroups: Set<String> { Set(collapsedRaw.split(separator: ",").map(String.init)) }

    private func toggle(_ group: KomutaGroup) {
        var set = collapsedGroups
        if set.contains(group.rawValue) { set.remove(group.rawValue) } else { set.insert(group.rawValue) }
        withAnimation(.easeOut(duration: 0.18)) { collapsedRaw = set.sorted().joined(separator: ",") }
    }

    var body: some View {
        VStack(spacing: 0) {
            SidebarSearchField(text: $state.query, onMove: move) {
                let list = hits
                if list.indices.contains(highlighted) { list[highlighted].open() } else { list.first?.open() }
            }
            .onChange(of: state.query) { highlighted = 0 }
                .padding(.horizontal, Theme.sidebarInset)
                .padding(.top, Theme.Spacing.s)
                .padding(.bottom, Theme.Spacing.s)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if searching {
                        if hits.isEmpty {
                            Text(L("Sonuç yok", "No results")).font(Theme.body).foregroundStyle(Theme.textMuted)
                                .padding(.horizontal, Theme.menuHighlightInset)
                                .frame(height: Theme.shellRow)
                        }
                        ForEach(KomutaHitSection.allCases, id: \.self) { section in
                            let list = hits.enumerated().filter { $0.element.section == section }
                            if !list.isEmpty {
                                Text(verbatim: section.title).font(Theme.smallStrong).foregroundStyle(Theme.textMuted)
                                    .padding(.leading, Theme.Spacing.xs)
                                    .padding(.top, Theme.Spacing.m)
                                    .padding(.bottom, Theme.Spacing.xs)
                                ForEach(list, id: \.element.id) { index, hit in
                                    KomutaSidebarButton(symbol: hit.symbol, title: hit.title, selected: index == highlighted,
                                                        trailing: hit.detail) { hit.open() }
                                }
                            }
                        }
                    } else {
                        row(.overview)
                        row(.chat)
                        row(.notes)
                        row(.todos)
                        ForEach(KomutaGroup.allCases.filter(\.inSidebar)) { group in
                            let open = !collapsedGroups.contains(group.rawValue)
                            KomutaGroupHeader(title: group.title, expanded: open) { toggle(group) }
                            if open {
                                if group == .companies {
                                    companyRows
                                } else if group == .tools {
                                    toolRows
                                } else {
                                    ForEach(group.pages) { row($0) }
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, Theme.sidebarInset)
                .padding(.bottom, Theme.Spacing.m)
            }
            .scrollIndicators(.never)
            KomutaSidebarFooter(state: state)
        }
    }

    /// Each company, its products under it, and a way to add one; one "Companies" row while there are none.
    @ViewBuilder private var companyRows: some View {
        let companies = CompanyStore.shared.companies
        if companies.isEmpty {
            row(.companies)
        } else {
            ForEach(companies) { company in
                row(.company(company.id))
            }
        }
        KomutaSidebarButton(symbol: "plus", title: L("Şirket ekle…", "Add a company…"), selected: false, muted: true) {
            state.editing = .newCompany
        }
    }

    /// The pinned tools, each run with a click and showing its time left while on, then the page with all of them.
    @ViewBuilder private var toolRows: some View {
        let toolbox = Toolbox.shared
        ForEach(KomutaTools.pinned(pinnedTools), id: \.self) { kind in
            let active = toolbox.isActive(kind)
            KomutaSidebarButton(symbol: kind.symbol, title: kind.title, selected: false,
                                trailing: active ? toolbox.detail(kind) ?? L("açık", "on") : nil,
                                trailingColor: active ? Theme.accent : Theme.textMuted) {
                KomutaTools.open(kind, state: state)
            }
            .contextMenu {
                Button(L("Kenar çubuğundan kaldır", "Unpin from the sidebar"), systemImage: "pin.slash") { KomutaTools.togglePin(kind) }
            }
        }
        row(.tools)
    }

    private var searching: Bool { !state.query.trimmingCharacters(in: .whitespaces).isEmpty }

    /// Every page there is: the fixed ones, then each company and product.
    private var allPages: [KomutaPage] {
        KomutaPage.fixed + CompanyStore.shared.companies.flatMap { company in
            [KomutaPage.company(company.id)] + company.products.map { KomutaPage.product(company.id, $0.id) }
        }
    }

    /// Everything the search finds: pages, and what's inside them (companies, notes, chats, the calendar, life, Settings).
    private var hits: [KomutaHit] { KomutaSearch.hits(state.query, state: state, pages: allPages) }

    private func open(_ page: KomutaPage) { state.go(page) }

    /// ↑↓ in the search field walk the results (↩ opens the one lit); without a search, the pages.
    private func move(_ step: Int) {
        if searching {
            let count = hits.count
            guard count > 0 else { return }
            highlighted = min(max(highlighted + step, 0), count - 1)
            return
        }
        let list = allPages
        guard !list.isEmpty else { return }
        let index = list.firstIndex(of: state.page).map { $0 + step } ?? (step > 0 ? 0 : list.count - 1)
        open(list[min(max(index, 0), list.count - 1)])
    }

    private func row(_ page: KomutaPage, indent: CGFloat = 0) -> some View {
        let badge = badge(page)
        return KomutaSidebarButton(symbol: page.symbol, title: page.title, selected: isSelected(page),
                                   trailing: badge?.text, trailingColor: badge?.color ?? Theme.textMuted, indent: indent, logo: page.logo) { open(page) }
    }

    /// A company stays lit while one of its products is open, since products aren't listed in the sidebar.
    private func isSelected(_ page: KomutaPage) -> Bool {
        if case .company(let id) = page, case .product(let company, _) = state.page { return id == company }
        return state.page == page
    }

    /// The short value beside a page's name: what needs you, or how far today got.
    private func badge(_ page: KomutaPage) -> (text: String, color: Color)? {
        switch page {
        case .overview:
            let count = KomutaAttention.items(monitor).count + CompanyStore.shared.notices.count + NoteStore.shared.dueTodos().count
            return count > 0 ? ("\(count)", Theme.warning.mark) : nil
        case .company(let id):
            let count = CompanyStore.shared.company(id)?.notices().count ?? 0
            return count > 0 ? ("\(count)", Theme.warning.mark) : nil
        case .habits:
            let store = HabitStore.shared
            guard !store.habits.isEmpty else { return nil }
            let done = store.doneToday()
            return ("\(done)/\(store.habits.count)", done == store.habits.count ? Theme.accent : Theme.textMuted)
        case .reading:
            let reading = ReadingStore.shared
            guard let plan = reading.active.first else { return nil }
            return ("\(min(plan.done + 1, plan.days))/\(plan.days)", reading.readToday ? Theme.accent : Theme.textMuted)
        case .calendar:
            let agenda = CalendarAgenda.shared
            guard agenda.authorized, !agenda.upcoming.isEmpty else { return nil }
            return ("\(agenda.upcoming.count)", Theme.textMuted)
        case .health:
            guard let disk = monitor.system?.diskFree else { return nil }
            return (Format.bytes(disk), Theme.textMuted)
        case .developer:
            let waiting = ProjectStore.shared.projects.filter { $0.ahead > 0 }.count
            return waiting > 0 ? ("\(waiting)", Theme.warning.mark) : nil
        case .chat:
            let unread = AIChatStore.shared.conversations.filter(\.unread).count
            return unread > 0 ? ("\(unread)", Theme.accent) : nil
        case .wellbeing:
            let glasses = LifeStore.shared.water[HabitDays.key(Date())] ?? 0, goal = WellbeingPrefs.waterGoal
            return glasses > 0 ? ("\(glasses)/\(goal)", glasses >= goal ? Theme.accent : Theme.textMuted) : nil
        case .todos:
            let open = NoteStore.shared.todos.filter { !$0.done }.map(\.meta)
            let late = open.filter { TodoDates.overdue($0) }.count
            let today = open.filter { TodoDates.isToday($0) && !TodoDates.overdue($0) }.count
            if late > 0 { return ("\(late + today)", Theme.danger) }
            if today > 0 { return ("\(today)", Theme.accent) }
            return open.isEmpty ? nil : ("\(open.count)", Theme.textMuted)
        case .notes:
            let count = NoteStore.shared.notes.filter { !$0.isEmpty }.count
            return count > 0 ? ("\(count)", Theme.textMuted) : nil
        case .tools:
            let on = ToolKind.allCases.filter { Toolbox.shared.isActive($0) }.count
            return on > 0 ? ("\(on)", Theme.accent) : nil
        case .companies, .apps, .markets, .product, .history, .weekly:
            return nil
        }
    }
}
