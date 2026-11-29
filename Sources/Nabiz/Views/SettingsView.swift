// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import Observation
import ServiceManagement
import Carbon.HIToolbox
import SwiftUI

enum SettingsPage: String, CaseIterable, Identifiable, Hashable {
    case general, appearance, shortcuts, maintenance
    case menuBar, panel, advice
    case ai, aiChat, dictation, aiLimits, mcp
    case launcher, extensions, developer, clipboard, snippets, windows, screenshot, focus, schedules
    case calendar, weather, quote, habits, markets, currency
    case about

    var id: String { rawValue }

    var title: String { L(names.tr, names.en) }

    var names: (tr: String, en: String) {
        switch self {
        case .general: ("Genel", "General")
        case .appearance: ("Görünüm", "Appearance")
        case .shortcuts: ("Kısayollar", "Shortcuts")
        case .maintenance: ("Yedek ve bakım", "Backup & Upkeep")
        case .menuBar: ("Menü çubuğu", "Menu Bar")
        case .panel: ("Panel", "Panel")
        case .advice: ("Öneriler", "Suggestions")
        case .ai: ("AI'a sor", "Ask AI")
        case .aiChat: ("Sohbet", "Chat")
        case .dictation: ("Dikte", "Dictation")
        case .aiLimits: ("AI limitleri", "AI Limits")
        case .mcp: ("MCP", "MCP")
        case .launcher: ("Başlatıcı", "Launcher")
        case .extensions: ("Uzantılar", "Extensions")
        case .developer: ("Geliştirici", "Developer")
        case .clipboard: ("Pano", "Clipboard")
        case .snippets: ("Parçacıklar", "Snippets")
        case .windows: ("Pencereler", "Windows")
        case .screenshot: ("Görüntü ve kayıt", "Screenshots & Recording")
        case .focus: ("Odak", "Focus")
        case .schedules: ("Görevler", "Schedules")
        case .calendar: ("Takvim", "Calendar")
        case .weather: ("Hava durumu", "Weather")
        case .quote: ("Günün sözü", "Quote of the Day")
        case .habits: ("Alışkanlıklar", "Habits")
        case .markets: ("Piyasalar", "Markets")
        case .currency: ("Döviz", "Currency")
        case .about: ("Hakkında", "About")
        }
    }

