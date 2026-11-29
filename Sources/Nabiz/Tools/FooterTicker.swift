// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import Foundation

/// The line at the bottom of the panel: uptime and load, then other short readings in turn.
/// It only carries what the panel doesn't already show, plus the battery and the weather, which people asked for.
enum FooterLine: String, CaseIterable, Identifiable, Sendable {
    case system, battery, weather, today, date, clock, tip, hidden

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: L("Ne zamandır açık ve yük", "Uptime and load")
        case .battery: L("Pil", "Battery")
        case .weather: L("Hava durumu", "Weather")
        case .today: L("Nabız bugün", "Nabız today")
        case .date: L("Hafta ve yılın günü", "Week and day of the year")
        case .clock: L("Dünya saati", "World clock")
        case .tip: L("İpucu", "Tip")
        case .hidden: L("Kapattığın bölümler", "Sections you turned off")
        }
    }

    var example: String {
        switch self {
        case .system: L("2 gündür açık · yük 2,1", "up 2 days · load 2.1")
        case .battery: L("%82 · 3 sa 10 dk kaldı", "82% · 3 h 10 min left")
        case .weather: L("İstanbul 12° · yağış 18:00", "London 12° · rain at 18:00")
        case .today: L("Bugün 4 ekran görüntüsü · 38 kopya", "Today 4 screenshots · 38 copies")
        case .date: L("48. hafta · yılın 333. günü", "Week 48 · day 333 of the year")
        case .clock: L("New York 08:14 · Tokyo 22:14", "New York 08:14 · Tokyo 22:14")
        case .tip: L("İpucu: Caps Lock'u Hyper tuşu yap", "Tip: make Caps Lock a Hyper key")
        case .hidden: L("Piyasalar, döviz ya da AI limitleri, bölümü kapalıysa", "Markets, currency or AI limits, when their section is off")
        }
    }

    var symbol: String {
        switch self {
        case .system: "gauge.with.dots.needle.50percent"
        case .battery: "battery.75"
        case .weather: "cloud.sun"
        case .today: "checkmark.circle"
        case .date: "calendar"
        case .clock: "globe"
        case .tip: "lightbulb"
        case .hidden: "eye.slash"
        }
    }

    /// Lines turned off in Settings are listed; new lines show up on their own.
    static var enabled: Set<FooterLine> {
        let off = Set(Prefs.string(Prefs.footerOff).split(separator: ",").compactMap { FooterLine(rawValue: String($0)) })
        return Set(allCases).subtracting(off)
    }

    static func set(_ line: FooterLine, on: Bool) {
        var off = Set(allCases).subtracting(enabled)
        if on { off.remove(line) } else { off.insert(line) }
        UserDefaults.standard.set(allCases.filter(off.contains).map(\.rawValue).joined(separator: ","), forKey: Prefs.footerOff)
    }
}

/// One line the footer can show.
struct TickerItem: Identifiable, Equatable {
    /// Stable per kind of reading, so the same line updating in place doesn't count as a new one.
    let id: String
    let text: String
    /// Something to do about it now (a meeting about to start, a nearly empty battery): it stays put.
    var urgent = false
    /// Running low: drawn orange.
    var low = false
    /// The full text, for the tooltip.
    var help: String?
    /// What a click does; nil moves on to the next line.
    var action: (@MainActor () -> Void)?

    static func == (lhs: TickerItem, rhs: TickerItem) -> Bool {
        lhs.id == rhs.id && lhs.text == rhs.text && lhs.urgent == rhs.urgent && lhs.low == rhs.low
    }
}

/// A feature worth knowing about, shown until it is turned on.
struct FooterTip: Identifiable {
    let id: String
    let tr: String
    let en: String
    let page: SettingsPage
    let anchor: String?
    /// True once the feature is in use, so its tip stops showing.
    let inUse: () -> Bool

    var text: String { L("İpucu: \(tr)", "Tip: \(en)") }

