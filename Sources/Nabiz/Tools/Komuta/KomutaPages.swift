// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import SwiftUI

// MARK: - Overview

/// The first page: a greeting, four numbers, what needs you, then life, companies and the Mac side by side.
struct KomutaOverview: View {
    let state: KomutaState
    let monitor: Monitor
    @AppStorage(Prefs.calendarEnabled) private var calendarOn = false
    @AppStorage(Prefs.showMarkets) private var showMarkets = true
    @AppStorage(Prefs.watchedMarkets) private var watchedMarkets = ""
    @AppStorage(Prefs.showCurrency) private var showCurrency = true
    @AppStorage(Prefs.baseCurrency) private var base = Prefs.defaultBaseCurrency
    @AppStorage(Prefs.watchedCurrencies) private var watched = "USD,EUR,GBP"
    private let habits = HabitStore.shared
    private let reading = ReadingStore.shared
    private let agenda = CalendarAgenda.shared
    private let limits = AILimitsStore.shared
    private let companies = CompanyStore.shared
    private let actions = PanelActions()

    /// The overview's cards, in the order they fill the columns.
    private enum Card: Hashable { case life, companies, mac, money, ai, projects }

    var body: some View {
        let attention = KomutaAttention.items(monitor)
        let notices = companies.notices
        KomutaScroll {
            ShellPageHeader(symbol: KomutaPage.overview.symbol, title: greeting, subtitle: subtitle(attention.count + notices.count))
            KomutaTiles {
                macTile(attention)
                habitsTile
                calendarTile
                if companies.companies.isEmpty { readingTile } else { companiesTile(notices) }
            }
            if !attention.isEmpty || !notices.isEmpty {
                KomutaCard(L("Dikkat isteyenler", "Needs you"), summary: "\(attention.count + notices.count)", summaryColor: Theme.warning.mark) {
                    ForEach(notices) { notice in
                        PanelRow(icon: .dot(Theme.warning.fill), title: notice.title,
                                 subtitle: companies.company(notice.company)?.name,
                                 action: { state.go(.company(notice.company)) }) { _ in
                            Value(CompanyDates.text(notice.due), color: Theme.warning.mark)
                        }
                    }
                    AdviceSection(monitor: monitor, advice: attention)
                }
            }
            KomutaMasonry(items: cards) { card in
                switch card {
                case .life: lifeCard
                case .companies: companiesCard
                case .mac: macCard
                case .money: moneyCard
                case .ai: aiCard
                case .projects: KomutaCard(L("Projeler", "Projects")) { ProjectSection() }
                }
            }
        }
    }

    private var marketIDs: [String] { showMarkets ? watchedMarkets.split(separator: ",").map(String.init) : [] }
    private var currencyCodes: [String] {
        showCurrency ? watched.split(separator: ",").map(String.init).filter { $0 != base } : []
    }

    /// Life, companies and the Mac always; money, AI and projects when there is something in them.
    private var cards: [Card] {
        var list: [Card] = [.life, .companies, .mac]
        if !marketIDs.isEmpty || !currencyCodes.isEmpty { list.append(.money) }
        if !limits.statuses.isEmpty { list.append(.ai) }
        if !ProjectStore.shared.projects.isEmpty { list.append(.projects) }
        return list
    }

    private var greeting: String {
        switch Calendar.current.component(.hour, from: Date()) {
        case 5..<12: L("Günaydın", "Good morning")
        case 12..<18: L("İyi günler", "Good afternoon")
        case 18..<23: L("İyi akşamlar", "Good evening")
        default: L("İyi geceler", "Good night")
        }
    }