    var subtitle: String {
        switch self {
        case .general: L("Dil, açılış, yenileme, notlar ve bildirimler.", "Language, startup, refresh, notes and notifications.")
        case .appearance: L("Renk, tema, yazı tipi, boyut ve sıklık.", "Colour, theme, typeface, size and density.")
        case .shortcuts: L("Her aracı açan genel kısayollar.", "The global shortcuts that open each tool.")
        case .maintenance: L("Yedekleme, otomatik temizlik ve sıfırlama.", "Backups, automatic clean-up and reset.")
        case .menuBar: L("Menü çubuğunda ne ve nasıl görüneceği.", "What the menu bar shows, and how.")
        case .panel: L("Paneldeki bölümler, sıraları, katlama ve araçlar.", "The panel's sections, their order, folding and tools.")
        case .advice: L("Hangi durumlarda öneri görüneceği.", "Which situations bring up a suggestion.")
        case .ai: L("Hızlı soru, kim cevaplasın, model ve kendi AI komutların.", "Quick questions, who answers, the model and your own AI commands.")
        case .aiChat: L("Sohbet penceresi ve sohbet geçmişi.", "The chat window and its history.")
        case .dictation: L("Konuş, imlecin olduğu yere yazılsın.", "Speak, and it's typed where the cursor is.")
        case .aiLimits: L("Claude, Codex ve Gemini abonelik limitleri.", "Claude, Codex and Gemini subscription limits.")
        case .mcp: L("Claude Code, Claude Desktop ve diğer AI uygulamaları Nabız'ı kullansın.", "Let Claude Code, Claude Desktop and other AI apps use Nabız.")
        case .launcher: L("Uygulama, komut, hesap ve web araması tek yerde.", "Apps, commands, maths and web search in one place.")
        case .extensions: L("Dosyalar, kestirmeler, betikler ve video indirme.", "Files, Shortcuts, scripts and video downloads.")
        case .developer: L("Projeler, portlar, Docker, geliştirici temizliği ve notarize takibi.", "Projects, ports, Docker, developer clean-up and notarization.")
        case .clipboard: L("Kopyaladıklarının geçmişi ve yapıştırma.", "The history of what you copied, and pasting.")
        case .snippets: L("Kısa bir kelimeyle yapıştırılan hazır metinler.", "Saved text you paste with a short keyword.")
        case .windows: L("Öndeki pencereyi kısayolla yerleştir.", "Place the front window with a shortcut.")
        case .screenshot: L("Ekran görüntüsü ve ekran kaydı kısayolları, sonrasında ne olacağı.", "Screenshot and screen recording shortcuts, and what happens next.")
        case .focus: L("Pomodoro süreleri ve odakta gizlenecek uygulamalar.", "Pomodoro lengths, and the apps focus mode hides.")
        case .schedules: L("Belirli gün ve saatlerde kendiliğinden yapılacak işler.", "Things done on their own at set days and times.")
        case .calendar: L("Bugünkü toplantılar, hatırlatma ve tek tıkla katılma.", "Today's meetings, a heads-up and one-click join.")
        case .weather: L("Şehir, birim ve menü çubuğunda sıcaklık.", "Your city, the unit and the temperature in the menu bar.")
        case .quote: L("Her gün bir söz, kutsal kitaplar ve okuma planı.", "A quote a day, holy books and a reading plan.")
        case .habits: L("Her gün yapmak istediklerin, GitHub'daki gibi bir gün ızgarasıyla.", "What you want to do every day, with a grid of days like GitHub's.")
        case .markets: L("Hyperliquid'den izlenecek piyasalar.", "The Hyperliquid markets to watch.")
        case .currency: L("Ana para birimi ve izlenen kurlar.", "Your main currency and the rates you watch.")
        case .about: ""
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape.fill"
        case .appearance: "paintpalette.fill"
        case .shortcuts: "command"
        case .maintenance: "archivebox.fill"
        case .menuBar: "menubar.rectangle"
        case .panel: "list.bullet.rectangle.fill"
        case .advice: "lightbulb.fill"
        case .ai: "sparkles"
        case .aiChat: "bubble.left.and.bubble.right.fill"
        case .dictation: "mic.fill"
        case .aiLimits: "gauge.with.dots.needle.67percent"
        case .mcp: "point.3.connected.trianglepath.dotted"
        case .launcher: "magnifyingglass"
        case .extensions: "puzzlepiece.extension.fill"
        case .developer: "chevron.left.forwardslash.chevron.right"
        case .clipboard: "doc.on.clipboard.fill"
        case .snippets: "text.quote"
        case .windows: "rectangle.split.2x1.fill"
        case .screenshot: "camera.viewfinder"
        case .focus: "brain.head.profile"
        case .schedules: "calendar.badge.clock"
        case .calendar: "calendar"
        case .weather: "cloud.sun"
        case .quote: "quote.opening"
        case .habits: "square.grid.3x3.fill"
        case .markets: "chart.line.uptrend.xyaxis"
        case .currency: "dollarsign.arrow.circlepath"
        case .about: "info.circle.fill"
        }
    }
}

@MainActor
@Observable
final class SettingsSelection {
    var page: SettingsPage? = .general
    /// The section a search result points at; the page scrolls to it and lights it up briefly.
    var anchor: String?
    var flash: String?
    /// Bumped on every jump, so picking the same result twice still scrolls.
    var jump = 0

    func go(_ target: SettingsTarget) {
        page = target.page
        anchor = target.anchor
        if target.anchor != nil { jump += 1 }
    }
}

@MainActor
enum SettingsWindow {
    private static var window: NSWindow?
    private static let selection = SettingsSelection()
    /// The live monitor, for the menu bar preview.
    static weak var monitor: Monitor?