    @MainActor static let all: [FooterTip] = [
        .init(id: "hyper", tr: "Caps Lock'u Hyper tuşu yap (⌃⌥⇧⌘)", en: "make Caps Lock a Hyper key (⌃⌥⇧⌘)",
              page: .shortcuts, anchor: "shortcuts.hyper") { Prefs.bool(Prefs.hyperKey) },
        .init(id: "keyboard", tr: "sağ ⌘'ye iki kez basınca klavye dili değişsin", en: "double-tap right ⌘ to switch the keyboard",
              page: .shortcuts, anchor: "shortcuts.keyboard") { !Prefs.string(Prefs.inputSwitchKey).isEmpty },
        .init(id: "selection", tr: "seçtiğin metnin üstünde kopyala, çevir çubuğu çıksın", en: "get copy and translate over selected text",
              page: .clipboard, anchor: "clipboard.selection") { Prefs.bool(Prefs.selectionBar) },
        .init(id: "shelf", tr: "dosya sürüklerken imleci salla, bir raf açılsın", en: "shake the pointer while dragging files to open a shelf",
              page: .extensions, anchor: "extensions.shelf") { Prefs.bool(Prefs.fileShelf) },
        .init(id: "snippets", tr: "kısa bir kelime yaz, uzun metne dönsün", en: "type a short word and get a long text",
              page: .snippets, anchor: "snippets.expand") { Prefs.bool(Prefs.snippetExpand) },
        .init(id: "windows", tr: "pencereleri kısayolla yarıya ya da köşeye diz", en: "snap windows to halves and corners with shortcuts",
              page: .windows, anchor: "windows.shortcuts") { Prefs.bool(Prefs.windowHotkeys) },
        .init(id: "calendar", tr: "takvimi aç, toplantıya tek tıkla katıl", en: "turn on the calendar and join calls in one click",
              page: .calendar, anchor: "calendar.main") { Prefs.bool(Prefs.calendarEnabled) },
        .init(id: "quote", tr: "panelin başına günün sözünü ekle", en: "add a quote of the day to the top of the panel",
              page: .quote, anchor: "quote.main") { Prefs.bool(Prefs.showQuote) },
        .init(id: "dictation", tr: "kısayolla konuş, yazıya dönsün", en: "speak with a shortcut and it's typed for you",
              page: .dictation, anchor: "dictation.main") { Prefs.bool(Prefs.dictationHotkey) },
        .init(id: "scroll", tr: "kayan ekran görüntüsüyle uzun bir sayfanın hepsini al", en: "take a whole long page with scrolling capture",
              page: .screenshot, anchor: "screenshot.modes") { false },
        .init(id: "launcher", tr: "başlatıcıya \"100 usd\" yaz, kur hesaplansın", en: "type \"100 eur\" in the launcher to convert it",
              page: .launcher, anchor: "launcher.main") { false },
    ]
}

enum FooterTicker {
    /// How long each line stays.
    static var seconds: Double {
        let saved = UserDefaults.standard.integer(forKey: Prefs.footerSeconds)
        return Double([4, 6, 10].contains(saved) ? saved : 6)
    }

    /// Restarting is worth suggesting after two weeks: macOS updates and leaks pile up.
    static let restartDays = 14

    // MARK: Lines that can be tested

    nonisolated static func systemText(boot: Date?, load: Double, now: Date = Date()) -> String {
        var parts: [String] = []
        if let boot {
            let days = Int(now.timeIntervalSince(boot) / 86_400)
            parts.append(Format.uptime(since: boot))
            if days >= restartDays { parts.append(L("yeniden başlatmak iyi olur", "a restart would help")) }
        }
        parts.append(L("yük", "load") + " " + Format.load(load))
        return parts.joined(separator: " · ")
    }

    nonisolated static func batteryText(_ battery: BatteryState) -> String {
        let percent = L("%\(battery.percent)", "\(battery.percent)%")
        if battery.charging {
            guard let minutes = battery.minutesToFull, minutes > 0 else { return percent + " · " + L("şarj oluyor", "charging") }
            return percent + " · " + L("\(duration(minutes)) sonra dolar", "full in \(duration(minutes))")
        }
        if battery.plugged { return percent + " · " + L("prizde", "plugged in") }
        guard let minutes = battery.minutesLeft, minutes > 0 else { return percent }
        return percent + " · " + L("\(duration(minutes)) kaldı", "\(duration(minutes)) left")
    }

    /// "3 sa 10 dk", "40 dk".
    nonisolated static func duration(_ minutes: Int) -> String {
        let hours = minutes / 60, rest = minutes % 60
        if hours == 0 { return L("\(rest) dk", "\(rest) min") }
        if rest == 0 { return L("\(hours) sa", "\(hours) h") }
        return L("\(hours) sa \(rest) dk", "\(hours) h \(rest) min")
    }

    /// "48. hafta · yılın 333. günü"; ISO weeks (Monday first), as calendars in Turkey and Europe count them.
    nonisolated static func dateText(_ date: Date = Date(), timeZone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = timeZone
        let week = calendar.component(.weekOfYear, from: date)
        let day = calendar.ordinality(of: .day, in: .year, for: date) ?? 1
        return L("\(week). hafta · yılın \(day). günü", "Week \(week) · day \(day) of the year")
    }