    private func subtitle(_ count: Int) -> String {
        let date = Date().formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Format.locale))
        let need = count == 0 ? L("her şey yolunda", "all is well")
            : L("\(count) şey dikkat istiyor", "\(count) \(count == 1 ? "thing needs" : "things need") you")
        return "\(date) · \(need)"
    }

    // MARK: Tiles

    private func macTile(_ attention: [Advice]) -> some View {
        let worst = attention.map(\.level).max()
        let (word, color): (String, Color) = switch worst {
        case .danger?: (L("Dikkat", "Alert"), Theme.danger)
        case .warning?: (L("Göz at", "Have a look"), Theme.warning.mark)
        default: (L("Yolunda", "All good"), Theme.accent)
        }
        let detail = monitor.system.map {
            L("İşlemci \(Format.percent($0.cpu)) · Bellek \(Format.percent($0.memoryFraction))",
              "CPU \(Format.percent($0.cpu)) · Memory \(Format.percent($0.memoryFraction))")
        } ?? ""
        return StatTile(label: "Mac", value: word, detail: detail, valueColor: color) { state.go(.health) }
    }

    private var habitsTile: some View {
        let done = habits.doneToday(), count = habits.habits.count
        let best = habits.habits.map { HabitDays.streak($0, today: habits.today) }.max() ?? 0
        return StatTile(label: L("Alışkanlıklar", "Habits"),
                        value: count == 0 ? "—" : "\(done) / \(count)",
                        detail: count == 0 ? L("henüz yok", "none yet") : best > 0 ? L("en uzun seri \(best) gün", "best streak \(best) days") : "",
                        valueColor: count > 0 && done == count ? Theme.accent : Theme.text) { state.go(.habits) }
    }

    private var calendarTile: some View {
        let events = agenda.upcoming.filter { Calendar.current.isDateInToday($0.start) || $0.isNow }
        let next = events.first
        let value = !calendarOn || !agenda.authorized ? L("Kapalı", "Off")
            : events.isEmpty ? L("Boş", "Free") : L("\(events.count) etkinlik", "\(events.count) \(events.count == 1 ? "event" : "events")")
        let detail = !calendarOn ? L("Ayarlar'dan açılır", "Turn on in Settings")
            : !agenda.authorized ? L("Takvim izni gerekli", "Needs calendar access")
            : next.map { $0.allDay ? $0.title : "\($0.start.formatted(date: .omitted, time: .shortened)) \($0.title)" } ?? ""
        return StatTile(label: L("Takvim · bugün", "Calendar · today"), value: value, detail: detail) { state.go(.calendar) }
    }

    private var readingTile: some View {
        let plan = reading.active.first
        let value = plan.map { "\(min($0.done + 1, $0.days)) / \($0.days)" } ?? "—"
        let detail = plan == nil ? L("plan yok", "no plan") : reading.readToday ? L("bugün okundu", "read today")
            : plan?.book.map { reading.label($0) } ?? ""
        return StatTile(label: L("Okuma", "Reading"), value: value, detail: detail,
                        valueColor: plan != nil && reading.readToday ? Theme.accent : Theme.text) { state.go(.reading) }
    }

    // MARK: Columns

    private var lifeCard: some View {
        KomutaCard(L("Hayat", "Life")) {
            if habits.habits.isEmpty && reading.active.isEmpty {
                PanelRow(icon: .symbol("plus.circle"), title: L("Alışkanlık ekle…", "Add a habit…"),
                         action: { SettingsWindow.show(.habits) }) { _ in EmptyView() }
            }
            HabitsSection(actions: actions)
            ForEach(reading.active, id: \.family) { plan in
                if let family = plan.book {
                    KomutaReadingRow(family: family)
                }
            }
            if calendarOn, let next = agenda.upcoming.first {
                PanelRow(icon: .dot(next.color), title: next.title,
                         action: { next.meetingURL != nil ? agenda.join(next) : agenda.openInCalendar() }) { _ in
                    Value(CalendarAgenda.timeText(next), color: next.isNow ? Theme.accent : Theme.textMuted)
                }
            }
        }
    }

    /// Each company in a line: the next thing it needs, or how much is open.
    private var companiesCard: some View {
        KomutaCard(L("Şirketler", "Companies")) {
            ForEach(companies.companies) { company in
                let next = company.notices().first
                PanelRow(icon: .symbol("building.2"), title: company.name,
                         subtitle: next?.title ?? L("\(company.products.count) ürün", "\(company.products.count) \(company.products.count == 1 ? "product" : "products")"),
                         action: { state.go(.company(company.id)) }) { _ in
                    if let next {
                        Value(CompanyDates.text(next.due), color: Theme.warning.mark)
                    } else {
                        Value(L("\(company.openTasks.count) iş", "\(company.openTasks.count) to do"))
                    }
                }
            }
            PanelRow(icon: .symbol("plus.circle"), title: L("Şirket ekle…", "Add a company…"), titleColor: Theme.textMuted,
                     action: { state.editing = .newCompany }) { _ in EmptyView() }
        }
    }

    private func companiesTile(_ notices: [CompanyNotice]) -> some View {
        StatTile(label: L("Şirketler", "Companies"),
                 value: notices.isEmpty ? L("Yolunda", "All good") : L("\(notices.count) dikkat", "\(notices.count) to see"),
                 detail: notices.first.map { "\($0.title) · \(CompanyDates.text($0.due))" } ?? L("\(companies.companies.count) şirket", "\(companies.companies.count) companies"),
                 valueColor: notices.isEmpty ? Theme.accent : Theme.warning.mark) {
            if let first = notices.first { state.go(.company(first.company)) } else { state.go(.companies) }
        }
    }

    private var macCard: some View {
        KomutaCard("Mac") {
            if let system = monitor.system {
                PanelRow(icon: .symbol("cpu"), title: L("İşlemci", "Processor"), action: { state.go(.apps) }) { _ in
                    Value(Format.percent(system.cpu))
                }
                PanelRow(icon: .symbol("memorychip"), title: L("Bellek", "Memory"), action: { state.go(.apps) }) { _ in
                    Value(Format.usage(system.memoryUsed, of: system.memoryTotal))
                }
                if let free = system.diskFree {
                    PanelRow(icon: .symbol("internaldrive"), title: "Disk", action: { state.go(.health) }) { _ in
                        Value(L("\(Format.bytes(free)) boş", "\(Format.bytes(free)) free"))
                    }
                }
            }
            if let battery = monitor.battery {
                PanelRow(icon: .symbol(battery.charging ? "battery.100.bolt" : "battery.75"), title: L("Pil", "Battery"),
                         action: { state.go(.health) }) { _ in
                    Value(Format.percent(Double(battery.percent) / 100), color: battery.percent <= 15 && !battery.plugged ? Theme.warning.mark : Theme.textMuted)
                }
            }
            if let containers = monitor.dockerContainers {
                PanelRow(icon: .symbol("shippingbox"), title: "Docker", action: { state.go(.developer) }) { _ in
                    Value(L("\(containers) çalışıyor", "\(containers) running"))
                }
            }
        }
    }

    private var moneyCard: some View {
        KomutaCard(L("Para", "Money")) {
            if !marketIDs.isEmpty { MarketsSection(ids: marketIDs, actions: actions) }
            if !currencyCodes.isEmpty { CurrencySection(codes: currencyCodes, base: base, actions: actions) }
        }
    }

    /// Each AI account's main limit in one line; the page has the rest.
    private var aiCard: some View {
        KomutaCard(L("Yapay zekâ", "AI")) {
            ForEach(limits.statuses) { status in
                let limit = status.limits.first(where: \.primary) ?? status.limits.first
                PanelRow(icon: .symbol("sparkles"), title: status.provider.name,
                         subtitle: [limits.label(status), limit?.label].compactMap { $0 }.joined(separator: " · "),
                         action: { state.go(.ai) }) { _ in
                    if let limit {
                        Value(Format.percent(limit.used), color: limit.used >= 0.8 ? Theme.warning.mark : Theme.textMuted)
                    }
                }
            }
        }
    }
}