    static func show(_ page: SettingsPage?, anchor: String? = nil) {
        if let page { selection.go(SettingsTarget(page: page, anchor: anchor)) }
        if window == nil {
            let controller = NSHostingController(rootView: SettingsView(selection: selection))
            let window = NSWindow(contentViewController: controller)
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
            WindowChrome.apply(window)
            window.isReleasedWhenClosed = false
            window.setContentSize(NSSize(width: 680, height: 500))
            window.center()
            self.window = window
        }
        window?.title = L("Nabız Ayarları", "Nabız Settings")
        // macOS 14+ activates cooperatively: ask the frontmost app to yield, then come forward regardless.
        if let front = NSWorkspace.shared.frontmostApplication, front != NSRunningApplication.current {
            NSRunningApplication.current.activate(from: front, options: [])
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
        window?.orderFrontRegardless()
        // AppKit gives the first text field focus on open; the search field should wait for a click or ⌘F.
        DispatchQueue.main.async { window?.makeFirstResponder(nil) }
    }
}

/// Settings in the System Settings shape: a sidebar of pages, a grouped form on the right. Opaque throughout.
struct SettingsView: View {
    @Bindable var selection: SettingsSelection
    @AppStorage(Prefs.language) private var language = "system"
    @AppStorage("settingsSidebarWidth") private var sidebarWidth = 220.0
    @State private var query = ""

    init(selection: SettingsSelection = SettingsSelection(), query: String = "") {
        self.selection = selection
        _query = State(initialValue: query)
    }

    var body: some View {
        // One bar along the top, level with the window buttons and split like the window below it (as in the AI window).
        UnifiedSplitView(sidebarVisible: .constant(true), sidebarWidth: $sidebarWidth, minWidth: 200, maxWidth: 300) {
            VStack(spacing: 0) {
                SidebarSearchField(text: $query, onMove: move) { if let first = hits.first { open(first) } }
                    .padding(.horizontal, Theme.sidebarInset)
                    .padding(.top, Theme.Spacing.s)
                    .padding(.bottom, Theme.Spacing.s)
                sidebarList
            }
        } detail: {
            ScrollViewReader { proxy in
                VStack(alignment: .leading, spacing: 0) {
                    switch selection.page ?? .general {
                    case .general: GeneralPage()
                    case .appearance: AppearancePage()
                    case .shortcuts: ShortcutsPage()
                    case .maintenance: MaintenancePage()
                    case .menuBar: MenuBarPage()
                    case .panel: PanelPage()
                    case .advice: AdvicePage()
                    case .ai: AIPage()
                    case .aiChat: AIChatPage()
                    case .dictation: DictationPage()
                    case .aiLimits: AILimitsPage()
                    case .mcp: MCPPage()
                    case .launcher: LauncherPage()
                    case .extensions: ExtensionsPage()
                    case .developer: DeveloperPage()
                    case .clipboard: ClipboardPage()
                    case .snippets: SnippetsPage()
                    case .windows: WindowsPage()
                    case .screenshot: ScreenshotPage()
                    case .focus: FocusPage()
                    case .schedules: SchedulesPage()
                    case .calendar: CalendarPage()
                    case .weather: WeatherPage()
                    case .quote: QuotePage()
                    case .habits: HabitsPage()
                    case .markets: MarketsPage()
                    case .currency: CurrencyPage()
                    case .about: AboutPage()
                    }
                }
                .environment(\.settingsFlash, selection.flash)
                .onAppear { if selection.anchor != nil { reveal(proxy) } }
                .onChange(of: selection.jump) { reveal(proxy) }
            }
            .scrollContentBackground(.hidden)
            .scrollIndicators(.never)
            .background(HiddenScrollers().id(selection.page))
        } sidebarBar: {
            EmptyView()
        } detailBar: {
            HStack(spacing: Theme.Spacing.s) {
                Text(verbatim: (selection.page ?? .general).title).font(Theme.bodyStrong).foregroundStyle(Theme.text)
                    .contentTransition(.opacity)
                Spacer()
            }
        }
        .frame(minWidth: 640, minHeight: 460)
        .background(MenuMaterial().ignoresSafeArea())
        .appearanceRoot(opaqueFill: Theme.surface)
        .onChange(of: query) { _, new in
            if new.trimmingCharacters(in: .whitespaces).isEmpty { selection.anchor = nil }
        }
    }

