// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import SwiftUI

// MARK: - Overview

/// The first page: a greeting, the day's brief and what needs you, then life, companies, the Mac, money, AI and
/// projects side by side, each card shown or hidden and in the order you choose. The Mac has no group in the
/// sidebar, so its card here is the way to its pages.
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
    private let projects = ProjectStore.shared
    private let actions = PanelActions()
    private let sheets = KomutaSheets.shared
    private var layout = OverviewLayoutStore()

    var body: some View {
        let attention = KomutaAttention.items(monitor)
        let notices = companies.notices
        let todos = NoteStore.shared.dueTodos()
        let count = attention.count + notices.count + todos.count
        KomutaScroll {
            ShellPageHeader(symbol: KomutaPage.overview.symbol, title: greeting, subtitle: subtitle(count))
            if layout.isShown(.brief) {
                KomutaBriefBox(monitor: monitor).overviewCardMenu(.brief)
            }
            if layout.isShown(.tools) {
                KomutaQuickTools(state: state).overviewCardMenu(.tools)
            }
            if layout.isShown(.glance) {
                KomutaTiles {
                    macTile(attention)
                    habitsTile
                    todayTile(todos)
                    if companies.companies.isEmpty { readingTile } else { companiesTile(notices) }
                }
                .overviewCardMenu(.glance)
            }
            if count > 0, layout.isShown(.attention) {
                KomutaCard(L("Dikkat isteyenler", "Needs you"), summary: "\(count)", summaryColor: Theme.warning.mark) {
                    ForEach(todos.prefix(5), id: \.todo.id) { item in
                        PanelRow(icon: .symbol("circle"), title: item.meta.title, subtitle: item.todo.noteTitle,
                                 action: { TodoPageState.shared.filter = .today; state.go(.todos) }) { _ in
                            Value(TodoDates.text(item.meta) ?? "", color: TodoDates.overdue(item.meta) ? Theme.danger : Theme.warning.mark)
                        }
                    }
                    if todos.count > 5 {
                        PanelRow(icon: .symbol("ellipsis.circle"), title: L("\(todos.count - 5) iş daha", "\(todos.count - 5) more to do"),
                                 titleColor: Theme.textMuted, action: { TodoPageState.shared.filter = .today; state.go(.todos) }) { _ in EmptyView() }
                    }
                    ForEach(notices) { notice in
                        PanelRow(icon: .dot(Theme.warning.fill), title: notice.title,
                                 subtitle: companies.company(notice.company)?.name,
                                 action: { state.go(.company(notice.company)) }) { _ in
                            Value(CompanyDates.text(notice.due), color: Theme.warning.mark)
                        }
                    }
                    AdviceSection(monitor: monitor, advice: attention)
                }
                .overviewCardMenu(.attention)
            }
            KomutaMasonry(items: cards) { card in
                Group {
                    switch card {
                    case .life: lifeCard
                    case .companies: companiesCard
                    case .mac: macCard(attention)
                    case .money: moneyCard
                    case .ai: aiCard
                    case .projects: projectsCard
                    default: EmptyView()
                    }
                }
                .overviewCardMenu(card)
            }
            Button { sheets.overview = true } label: {
                Label(L("Genel bakışı düzenle…", "Edit the overview…"), systemImage: "slider.horizontal.3")
                    .font(Theme.small).foregroundStyle(Theme.textMuted)
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity)
        }
    }

    private var marketIDs: [String] { showMarkets ? watchedMarkets.split(separator: ",").map(String.init) : [] }
    private var currencyCodes: [String] {
        showCurrency ? watched.split(separator: ",").map(String.init).filter { $0 != base } : []
    }

    /// The calendar can be read: switched on and allowed.
    private var calendarReady: Bool { calendarOn && agenda.authorized }

    /// The cards you keep, in your order; money, AI and projects only when there is something in them.
    private var cards: [OverviewCard] {
        layout.layout.shown.filter { card in
            switch card {
            case .money: !marketIDs.isEmpty || !currencyCodes.isEmpty
            case .ai: !limits.statuses.isEmpty
            case .projects: !projects.projects.isEmpty
            default: true
            }
        }
    }

    private var greeting: String {
        switch Calendar.current.component(.hour, from: Date()) {
        case 5..<12: L("Günaydın", "Good morning")
        case 12..<18: L("İyi günler", "Good afternoon")
        case 18..<23: L("İyi akşamlar", "Good evening")
        default: L("İyi geceler", "Good night")
        }
    }

    /// "1 Aralık Salı"; without the brief, how many things need you after it.
    private func subtitle(_ count: Int) -> String {
        let date = Date().formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Format.locale))
        if layout.isShown(.brief) { return date }
        let need = count == 0 ? L("her şey yolunda", "all is well")
            : L("\(count) şey dikkat istiyor", "\(count) \(count == 1 ? "thing needs" : "things need") you")
        return "\(date) · \(need)"
    }

    // MARK: Tiles

    /// "All good", "Have a look" or "Alert", from the worst thing the Mac reports about itself.
    private func macStatus(_ attention: [Advice]) -> (word: String, color: Color) {
        switch attention.filter(\.kind.isAboutMac).map(\.level).max() {
        case .danger?: (L("Dikkat", "Alert"), Theme.danger)
        case .warning?: (L("Göz at", "Have a look"), Theme.warning.mark)
        default: (L("Yolunda", "All good"), Theme.accent)
        }
    }

    private func macTile(_ attention: [Advice]) -> some View {
        let status = macStatus(attention)
        let detail = monitor.system.map {
            L("İşlemci \(Format.percent($0.cpu)) · Bellek \(Format.percent($0.memoryFraction))",
              "CPU \(Format.percent($0.cpu)) · Memory \(Format.percent($0.memoryFraction))")
        } ?? ""
        return StatTile(label: "Mac", value: status.word, detail: detail, valueColor: status.color) { state.go(.health) }
    }

    private var habitsTile: some View {
        let done = habits.doneToday(), count = habits.habits.count
        let left = habits.habits.filter { !$0.done(on: habits.today) }.map(\.title)
        let best = habits.habits.map { HabitDays.streak($0, today: habits.today) }.max() ?? 0
        let detail = count == 0 ? L("henüz yok", "none yet")
            : left.isEmpty ? (best > 0 ? L("hepsi tamam · en uzun seri \(best) gün", "all done · best streak \(best) days") : L("hepsi tamam", "all done"))
            : L("kalan: ", "left: ") + left.joined(separator: ", ")
        return StatTile(label: L("Alışkanlıklar", "Habits"), value: count == 0 ? "—" : "\(done) / \(count)", detail: detail,
                        valueColor: count > 0 && done == count ? Theme.accent : Theme.text) { state.go(.habits) }
    }

    /// Today: the to-dos due (late ones count) and, with the calendar on, the events still to come.
    private func todayTile(_ todos: [(todo: NoteTodo, meta: TodoMeta)]) -> some View {
        let events = calendarReady ? agenda.upcoming.filter { Calendar.current.isDateInToday($0.start) || $0.isNow } : []
        let late = todos.contains { TodoDates.overdue($0.meta) }
        var parts: [String] = []
        if !todos.isEmpty { parts.append(L("\(todos.count) iş", "\(todos.count) to do")) }
        if !events.isEmpty { parts.append(L("\(events.count) etkinlik", "\(events.count) \(events.count == 1 ? "event" : "events")")) }
        let next = events.first.map { $0.allDay ? $0.title : "\($0.start.formatted(date: .omitted, time: .shortened)) \($0.title)" }
        let detail = next ?? todos.first?.meta.title ?? L("bugün için bir şey yok", "nothing for today")
        return StatTile(label: L("Bugün", "Today"), value: parts.isEmpty ? L("Boş", "Free") : parts.joined(separator: " · "), detail: detail,
                        valueColor: late ? Theme.danger : parts.isEmpty ? Theme.accent : Theme.text) {
            if todos.isEmpty && !events.isEmpty {
                state.go(.calendar)
            } else {
                TodoPageState.shared.filter = .today
                state.go(.todos)
            }
        }
    }

    private var readingTile: some View {
        let plan = reading.active.first
        let value = plan.map { "\(min($0.done + 1, $0.days)) / \($0.days)" } ?? "—"
        let detail = plan == nil ? L("plan yok", "no plan") : reading.readToday ? L("bugün okundu", "read today")
            : plan?.book.map { reading.label($0) } ?? ""
        return StatTile(label: L("Okuma", "Reading"), value: value, detail: detail,
                        valueColor: plan != nil && reading.readToday ? Theme.accent : Theme.text) { state.go(.reading) }
    }

    private func companiesTile(_ notices: [CompanyNotice]) -> some View {
        StatTile(label: L("Şirketler", "Companies"),
                 value: notices.isEmpty ? L("Yolunda", "All good") : L("\(notices.count) dikkat", "\(notices.count) to see"),
                 detail: notices.first.map { "\($0.title) · \(CompanyDates.text($0.due))" } ?? L("\(companies.companies.count) şirket", "\(companies.companies.count) companies"),
                 valueColor: notices.isEmpty ? Theme.accent : Theme.warning.mark) {
            if let first = notices.first { state.go(.company(first.company)) } else { state.go(.companies) }
        }
    }

    // MARK: Columns

    private var lifeCard: some View {
        let summary = HabitsSection.summary(habits)
        return KomutaCard(L("Hayat", "Life"), summary: habits.habits.isEmpty ? nil : summary.text, summaryColor: summary.color) {
            if habits.habits.isEmpty && reading.active.isEmpty {
                PanelRow(icon: .symbol("plus.circle"), title: L("Alışkanlık ekle…", "Add a habit…"), titleColor: Theme.textMuted,
                         action: { sheets.habit = .new }) { _ in EmptyView() }
            }
            ForEach(habits.habits) { KomutaHabitRow(habit: $0) { sheets.habit = $0 } }
            ForEach(reading.active, id: \.family) { plan in
                if let family = plan.book {
                    KomutaReadingRow(family: family)
                }
            }
            wellbeingRow
            if calendarReady, let next = agenda.upcoming.first {
                PanelRow(icon: .dot(next.color), title: next.title,
                         action: { next.meetingURL != nil ? agenda.join(next) : agenda.openInCalendar() }) { _ in
                    Value(CalendarAgenda.timeText(next), color: next.isNow ? Theme.accent : Theme.textMuted)
                }
            }
            // Reports have no sidebar group: the week's report opens from here.
            PanelRow(icon: .symbol(KomutaPage.weekly.symbol), title: L("Haftalık rapor…", "Weekly report…"), titleColor: Theme.textMuted,
                     action: { state.go(.weekly) }) { _ in EmptyView() }
        }
    }

    /// Health in a line: time at the screen today, the water, and the stretch you're in when it's long.
    private var wellbeingRow: some View {
        let screen = ScreenTime.shared
        let minutes = screen.minutes(on: Date())
        let glasses = LifeStore.shared.water[HabitDays.key(Date())] ?? 0, goal = WellbeingPrefs.waterGoal
        let stretch = screen.currentStretch() ?? 0
        let long = stretch >= WellbeingPrefs.breakMinutes
        return PanelRow(icon: .symbol(KomutaPage.wellbeing.symbol), title: KomutaPage.wellbeing.title,
                        subtitle: L("ekranda ", "at the screen ") + ScreenTimeMath.duration(minutes)
                            + (long ? L(" · \(stretch) dk aralıksız", " · \(stretch) min straight") : ""),
                        hoverable: true, action: { state.go(.wellbeing) }) { hovering in
            if hovering {
                InlineButton(L("Su +1", "Water +1")) { LifeStore.shared.addWater(1) }
            } else {
                Value(L("su \(glasses)/\(goal)", "water \(glasses)/\(goal)"), color: long ? Theme.warning.mark : glasses >= goal ? Theme.accent : Theme.textMuted)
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

    /// The Mac at a glance, each line opening the page with the rest: Health, Apps, Developer and History.
    private func macCard(_ attention: [Advice]) -> some View {
        let status = macStatus(attention)
        return KomutaCard("Mac", summary: status.word, summaryColor: status.color) {
            if let system = monitor.system {
                PanelRow(icon: .symbol("cpu"), title: L("İşlemci", "Processor"), action: { state.go(.apps) }) { _ in
                    Value(Format.percent(system.cpu))
                }
                PanelRow(icon: .symbol("memorychip"), title: L("Bellek", "Memory"), action: { state.go(.apps) }) { _ in
                    Value(Format.usage(system.memoryUsed, of: system.memoryTotal))
                }
                // Docker has its own line below, so the app named here is the busiest of the rest.
                if let top = monitor.top(by: .memory, count: 3).first(where: { monitor.dockerContainers == nil || $0.kind != .virtualMachine }) {
                    PanelRow(icon: .symbol("macwindow"), title: top.name, subtitle: L("en çok bellek", "most memory"),
                             action: { state.go(.apps) }) { _ in
                        Value(Format.bytes(top.memory))
                    }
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
            PanelRow(icon: .symbol(KomutaPage.history.symbol), title: KomutaPage.history.title,
                     subtitle: L("son saat, gün ve hafta", "the last hour, day and week"), titleColor: Theme.textMuted,
                     action: { state.go(.history) }) { _ in EmptyView() }
        }
    }

    private var moneyCard: some View {
        KomutaCard(L("Para", "Money")) {
            if !marketIDs.isEmpty { MarketsSection(ids: marketIDs, actions: actions) { sheets.markets = true } }
            if !currencyCodes.isEmpty { CurrencySection(codes: currencyCodes, base: base, actions: actions) }
            // Money has no sidebar group: its page (with positions) opens from here.
            PanelRow(icon: .symbol(KomutaPage.markets.symbol), title: L("Piyasalar…", "Markets…"), titleColor: Theme.textMuted,
                     action: { state.go(.markets) }) { _ in EmptyView() }
        }
    }

    /// Each AI account's main limit in one line; a click opens the chat's limits, which have the rest.
    private var aiCard: some View {
        KomutaCard(L("Yapay zekâ", "AI")) {
            ForEach(limits.statuses) { status in
                let limit = status.limits.first(where: \.primary) ?? status.limits.first
                PanelRow(icon: .symbol("sparkles"), title: status.provider.name, subtitle: limits.label(status).map(Self.shortAccount),
                         action: { AIChatWindow.showLimits() }) { _ in
                    if let limit {
                        Value(Format.percent(limit.used), color: limit.used >= 0.8 ? Theme.warning.mark : Theme.textMuted)
                    }
                }
            }
        }
    }

    /// An account told apart by a word, not a whole e-mail: "ata@finqt.com" → "ata".
    static func shortAccount(_ label: String) -> String {
        label.split(separator: "@").first.map(String.init) ?? label
    }

    /// The code folders with something waiting (changes, commits to push or pull); the clean ones stay out.
    /// Developer has Docker and the rest.
    private var projectsCard: some View {
        let waiting = projects.projects.filter { $0.ahead > 0 }.count
        let busy: (Project) -> Bool = { $0.changes > 0 || $0.ahead > 0 || $0.behind > 0 }
        return KomutaCard(L("Projeler", "Projects"), summary: waiting > 0 ? L("\(waiting) gönderilmedi", "\(waiting) not pushed") : nil,
                          summaryColor: Theme.warning.mark) {
            if projects.projects.contains(where: busy) {
                ProjectSection(include: busy)
            } else {
                PanelRow(icon: .symbol("checkmark.circle"), title: L("Hepsi temiz", "All clean"), titleColor: Theme.textMuted) { _ in EmptyView() }
            }
            PanelRow(icon: .symbol(KomutaPage.developer.symbol), title: L("Geliştirici…", "Developer…"), titleColor: Theme.textMuted,
                     action: { state.go(.developer) }) { _ in EmptyView() }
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

struct KomutaHabitsSection: View {
    private let store = HabitStore.shared
    private let sheets = KomutaSheets.shared

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.m) {
                Text(L("Alışkanlıklar", "Habits")).font(Theme.bodyStrong).foregroundStyle(Theme.text)
                Spacer(minLength: 0)
                // ⌘N adds one, as it adds a note or a to-do on their pages.
                Button(L("Alışkanlık ekle…", "Add a habit…")) { sheets.habit = .new }
                    .keyboardShortcut("n", modifiers: .command)
                    .help(L("Alışkanlık ekle (⌘N)", "Add a habit (⌘N)"))
            }
            .padding(.horizontal, Theme.formInset)
            if store.habits.isEmpty {
                Text(L("Spor, yürüyüş, kitap… her gün yapmak istediğin bir şey ekle; yaptığın günler burada dolar.",
                       "Sport, a walk, a book… add something you want to do every day; the days you do it fill in here."))
                    .font(Theme.small).foregroundStyle(Theme.textMuted)
                    .padding(.horizontal, Theme.formInset)
            } else {
                // One card a habit: today's line on top, its year under it. A wide window sets them side by side,
                // as many as fit a whole year; a narrow one stacks them and shows fewer weeks.
                KomutaMasonry(items: store.habits.map(\.id), most: 3, column: HabitGrid.yearCardWidth) { id in
                    if let habit = store.habits.first(where: { $0.id == id }) {
                        HabitYearCard(habit: habit, stats: statsLine(habit)) { sheets.habit = habit }
                    }
                }
                .task {
                    store.refreshDay()
                    store.scheduleReminder()
                }
            }
        }
    }


    /// "Streak 4 · Longest 12 · Last 30 days 80% · 41 days in all".
    private func statsLine(_ habit: Habit) -> String {
        let streak = HabitDays.streak(habit, today: store.today), longest = HabitDays.longest(habit), total = HabitDays.total(habit)
        var parts = [L("Seri \(streak)", "Streak \(streak)"), L("En uzun \(longest)", "Longest \(longest)")]
        if let rate = HabitDays.rate(habit, today: store.today) { parts.append(L("30 günde %\(rate)", "\(rate)% of 30 days")) }
        parts.append(L("Toplam \(total) gün", "\(total) days in all"))
        return parts.joined(separator: " · ")
    }
}

/// A habit's card on the Habits page: today's line (tick it, its streak, the week) and the year under it.
private struct HabitYearCard: View {
    let habit: Habit
    let stats: String
    let edit: () -> Void
    /// Weeks that fit this card: kept as a count, so resizing redraws the year only when it changes.
    @State private var weeks = 8

    var body: some View {
        KomutaCard(habit.goal > 1 ? "\(habit.title) · \(L("günde \(habit.goal)", "\(habit.goal) a day"))" : habit.title, summary: stats) {
            KomutaHabitRow(habit: habit, title: L("Bugün", "Today")) { _ in edit() }
            HabitGrid(habit: habit, weeks: weeks)
                .fixedSize()
                .frame(maxWidth: .infinity)
                .padding(.horizontal, Theme.Spacing.m)
                .padding(.vertical, Theme.Spacing.s)
        }
        // The width is read off the main thread; the weeks are worked out on it, where the grid's sizes live.
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { weeks = HabitGrid.weeks(fitting: $0) }
        .contextMenu { HabitMenu(habit: habit, edit: edit) }
    }
}

/// A habit on Komuta's Today card: a click does it (or takes it back once done), so the page you're already on isn't
/// opened again as the panel's row would. Hover shows +1 and Undo; otherwise the last seven days.
/// A habit's right-click menu: edit it, or move it up or down the list.
private struct HabitMenu: View {
    let habit: Habit
    let edit: () -> Void
    private let store = HabitStore.shared

    var body: some View {
        Button(L("Düzenle…", "Edit…"), systemImage: "pencil", action: edit)
        Divider()
        Button(L("Yukarı taşı", "Move up"), systemImage: "arrow.up") { store.move(habit.id, by: -1) }
            .disabled(store.habits.first?.id == habit.id)
        Button(L("Aşağı taşı", "Move down"), systemImage: "arrow.down") { store.move(habit.id, by: 1) }
            .disabled(store.habits.last?.id == habit.id)
    }
}

private struct KomutaHabitRow: View {
    let habit: Habit
    /// Opens the habit in Komuta's sheet: Edit on hover and in the right-click menu.
    /// The line's name: the habit's, or "Today" inside the habit's own card.
    var title: String?
    let edit: (Habit) -> Void
    private let store = HabitStore.shared

    var body: some View {
        let count = habit.count(on: store.today)
        let done = habit.done(on: store.today)
        PanelRow(icon: .symbol(done ? "checkmark.circle.fill" : habit.symbol), title: title ?? habit.title,
                 subtitle: subtitle(count: count, done: done), action: { toggle(done: done) }) { hovering in
            if hovering {
                HStack(spacing: Theme.Spacing.m) {
                    if !done { InlineButton(habit.goal > 1 ? "+1" : L("Yaptım", "Done")) { store.tick(habit.id) } }
                    if store.canUndo(habit) { InlineButton(L("Geri al", "Undo")) { store.untick(habit.id) } }
                    InlineButton(L("Düzenle", "Edit")) { edit(habit) }
                }
            } else {
                WeekStrip(habit: habit, today: store.today)
            }
        }
        .contextMenu { HabitMenu(habit: habit) { edit(habit) } }
        .accessibilityValue(done ? L("yapıldı", "done") : L("yapılmadı", "not done"))
    }

    /// Not done: one more. Done once a day: back to none. Done several times: left alone, Undo takes one back.
    private func toggle(done: Bool) {
        if !done {
            store.tick(habit.id)
        } else if habit.goal == 1, store.canUndo(habit) {
            store.untick(habit.id)
        }
    }

    /// "Done · 5 days in a row", "3/8 · 5 days in a row".
    private func subtitle(count: Int, done: Bool) -> String {
        var parts: [String] = []
        if done {
            parts.append(L("Yapıldı", "Done"))
        } else if habit.goal > 1 {
            parts.append("\(count)/\(habit.goal)")
        }
        let streak = HabitDays.streak(habit, today: store.today)
        if streak > 0 { parts.append(L("\(streak) gün üst üste", "\(streak) \(streak == 1 ? "day" : "days") in a row")) }
        return parts.joined(separator: " · ")
    }
}

// MARK: - Mac

struct KomutaHealthPage: View {
    let monitor: Monitor

    var body: some View {
        let advice = monitor.advice
        KomutaScroll {
            ShellPageHeader(symbol: KomutaPage.health.symbol, title: KomutaPage.health.title, subtitle: uptime)
            KomutaCard { MetersView(monitor: monitor, header: false, market: false) }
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
                // What rounds to 0% isn't using the processor: those rows only push the busy ones apart.
                let list = monitor.top(by: key, count: 12).filter { key == .memory || $0.cpu >= 0.005 }
                KomutaCard(key == .memory ? L("En çok bellek", "Top memory") : L("En çok işlemci", "Top CPU")) {
                    ForEach(list) {
                        AppRow(group: $0, value: key == .memory ? Format.bytes($0.memory) : Format.percent($0.cpu), monitor: monitor)
                    }
                    if list.isEmpty {
                        PanelRow(icon: .symbol("moon.zzz"), title: L("Hepsi boşta", "All idle"), titleColor: Theme.textMuted) { _ in EmptyView() }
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
    private let homebrew = HomebrewStore.shared

    var body: some View {
        KomutaScroll {
            ShellPageHeader(symbol: KomutaPage.developer.symbol, title: KomutaPage.developer.title, subtitle: KomutaPage.developer.subtitle)
            KomutaMasonry(items: cards, most: 3) { card in
                switch card {
                case "projects": KomutaCard(L("Projeler", "Projects"), summary: unpushed.text, summaryColor: unpushed.color) { ProjectSection() }
                case "docker": KomutaCard("Docker", summary: docker.summary) { DockerSection() }
                case "homebrew": KomutaCard("Homebrew", summary: homebrew.summary) { HomebrewSection() }
                default: KomutaCard("Claude Code") { ClaudeSessionSection() }
                }
            }
            if projects.projects.isEmpty && docker.groups.isEmpty && homebrew.outdated.isEmpty && ClaudeSessionStore.shared.sessions.isEmpty {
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
        if !homebrew.outdated.isEmpty { list.append("homebrew") }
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
    private let sheets = KomutaSheets.shared

    var body: some View {
        let ids = watchedMarkets.split(separator: ",").map(String.init)
        let codes = watched.split(separator: ",").map(String.init).filter { $0 != base }
        KomutaScroll {
            HStack(alignment: .center, spacing: Theme.Spacing.m) {
                ShellPageHeader(symbol: KomutaPage.markets.symbol, title: KomutaPage.markets.title, subtitle: KomutaPage.markets.subtitle)
                Button(L("Piyasaları düzenle…", "Edit markets…")) { sheets.markets = true }
            }
            KomutaMasonry(items: ["markets"] + (codes.isEmpty ? [] : ["rates"]) + (address.isEmpty ? [] : ["positions"]), most: 3) { card in
                switch card {
                case "markets": KomutaCard(L("Piyasalar", "Markets")) { MarketsSection(ids: ids, actions: actions) { sheets.markets = true } }
                case "rates": KomutaCard(L("Döviz", "Exchange rates")) { CurrencySection(codes: codes, base: base, actions: actions) }
                default: KomutaCard(L("Pozisyonlar", "Positions")) { PositionsSection(actions: actions) }
                }
            }
        }
    }
}

/// Picking markets, alerts and the Hyperliquid account over Komuta: Settings' markets page in a sheet.
struct KomutaMarketsSheet: View {
    var body: some View {
        KomutaFormSheet(title: L("Piyasalar", "Markets"), height: 680) { MarketsPage(header: false) }
    }
}