/// A reading plan in one line: today's portion, the day it's on; Read and Done on hover.
private struct KomutaReadingRow: View {
    let family: BookID.Family
    private let reading = ReadingStore.shared

    var body: some View {
        let read = reading.readToday(family)
        PanelRow(icon: .symbol("book"), title: family.title, subtitle: reading.label(family), hoverable: true,
                 action: { ReaderWindow.show(.today(family)) }) { hovering in
            if hovering {
                HStack(spacing: Theme.Spacing.m) {
                    InlineButton(L("Oku", "Read")) { ReaderWindow.show(.today(family)) }
                    if !read { InlineButton(L("Okudum", "Done")) { reading.markRead(family) } }
                }
            } else {
                Value(reading.progress(family), color: read ? Theme.accent : Theme.textMuted)
            }
        }
    }
}

// MARK: - Life

struct KomutaHabitsPage: View {
    private let store = HabitStore.shared
    @State private var width: CGFloat = 0

    var body: some View {
        KomutaScroll {
            ShellPageHeader(symbol: KomutaPage.habits.symbol, title: KomutaPage.habits.title, subtitle: KomutaPage.habits.subtitle)
            if store.habits.isEmpty {
                KomutaEmpty(symbol: "square.grid.3x3", title: L("Henüz alışkanlık yok", "No habits yet"),
                            text: L("Her gün yapmak istediğin bir şey ekle; yaptığın günler burada dolar.",
                                    "Add something you want to do every day; the days you do it fill in here."),
                            button: L("Alışkanlık ekle…", "Add a habit…")) { SettingsWindow.show(.habits) }
            } else {
                KomutaCard(L("Bugün", "Today"), summary: "\(store.doneToday())/\(store.habits.count)") {
                    HabitsSection(actions: PanelActions())
                    PanelRow(icon: .symbol("slider.horizontal.3"), title: L("Alışkanlıkları düzenle…", "Edit habits…"),
                             titleColor: Theme.textMuted, action: { SettingsWindow.show(.habits) }) { _ in EmptyView() }
                }
                VStack(alignment: .leading, spacing: Theme.Spacing.xl) {
                    ForEach(store.habits) { habit in
                        KomutaCard(habit.goal > 1 ? "\(habit.title) · \(L("günde \(habit.goal)", "\(habit.goal) a day"))" : habit.title,
                                   summary: streakLine(habit)) {
                            VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                                HabitGrid(habit: habit, weeks: weeks)
                                if habit.goal > 1 { HabitLegend() }
                            }
                            .padding(.horizontal, Theme.Spacing.m)
                            .padding(.vertical, Theme.Spacing.s)
                        }
                    }
                }
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            }
        }
    }

    /// As many weeks as fit in the card, up to a year.
    private var weeks: Int {
        let room = width - Theme.Spacing.m * 2 - HabitGrid.labelColumn
        return min(53, max(8, Int(room / (Theme.dayCell + Theme.dayGap))))
    }

    private func streakLine(_ habit: Habit) -> String {
        let streak = HabitDays.streak(habit, today: store.today), longest = HabitDays.longest(habit), total = HabitDays.total(habit)
        return L("Seri \(streak) · En uzun \(longest) · Toplam \(total) gün", "Streak \(streak) · Longest \(longest) · \(total) days in all")
    }
}