    private var hits: [SettingsHit] { SettingsIndex.search(query) }

    private var current: SettingsTarget {
        SettingsTarget(page: selection.page ?? .general, anchor: selection.anchor)
    }

    private func open(_ hit: SettingsHit) { selection.go(hit.target) }

    /// ↑↓ in the search field walk the results and open each one as they go.
    private func move(_ step: Int) {
        let list = hits
        guard !list.isEmpty else { return }
        let index = list.firstIndex { $0.target == current }.map { $0 + step } ?? (step > 0 ? 0 : list.count - 1)
        open(list[min(max(index, 0), list.count - 1)])
    }

    /// Waits for the page to lay out, scrolls the section to the top and lights it up for a moment.
    private func reveal(_ proxy: ScrollViewProxy) {
        guard let anchor = selection.anchor else { return }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(120))
            withAnimation(.easeInOut(duration: 0.25)) { proxy.scrollTo(anchor, anchor: .top) }
            withAnimation(.easeOut(duration: 0.2)) { selection.flash = anchor }
            try? await Task.sleep(for: .seconds(1.6))
            if selection.flash == anchor { withAnimation(.easeOut(duration: 0.6)) { selection.flash = nil } }
        }
    }

    /// Grouped with small headings while browsing; while searching, pages first and then the settings themselves.
    private var sidebarList: some View {
        List(selection: Binding(get: { current }, set: { if let target = $0 { selection.go(target) } })) {
            if query.trimmingCharacters(in: .whitespaces).isEmpty {
                ForEach(SettingsGroup.allCases) { group in
                    Section {
                        ForEach(group.pages) { SidebarRow(page: $0) }
                    } header: {
                        if let title = group.title {
                            Text(verbatim: title).font(Theme.smallStrong).foregroundStyle(Theme.textMuted)
                        }
                    }
                }
            } else {
                let list = hits
                let pages = list.filter { $0.target.anchor == nil }
                let items = list.filter { $0.target.anchor != nil }
                if list.isEmpty {
                    VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                        Text(L("Sonuç yok", "No results")).font(Theme.body).foregroundStyle(Theme.text)
                        Text(L("Başka bir kelime dene: \"koyu\", \"kısayol\", \"yedek\"…", "Try another word: \"dark\", \"shortcut\", \"backup\"…"))
                            .font(Theme.small).foregroundStyle(Theme.textMuted)
                    }
                    .selectionDisabled()
                }
                if !pages.isEmpty {
                    Section {
                        ForEach(pages) { SidebarRow(page: $0.target.page) }
                    } header: {
                        Text(L("Sayfalar", "Pages")).font(Theme.smallStrong).foregroundStyle(Theme.textMuted)
                    }
                }
                if !items.isEmpty {
                    Section {
                        ForEach(items) { SettingsHitRow(hit: $0, query: query) }
                    } header: {
                        Text(L("Ayarlar · \(items.count)", "Settings · \(items.count)")).font(Theme.smallStrong).foregroundStyle(Theme.textMuted)
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .scrollIndicators(.never)
        .scrollContentBackground(.hidden)
    }
}

// MARK: - Sidebar

/// The sidebar's groups, each under a small heading; About sits alone at the end, like a footer.
enum SettingsGroup: String, CaseIterable, Identifiable {
    case app, bar, ai, tools, tracking, about

    var id: String { rawValue }

    var title: String? {
        switch self {
        case .app: L("Uygulama", "App")
        case .bar: L("Menü çubuğu ve panel", "Menu Bar & Panel")
        case .ai: L("Yapay zekâ", "AI")
        case .tools: L("Araçlar", "Tools")
        case .tracking: L("Takip", "Tracking")
        case .about: nil
        }
    }

    var pages: [SettingsPage] {
        switch self {
        case .app: [.general, .appearance, .shortcuts, .maintenance]
        case .bar: [.menuBar, .panel, .advice]
        case .ai: [.ai, .aiChat, .dictation, .aiLimits, .mcp]
        case .tools: [.launcher, .extensions, .developer, .clipboard, .snippets, .windows, .screenshot, .focus, .schedules]
        case .tracking: [.calendar, .weather, .quote, .habits, .markets, .currency]
        case .about: [.about]
        }
    }
}

struct SidebarRow: View {
    let page: SettingsPage

    var body: some View {
        HStack(spacing: Theme.Spacing.s) {
            Image(systemName: page.symbol)
                .font(Theme.small)
                .foregroundStyle(.white)
                .frame(width: Theme.settingsIcon, height: Theme.settingsIcon)
                .background(Theme.accent, in: RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous))
            Text(page.title).font(Theme.body).lineLimit(1).minimumScaleFactor(0.85)
        }
        .tag(SettingsTarget(page: page, anchor: nil))
    }
}

/// A single setting found by search: its name with the typed letters in bold, and the page it lives on.
struct SettingsHitRow: View {
    let hit: SettingsHit
    let query: String

    var body: some View {
        HStack(spacing: Theme.Spacing.s) {
            Image(systemName: hit.target.page.symbol)
                .font(Theme.small)
                .foregroundStyle(Theme.accent)
                .frame(width: Theme.settingsIcon, height: Theme.settingsIcon)
            VStack(alignment: .leading, spacing: 1) {
                Text(SettingsIndex.highlighted(hit.title, query)).font(Theme.body).lineLimit(1)
                Text(verbatim: hit.target.page.title).font(Theme.small).foregroundStyle(Theme.textMuted).lineLimit(1)
            }
        }
        .tag(hit.target)
    }
}

/// A flat search field for the sidebar: a quiet fill, no shadow or border, lined up with the selection highlight.
/// ⌘F focuses it, ⎋ clears it, ↩ opens the first match, ↑↓ walk the results when `onMove` is given.
struct SidebarSearchField: View {
    @Binding var text: String
    var onMove: ((Int) -> Void)? = nil
    /// Bumped to put the cursor here (⌘K in the AI chat).
    var focusTrigger = 0
    let onSubmit: () -> Void
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: Theme.Spacing.xs + 2) {
            Image(systemName: "magnifyingglass").foregroundStyle(Theme.textMuted)
            TextField(L("Ara", "Search"), text: $text)
                .textFieldStyle(.plain)
                .focused($focused)
                .onSubmit(onSubmit)
                .onExitCommand { text = "" }
                .onChange(of: focusTrigger) { _, _ in focused = true }
                .onKeyPress(.downArrow) {
                    guard let onMove, !text.isEmpty else { return .ignored }
                    onMove(1)
                    return .handled
                }
                .onKeyPress(.upArrow) {
                    guard let onMove, !text.isEmpty else { return .ignored }
                    onMove(-1)
                    return .handled
                }
            if !text.isEmpty {
                Button { text = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.textMuted) }
                    .buttonStyle(.plain)
                    .help(L("Temizle", "Clear"))
            }
        }
        .font(Theme.body)
        .padding(.horizontal, Theme.Spacing.s)
        .frame(height: Theme.sidebarSearch)
        .background(Theme.track, in: RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous)
                .strokeBorder(Theme.accent.opacity(focused ? 0.6 : 0), lineWidth: 1)
        }
        .animation(.easeOut(duration: 0.15), value: focused)
        .background {
            Button("") { focused = true }.keyboardShortcut("f", modifiers: .command).hidden()
        }
    }
}