    /// "Bugün 4 ekran görüntüsü · 38 kopya · 2 odak bloğu"; nil when nothing happened yet.
    nonisolated static func todayText(shots: Int, copies: Int, focus: Int) -> String? {
        var parts: [String] = []
        if shots > 0 { parts.append(L("\(shots) ekran görüntüsü", shots == 1 ? "1 screenshot" : "\(shots) screenshots")) }
        if copies > 0 { parts.append(L("\(copies) kopya", copies == 1 ? "1 copy" : "\(copies) copies")) }
        if focus > 0 { parts.append(L("\(focus) odak bloğu", focus == 1 ? "1 focus block" : "\(focus) focus blocks")) }
        guard !parts.isEmpty else { return nil }
        return L("Bugün ", "Today ") + parts.joined(separator: " · ")
    }

    /// "New York 08:14 · Tokyo 22:14"; at most three cities fit on the line.
    nonisolated static func clockText(_ identifiers: [String], now: Date = Date(), locale: Locale = Format.locale) -> String? {
        let parts = identifiers.prefix(3).compactMap { id -> String? in
            guard let zone = TimeZone(identifier: id) else { return nil }
            var style = Date.FormatStyle(date: .omitted, time: .shortened).locale(locale)
            style.timeZone = zone
            return "\(WorldCity.name(id)) \(now.formatted(style))"
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// The tips for features not in use yet, a different one first each day.
    @MainActor static func tips(day: Int) -> [FooterTip] {
        let open = FooterTip.all.filter { !$0.inUse() }
        guard !open.isEmpty else { return [] }
        let start = day % open.count
        return Array(open[start...] + open[..<start])
    }

    // MARK: Building the list

    /// Today's lines, in order. `tipIndex` turns the tip over each time the ticker comes round.
    @MainActor static func items(monitor: Monitor, tipIndex: Int) -> [TickerItem] {
        let on = FooterLine.enabled
        var items: [TickerItem] = []

        // A meeting about to start goes first and stays, whatever is turned off: it's the one thing to act on.
        if Prefs.bool(Prefs.calendarEnabled), CalendarAgenda.shared.authorized, let next = CalendarAgenda.shared.next,
           !next.isNow, next.start.timeIntervalSinceNow <= 600 {
            let agenda = CalendarAgenda.shared
            items.append(TickerItem(id: "meeting", text: "\(next.title) · \(CalendarAgenda.untilText(next))", urgent: true,
                                    help: next.meetingURL != nil ? L("Toplantıya katılmak için tıkla", "Click to join the call") : nil,
                                    action: { next.meetingURL != nil ? agenda.join(next) : agenda.openInCalendar() }))
        }

        if on.contains(.system), let system = monitor.system {
            items.append(TickerItem(id: "system", text: systemText(boot: system.bootDate, load: system.load),
                                    help: L("Mac'in son açılıştan beri çalıştığı süre ve son bir dakikadaki ortalama yük",
                                            "How long the Mac has run since it started, and its average load over the last minute")))
        }
        if on.contains(.battery), let battery = monitor.battery {
            let low = !battery.plugged && battery.percent <= 15
            items.append(TickerItem(id: "battery", text: batteryText(battery), urgent: low, low: low,
                                    action: {
                                        guard let url = URL(string: "x-apple.systempreferences:com.apple.Battery-Settings.extension") else { return }
                                        NSWorkspace.shared.open(url)
                                    }))
        }
        if on.contains(.weather), let report = WeatherStore.shared.report, !report.isOld() {
            var text = "\(report.place.name) \(Format.degrees(report.temperature))"
            if let rain = report.nextRain {
                text += " · " + L("yağış \(report.clock(rain.date))", "rain at \(report.clock(rain.date))")
            } else if let sun = report.nextSun {
                text += " · " + (sun.rise ? L("gün doğumu \(report.clock(sun.date))", "sunrise \(report.clock(sun.date))")
                                          : L("gün batımı \(report.clock(sun.date))", "sunset \(report.clock(sun.date))"))
            }
            items.append(TickerItem(id: "weather", text: text, help: L("Hava'da açmak için tıkla", "Click to open Weather"),
                                    action: { WeatherStore.openWeatherApp() }))
        }
        if on.contains(.today) {
            let calendar = Calendar.current
            let shots = ShotHistory.shared.entries.filter { calendar.isDateInToday($0.date) }.count
            let copies = Prefs.bool(Prefs.clipboardEnabled) ? ClipboardHistory.shared.items.filter { calendar.isDateInToday($0.date) }.count : 0
            if let text = todayText(shots: shots, copies: copies, focus: Pomodoro.shared.today.count) {
                items.append(TickerItem(id: "today", text: text))
            }
        }
        if on.contains(.date) {
            items.append(TickerItem(id: "date", text: dateText()))
        }
        if on.contains(.clock), let text = clockText(WorldCity.chosen) {
            items.append(TickerItem(id: "clock", text: text, action: {
                NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Clock.app"))
            }))
        }
        if on.contains(.tip) {
            let day = Calendar.current.ordinality(of: .day, in: .era, for: Date()) ?? 0
            let tips = tips(day: day)
            if !tips.isEmpty {
                let tip = tips[tipIndex % tips.count]
                items.append(TickerItem(id: "tip", text: tip.text, help: L("Açmak için tıkla", "Click to turn it on"), action: {
                    Monitor.panelActions.close()
                    SettingsWindow.show(tip.page, anchor: tip.anchor)
                }))
            }
        }
        if on.contains(.hidden) { items += hiddenSections() }
        return items
    }

    /// One line for each of these sections that is turned off in Settings → Panel but has something to say.
    @MainActor private static func hiddenSections() -> [TickerItem] {
        var items: [TickerItem] = []
        if !Prefs.bool(Prefs.showMarkets) {
            let ids = Prefs.string(Prefs.watchedMarkets).split(separator: ",").map(String.init)
            if let market = ids.lazy.compactMap({ MarketStore.shared.markets[$0] }).first {
                var item = TickerItem(id: "markets", text: "\(market.name) \(Format.price(market.price)) · \(Format.change(market.change))")
                if let url = market.tradeURL { item.action = { NSWorkspace.shared.open(url) } }
                items.append(item)
            }
        }
        if !Prefs.bool(Prefs.showCurrency) {
            let base = Prefs.string(Prefs.baseCurrency)
            let codes = Prefs.string(Prefs.watchedCurrencies).split(separator: ",").map(String.init).filter { $0 != base }
            if let code = codes.first {
                let text = Summary.rate(code, base: base)
                if !text.isEmpty { items.append(TickerItem(id: "currency", text: text)) }
            }
        }
        if !Prefs.bool(Prefs.showAI) {
            let text = Summary.ai()
            if !text.isEmpty { items.append(TickerItem(id: "ai", text: text)) }
        }
        return items
    }

    /// Whether the footer shows the watched markets while the panel is open, so their prices are fetched. (The weather
    /// isn't fetched for it: a city stays private once the weather is turned off.)
    @MainActor static var wantsMarkets: Bool { FooterLine.enabled.contains(.hidden) && !Prefs.bool(Prefs.showMarkets) }
}

/// The cities the world clock can show, with names in both languages.
enum WorldCity {
    static let all: [(id: String, tr: String, en: String)] = [
        ("America/Los_Angeles", "Los Angeles", "Los Angeles"),
        ("America/Denver", "Denver", "Denver"),
        ("America/Chicago", "Chicago", "Chicago"),
        ("America/New_York", "New York", "New York"),
        ("America/Toronto", "Toronto", "Toronto"),
        ("America/Sao_Paulo", "São Paulo", "São Paulo"),
        ("Europe/London", "Londra", "London"),
        ("Europe/Paris", "Paris", "Paris"),
        ("Europe/Berlin", "Berlin", "Berlin"),
        ("Europe/Amsterdam", "Amsterdam", "Amsterdam"),
        ("Europe/Istanbul", "İstanbul", "Istanbul"),
        ("Europe/Moscow", "Moskova", "Moscow"),
        ("Asia/Dubai", "Dubai", "Dubai"),
        ("Asia/Riyadh", "Riyad", "Riyadh"),
        ("Asia/Baku", "Bakü", "Baku"),
        ("Asia/Kolkata", "Delhi", "Delhi"),
        ("Asia/Bangkok", "Bangkok", "Bangkok"),
        ("Asia/Singapore", "Singapur", "Singapore"),
        ("Asia/Shanghai", "Şanghay", "Shanghai"),
        ("Asia/Hong_Kong", "Hong Kong", "Hong Kong"),
        ("Asia/Seoul", "Seul", "Seoul"),
        ("Asia/Tokyo", "Tokyo", "Tokyo"),
        ("Australia/Sydney", "Sidney", "Sydney"),
        ("Pacific/Auckland", "Auckland", "Auckland"),
    ]

    nonisolated static func name(_ id: String) -> String {
        if let city = all.first(where: { $0.id == id }) { return L(city.tr, city.en) }
        return id.split(separator: "/").last.map { $0.replacingOccurrences(of: "_", with: " ") } ?? id
    }

    static var chosen: [String] {
        Prefs.string(Prefs.footerCities).split(separator: ",").map(String.init).filter { TimeZone(identifier: $0) != nil }
    }

    static func set(_ ids: [String]) {
        UserDefaults.standard.set(ids.prefix(3).joined(separator: ","), forKey: Prefs.footerCities)
    }
}