struct KomutaCalendarPage: View {
    @AppStorage(Prefs.calendarEnabled) private var calendarOn = false
    private let agenda = CalendarAgenda.shared

    var body: some View {
        KomutaScroll {
            ShellPageHeader(symbol: KomutaPage.calendar.symbol, title: KomutaPage.calendar.title, subtitle: KomutaPage.calendar.subtitle)
            if !calendarOn || !agenda.authorized {
                KomutaEmpty(symbol: "calendar", title: L("Takvim kapalı", "Calendar is off"),
                            text: L("Takvimini açınca bugünkü ve yaklaşan etkinliklerin burada ve genel bakışta görünür.",
                                    "Turn on the calendar to see today's and upcoming events here and in the overview."),
                            button: L("Takvimi aç…", "Turn on the calendar…")) { SettingsWindow.show(.calendar) }
            } else {
                let days = Dictionary(grouping: agenda.events(days: 7)) { Calendar.current.startOfDay(for: $0.start) }
                if days.isEmpty {
                    KomutaEmpty(symbol: "calendar", title: L("Önümüzdeki hafta boş", "The week ahead is free"),
                                text: L("Yedi gün içinde etkinlik yok.", "No events in the next seven days."))
                }
                KomutaMasonry(items: days.keys.sorted(), most: 3) { day in
                    KomutaCard(dayTitle(day)) {
                        ForEach(days[day] ?? []) { event in
                            PanelRow(icon: .dot(event.color), title: event.title, subtitle: event.calendar,
                                     action: { event.meetingURL != nil ? agenda.join(event) : agenda.openInCalendar() }) { hovering in
                                if hovering && event.meetingURL != nil {
                                    Value(L("Katıl", "Join"), color: Palette.green.mark)
                                } else {
                                    Value(event.allDay ? L("Tüm gün", "All day") : event.start.formatted(date: .omitted, time: .shortened),
                                          color: event.isNow ? Theme.accent : Theme.textMuted)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private func dayTitle(_ day: Date) -> String {
        if Calendar.current.isDateInToday(day) { return L("Bugün", "Today") }
        if Calendar.current.isDateInTomorrow(day) { return L("Yarın", "Tomorrow") }
        return day.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Format.locale))
    }
}

// MARK: - Mac

struct KomutaHealthPage: View {
    let monitor: Monitor

    var body: some View {
        let advice = monitor.advice
        KomutaScroll {
            ShellPageHeader(symbol: KomutaPage.health.symbol, title: KomutaPage.health.title, subtitle: uptime)
            KomutaCard { MetersView(monitor: monitor, header: false) }
            KomutaMasonry(items: advice.isEmpty ? ["status"] : ["status", "advice"], most: 2) { card in
                if card == "status" {
                    KomutaCard(L("Durum", "Status")) { StatusSection(monitor: monitor) }
                } else {
                    KomutaCard(L("Öneriler", "Suggestions"), summary: "\(advice.count)", summaryColor: Theme.warning.mark) {
                        AdviceSection(monitor: monitor, advice: advice)
                    }
                }
            }
        }
    }

    private var uptime: String {
        guard let boot = monitor.system?.bootDate else { return KomutaPage.health.subtitle }
        let text = Format.uptime(since: boot)
        return text.prefix(1).uppercased() + text.dropFirst()
    }
}

struct KomutaAppsPage: View {
    let monitor: Monitor

    var body: some View {
        KomutaScroll {
            ShellPageHeader(symbol: KomutaPage.apps.symbol, title: KomutaPage.apps.title, subtitle: KomutaPage.apps.subtitle)
            KomutaMasonry(items: [SortKey.memory, .cpu], most: 2) { key in
                KomutaCard(key == .memory ? L("En çok bellek", "Top memory") : L("En çok işlemci", "Top CPU")) {
                    ForEach(monitor.top(by: key, count: 12)) {
                        AppRow(group: $0, value: key == .memory ? Format.bytes($0.memory) : Format.percent($0.cpu), monitor: monitor)
                    }
                }
            }
        }
    }
}

struct KomutaDeveloperPage: View {
    let monitor: Monitor
    private let projects = ProjectStore.shared
    private let docker = DockerStore.shared

    var body: some View {
        KomutaScroll {
            ShellPageHeader(symbol: KomutaPage.developer.symbol, title: KomutaPage.developer.title, subtitle: KomutaPage.developer.subtitle)
            KomutaMasonry(items: cards, most: 3) { card in
                switch card {
                case "projects": KomutaCard(L("Projeler", "Projects"), summary: unpushed.text, summaryColor: unpushed.color) { ProjectSection() }
                case "docker": KomutaCard("Docker", summary: docker.summary) { DockerSection() }
                default: KomutaCard("Claude Code") { ClaudeSessionSection() }
                }
            }
            if projects.projects.isEmpty && docker.groups.isEmpty && ClaudeSessionStore.shared.sessions.isEmpty {
                KomutaEmpty(symbol: "hammer", title: L("Görünecek bir şey yok", "Nothing to show"),
                            text: L("Kod klasörlerin, Docker ve Claude Code oturumları burada görünür.",
                                    "Your code folders, Docker and Claude Code sessions show here."))
            }
        }
    }

    private var cards: [String] {
        var list: [String] = []
        if !projects.projects.isEmpty { list.append("projects") }
        if !docker.groups.isEmpty { list.append("docker") }
        if !ClaudeSessionStore.shared.sessions.isEmpty { list.append("claude") }
        return list
    }

    private var unpushed: (text: String, color: Color) {
        let count = projects.projects.filter { $0.ahead > 0 }.count
        return count > 0 ? (L("\(count) gönderilmedi", "\(count) not pushed"), Theme.warning.mark) : ("", Theme.textMuted)
    }
}

// MARK: - Money and AI

struct KomutaMarketsPage: View {
    @AppStorage(Prefs.watchedMarkets) private var watchedMarkets = ""
    @AppStorage(Prefs.hyperliquidAddress) private var address = ""
    @AppStorage(Prefs.baseCurrency) private var base = Prefs.defaultBaseCurrency
    @AppStorage(Prefs.watchedCurrencies) private var watched = "USD,EUR,GBP"
    private let actions = PanelActions()

    var body: some View {
        let ids = watchedMarkets.split(separator: ",").map(String.init)
        let codes = watched.split(separator: ",").map(String.init).filter { $0 != base }
        KomutaScroll {
            ShellPageHeader(symbol: KomutaPage.markets.symbol, title: KomutaPage.markets.title, subtitle: KomutaPage.markets.subtitle)
            KomutaMasonry(items: ["markets"] + (codes.isEmpty ? [] : ["rates"]) + (address.isEmpty ? [] : ["positions"]), most: 3) { card in
                switch card {
                case "markets": KomutaCard(L("Piyasalar", "Markets")) { MarketsSection(ids: ids, actions: actions) }
                case "rates": KomutaCard(L("Döviz", "Exchange rates")) { CurrencySection(codes: codes, base: base, actions: actions) }
                default: KomutaCard(L("Pozisyonlar", "Positions")) { PositionsSection(actions: actions) }
                }
            }
        }
    }
}

struct KomutaAIPage: View {
    var body: some View {
        KomutaScroll {
            ShellPageHeader(symbol: KomutaPage.ai.symbol, title: KomutaPage.ai.title, subtitle: KomutaPage.ai.subtitle)
            KomutaMasonry(items: ClaudeSessionStore.shared.sessions.isEmpty ? ["limits"] : ["limits", "claude"], most: 2) { card in
                if card == "limits" {
                    KomutaCard(L("Abonelikler", "Subscriptions")) { AISection(actions: PanelActions()) }
                } else {
                    KomutaCard("Claude Code") { ClaudeSessionSection() }
                }
            }
        }
    }
}