/// A form section a search result can point at: it carries the result's id for scrolling and lights up when opened.
struct SettingsSection<Content: View, Header: View, Footer: View>: View {
    let id: String
    let content: Content
    let header: Header
    let footer: Footer
    @Environment(\.settingsFlash) private var flash

    init(id: String, content: Content, header: Header, footer: Footer) {
        self.id = id
        self.content = content
        self.header = header
        self.footer = footer
    }

    var body: some View {
        Section {
            // Grouped forms ignore row backgrounds on macOS, so the glow is drawn under each row, out to the card's edges
            // and to the separators, so the rows join into one block. While lit, short rows (a button) span the width.
            content
                .frame(maxWidth: flash == id ? .infinity : nil, alignment: .leading)
                .background {
                    Theme.accent.opacity(flash == id ? 0.2 : 0)
                        .padding(.horizontal, -Theme.Spacing.l)
                        .padding(.vertical, -10.5)
                        .allowsHitTesting(false)
                }
        } header: { header } footer: { footer }
            .id(id)
    }
}

extension SettingsSection where Header == EmptyView, Footer == EmptyView {
    init(_ id: String, @ViewBuilder content: () -> Content) {
        self.init(id: id, content: content(), header: EmptyView(), footer: EmptyView())
    }
}

extension SettingsSection where Footer == EmptyView {
    init(_ id: String, @ViewBuilder content: () -> Content, @ViewBuilder header: () -> Header) {
        self.init(id: id, content: content(), header: header(), footer: EmptyView())
    }
}

extension SettingsSection where Header == EmptyView {
    init(_ id: String, @ViewBuilder content: () -> Content, @ViewBuilder footer: () -> Footer) {
        self.init(id: id, content: content(), header: EmptyView(), footer: footer())
    }
}

extension SettingsSection {
    init(_ id: String, @ViewBuilder content: () -> Content, @ViewBuilder header: () -> Header, @ViewBuilder footer: () -> Footer) {
        self.init(id: id, content: content(), header: header(), footer: footer())
    }
}

extension SettingsSection where Header == Text, Footer == EmptyView {
    init(_ id: String, title: String, @ViewBuilder content: () -> Content) {
        self.init(id: id, content: content(), header: Text(verbatim: title), footer: EmptyView())
    }
}

extension EnvironmentValues {
    @Entry var settingsFlash: String? = nil
}

/// A stepper laid out like System Settings: the name on the left, the value and the arrows on the right.
struct ValueStepper: View {
    let title: String
    let value: String
    @Binding var number: Int
    let range: ClosedRange<Int>
    let step: Int

    init(_ title: String, _ value: String, value number: Binding<Int>, in range: ClosedRange<Int>, step: Int = 1) {
        self.title = title
        self.value = value
        _number = number
        self.range = range
        self.step = step
    }

    var body: some View {
        LabeledContent(title) {
            HStack(spacing: Theme.Spacing.xs) {
                Text(verbatim: value).monospacedDigit()
                Stepper(title, value: $number, in: range, step: step).labelsHidden()
            }
        }
    }
}

/// The first section heading under a page header. A grouped form draws that one small and grey, unlike the
/// rest, so it is styled by hand to match the other headings.
/// A Settings section heading. Plain `Text` headers come out small and muted for the first section and bold for the
/// rest in grouped forms, so every page uses this one.
struct SectionTitle: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(verbatim: text).font(Theme.bodyStrong).foregroundStyle(Theme.text)
            .padding(.top, Theme.Spacing.m)
    }
}

/// A form footer, left-aligned like System Settings.
struct Footnote: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(verbatim: text).font(Theme.small).foregroundStyle(Theme.textMuted)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Theme.formInset)
    }
}

/// The page's title block: its icon tile, title and one line on what it is for. Lined up with the form's cards.
struct PageHeader: View {
    let page: SettingsPage

    var body: some View {
        HStack(spacing: Theme.Spacing.m) {
            Image(systemName: page.symbol)
                .font(Theme.title)
                .foregroundStyle(.white)
                .frame(width: Theme.settingsHeaderIcon, height: Theme.settingsHeaderIcon)
                .background(Theme.accent, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
            VStack(alignment: .leading, spacing: Theme.Spacing.xs / 2) {
                Text(verbatim: page.title).font(Theme.title).foregroundStyle(Theme.text)
                Text(verbatim: page.subtitle).font(Theme.small).foregroundStyle(Theme.textMuted)
            }
            Spacer()
        }
        .padding(.bottom, Theme.Spacing.s)
        .textCase(nil)
    }
}
