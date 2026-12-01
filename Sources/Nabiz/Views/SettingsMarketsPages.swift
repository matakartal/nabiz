// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import Observation
import ServiceManagement
import Carbon.HIToolbox
import SwiftUI

/// Every Hyperliquid market — the main crypto dex and every HIP-3 dex (stocks, indices, commodities) — searchable,
/// busiest first, with live price and 24-hour change. Ticking a market adds it to the panel.
struct MarketsPage: View {
    /// The page's title: off when Komuta shows the page in a sheet with its own.
    var header = true
    @AppStorage(Prefs.watchedMarkets) private var watched = ""
    @AppStorage(Prefs.meterMarket) private var meterOn = true
    @AppStorage(Prefs.meterMarketID) private var meterID = "BTC"
    @State private var query = ""
    @State private var dex = "*"
    private let store = MarketStore.shared

    private var watchedIDs: [String] { watched.split(separator: ",").map(String.init) }
    /// Watched markets, plus BTC and whatever is picked now so the picker always has its value.
    private var meterChoices: [String] {
        var list = watchedIDs
        for id in [meterID, "BTC"] where !id.isEmpty && !list.contains(id) { list.insert(id, at: 0) }
        return list
    }

    var body: some View {
        let results = filtered
        Form {
            if header { Section {} header: { PageHeader(page: .markets) } }
            SettingsSection("markets.panel") {
                if watchedIDs.isEmpty {
                    Text(L("Henüz piyasa seçilmedi.", "No markets picked yet.")).foregroundStyle(Theme.textMuted)
                }
                ForEach(watchedIDs, id: \.self) { id in
                    LabeledContent {
                        HStack(spacing: Theme.Spacing.s) {
                            Button { move(id, by: -1) } label: { Image(systemName: "chevron.up") }
                                .buttonStyle(.borderless).disabled(watchedIDs.first == id)
                            Button { move(id, by: 1) } label: { Image(systemName: "chevron.down") }
                                .buttonStyle(.borderless).disabled(watchedIDs.last == id)
                            Button { set(id, false) } label: { Image(systemName: "minus.circle.fill") }
                                .buttonStyle(.borderless).foregroundStyle(Theme.danger)
                        }
                    } label: {
                        MarketLabel(id: id, market: store.markets[id], dexTitle: store.markets[id].map { store.dexTitle($0.dex) } ?? "")
                    }
                }
            } header: {
                SectionTitle(L("Panelde", "In the panel"))
            }

            SettingsSection("markets.meter") {
                Toggle(L("Grafiği göster", "Show the chart"), isOn: $meterOn)
                if meterOn {
                    Picker(L("Piyasa", "Market"), selection: $meterID) {
                        ForEach(meterChoices, id: \.self) { Text(verbatim: $0).tag($0) }
                    }
                }
            } header: {
                SectionTitle(L("Üstteki grafik", "Chart at the top"))
            } footer: {
                Footnote(L("CPU, RAM ve GPU'nun yanında son 24 saatin grafiği.", "The last 24 hours next to CPU, RAM and GPU."))
            }

            PriceAlertsSection(watched: watchedIDs)

            HyperliquidAccountSection()

            SettingsSection("markets.catalog") {
                HStack(spacing: Theme.Spacing.s) {
                    Image(systemName: "magnifyingglass").foregroundStyle(Theme.textMuted)
                    TextField(L("Ara", "Search"), text: $query, prompt: Text(L("Ara: BTC, TSLA, GOLD…", "Search: BTC, TSLA, GOLD…")))
                        .textFieldStyle(.plain)
                        .labelsHidden()
                    if !query.isEmpty {
                        Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.textMuted) }
                            .buttonStyle(.plain)
                    }
                }
                Picker(L("Borsa", "Exchange"), selection: $dex) {
                    Text(L("Hepsi", "All")).tag("*")
                    ForEach(store.dexes.filter { dex in store.markets.values.contains { $0.dex == dex.id } }) { dex in
                        Text(verbatim: dex.title).tag(dex.id)
                    }
                }
            } header: {
                HStack {
                    Text(L("Tüm piyasalar", "All markets"))
                    if store.loadingCatalog { ProgressView().controlSize(.small) }
                    Spacer()
                    Text(verbatim: "\(results.count)").foregroundStyle(Theme.textMuted)
                }
            } footer: {
                Footnote(L("Fiyatlar Hyperliquid'den gelir: ana borsadaki kripto piyasaları ve HIP-3 borsalarındaki hisse, endeks ve emtia piyasaları. Hesap ya da anahtar gerekmez.",
                           "Prices come from Hyperliquid: crypto on the main dex and stocks, indices and commodities on HIP-3 dexes. No account or key needed."))
            }

            Section {
                // Split the watched list once, not once per row on every price update.
                let watchedSet = Set(watchedIDs)
                ForEach(results.prefix(250)) { market in
                    Toggle(isOn: Binding(get: { watchedSet.contains(market.id) }, set: { set(market.id, $0) })) {
                        MarketLabel(id: market.id, market: market, dexTitle: store.dexTitle(market.dex))
                    }
                }
            }
        }
        .formStyle(.grouped)
        .onAppear { store.refreshCatalog() }
    }

    private var filtered: [Market] {
        let needle = query.trimmingCharacters(in: .whitespaces).lowercased()
        return store.markets.values
            .filter { dex == "*" || $0.dex == dex }
            .filter { needle.isEmpty || $0.name.lowercased().contains(needle) || store.dexTitle($0.dex).lowercased().contains(needle) }
            .sorted { $0.volume > $1.volume }
    }

    private func set(_ id: String, _ on: Bool) {
        var list = watchedIDs.filter { $0 != id }
        if on { list.append(id) }
        watched = list.joined(separator: ",")
        store.refreshWatched(maxAge: 0)
    }

    private func move(_ id: String, by offset: Int) {
        var list = watchedIDs
        guard let index = list.firstIndex(of: id), list.indices.contains(index + offset) else { return }
        list.swapAt(index, index + offset)
        watched = list.joined(separator: ",")
    }
}

/// "TSLA  XYZ        382,69  ▲ %1,2"
struct MarketLabel: View {
    let id: String
    let market: Market?
    let dexTitle: String

    var body: some View {
        HStack(spacing: Theme.Spacing.s) {
            Text(verbatim: market?.name ?? id).font(Theme.bodyStrong)
            if !dexTitle.isEmpty {
                Text(verbatim: dexTitle).font(Theme.small).foregroundStyle(Theme.textMuted)
            }
            Spacer(minLength: Theme.Spacing.s)
            if let market {
                Text(verbatim: Format.change(market.change)).font(Theme.small).monospacedDigit()
                    .foregroundStyle((market.change ?? 0) >= 0 ? Palette.green.mark : Theme.warning.mark)
                Text(verbatim: Format.price(market.price)).font(Theme.body).monospacedDigit().foregroundStyle(Theme.text)
            }
        }
    }
}

struct WeatherPage: View {
    @AppStorage(Prefs.showWeather) private var show = true
    @AppStorage(Prefs.barWeather) private var bar = false
    @AppStorage(Prefs.weatherUnit) private var unit = "system"
    @AppStorage(Prefs.weatherDetails) private var details = false
    @AppStorage(Prefs.weatherPlace) private var placeData = Data()
    @State private var query = ""
    @State private var results: [WeatherStore.Place] = []
    @State private var searching = false
    @State private var searchTask: Task<Void, Never>?
    private let store = WeatherStore.shared

    var body: some View {
        let place = WeatherStore.place
        Form {
            Section {} header: { PageHeader(page: .weather) }
            SettingsSection("weather.main") {
                Toggle(L("Panelde göster", "Show in the panel"), isOn: $show)
                Toggle(L("Nem ve rüzgâr satırı", "Humidity and wind row"), isOn: $details)
                Toggle(L("Menü çubuğunda sıcaklık", "Temperature in the menu bar"), isOn: $bar)
                Picker(L("Birim", "Unit"), selection: $unit) {
                    Text(L("Sistem", "System")).tag("system")
                    Text(verbatim: "°C").tag("c")
                    Text(verbatim: "°F").tag("f")
                }
            }
            SettingsSection("weather.city") {
                LabeledContent(L("Şu an", "Now")) {
                    if let report = store.report, report.place == place {
                        Text(verbatim: "\(report.place.name) · \(Format.degrees(report.temperature)) · \(WeatherCode.title(report.code))")
                            .foregroundStyle(Theme.textMuted)
                    } else {
                        Text(verbatim: place?.name ?? L("Saat diliminden bulunuyor…", "Finding it from your time zone…"))
                            .foregroundStyle(Theme.textMuted)
                    }
                }
                TextField(L("Şehir ara", "Search for a city"), text: $query)
                    .onChange(of: query) { _, text in search(text) }
                if searching {
                    ProgressView().controlSize(.small)
                }
                ForEach(results) { result in
                    Button {
                        WeatherStore.choose(result)
                        query = ""
                        results = []
                    } label: {
                        LabeledContent {
                            if result == place { Image(systemName: "checkmark").foregroundStyle(Theme.accent) }
                        } label: {
                            Text(verbatim: result.name)
                            if !result.detail.isEmpty { Text(verbatim: result.detail) }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                if place != nil {
                    Button(L("Saat dilimindeki şehri kullan", "Use the city of my time zone")) { WeatherStore.choose(nil) }
                }
            } header: {
                SectionTitle(L("Şehir", "City"))
            } footer: {
                Footnote(L("Konum izni istenmez: hava durumu seçtiğin şehrin koordinatlarıyla Open-Meteo'dan (ücretsiz, hesapsız) alınır. Panelde bir satıra tıklamak Hava uygulamasını açar.",
                           "No location permission: the forecast comes from Open-Meteo (free, no account) for the coordinates of the city you pick. Clicking a row in the panel opens the Weather app."))
            }
        }
        .formStyle(.grouped)
        .onAppear { store.refreshIfNeeded() }
        .onChange(of: unit) { _, _ in store.refreshIfNeeded() }
        .onChange(of: placeData) { _, _ in store.refreshIfNeeded() }
    }

    /// Waits for a pause in typing, then looks the name up.
    private func search(_ text: String) {
        searchTask?.cancel()
        guard text.trimmingCharacters(in: .whitespaces).count >= 2 else { results = []; searching = false; return }
        searching = true
        searchTask = Task {
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            let found = await WeatherStore.search(text)
            guard !Task.isCancelled else { return }
            results = found
            searching = false
        }
    }
}

struct CurrencyPage: View {
    @AppStorage(Prefs.baseCurrency) private var base = Prefs.defaultBaseCurrency
    @AppStorage(Prefs.watchedCurrencies) private var watched = "USD,EUR,GBP"
    private let rates = RateStore.shared

    var body: some View {
        let codes = rates.codes
        Form {
            Section {} header: { PageHeader(page: .currency) }
            SettingsSection("currency.base") {
                Picker(L("Ana para birimi", "Main currency"), selection: $base) {
                    ForEach(codes, id: \.self) { Text(verbatim: label(for: $0)).tag($0) }
                }
            } footer: {
                Footnote(L("Kurlar bu para biriminde gösterilir; hızlı hesapta hedef yazılmazsa buna çevrilir.",
                       "Rates are shown in this currency; quick conversions go to it when no target is given."))
            }
            SettingsSection("currency.watched", title: L("Panelde izlenenler", "Watched in the panel")) {
                ForEach(codes.filter { $0 != base }, id: \.self) { code in
                    Toggle(label(for: code), isOn: binding(for: code))
                }
            }
        }
        .formStyle(.grouped)
        .onAppear { rates.refreshIfNeeded() }
    }

    private func label(for code: String) -> String {
        let name = Format.locale.localizedString(forCurrencyCode: code) ?? code
        return "\(code) · \(name)"
    }

    private func binding(for code: String) -> Binding<Bool> {
        Binding {
            watched.split(separator: ",").contains { $0 == code }
        } set: { on in
            var list = watched.split(separator: ",").map(String.init).filter { $0 != code }
            if on { list.append(code) }
            watched = list.joined(separator: ",")
        }
    }
}

/// A public wallet address whose Hyperliquid positions the panel shows, and the liquidation warning. Read-only:
/// only the address goes to Hyperliquid, never a key.
struct HyperliquidAccountSection: View {
    @AppStorage(Prefs.hyperliquidAddress) private var address = ""
    @AppStorage(Prefs.liquidationAlerts) private var alerts = true

    private var valid: Bool { HyperliquidAddress.isValid(address) }

    var body: some View {
        SettingsSection("markets.account") {
            // Only the address is monospaced, not its label.
            LabeledContent(L("Cüzdan adresi", "Wallet address")) {
                TextField(L("Cüzdan adresi", "Wallet address"), text: $address, prompt: Text(verbatim: "0x…"))
                    .labelsHidden()
                    .font(Theme.code)
                    .multilineTextAlignment(.trailing)
                    .autocorrectionDisabled()
            }
            if !address.trimmingCharacters(in: .whitespaces).isEmpty && !valid {
                Text(L("0x ile başlayan, 42 karakterlik bir adres gir.", "Enter a 42-character address that starts with 0x."))
                    .font(Theme.small).foregroundStyle(Theme.textMuted)
            }
            Toggle(L("Likidasyona yaklaşınca bildir", "Notify near liquidation"), isOn: $alerts)
                .disabled(!valid)
        } header: {
            SectionTitle(L("Hyperliquid hesabı", "Hyperliquid account"))
        } footer: {
            Footnote(L("Yalnızca okunur: Hyperliquid'in herkese açık API'sine sadece bu adres gider. Anahtar ya da imza gerekmez, Nabız işlem yapamaz. Pozisyonlar panel açıkken 10 saniyede bir okunur; bildirim açıkken arka planda dakikada bir (açık pozisyon yoksa 15 dakikada bir). Bildirim, fiyat likidasyona %10 yaklaşınca bir kez, %3 yaklaşınca bir kez daha gelir.",
                       "Read-only: only this address is sent to Hyperliquid's public API. No key or signing needed, and Nabız can't trade. Positions are read every 10 seconds while the panel is open, and every minute in the background while notifications are on (every 15 minutes with no open position). You're notified once when the price comes within 10% of liquidation and once more within 3%."))
        }
        .onChange(of: address) {
            PositionStore.shared.refresh(maxAge: 0)
            if valid && alerts { Notifier.shared.requestPermission(keepSetting: true) }
        }
        .onChange(of: alerts) {
            if valid && alerts { Notifier.shared.requestPermission(keepSetting: true) }
        }
    }
}

/// Price alerts: a composer that reads like a sentence ("BTC reaches 62,000"), quick ±% targets from the current
/// price, and a list showing how far each line still is.
struct PriceAlertsSection: View {
    let watched: [String]
    @State private var market = ""
    @State private var price: Double?
    @State private var repeats = false
    private let alerts = PriceAlerts.shared
    private let store = MarketStore.shared

    var body: some View {
        SettingsSection("markets.alerts") {
            let sorted = alerts.alerts.sorted { a, b in
                if a.armed != b.armed { return a.armed }
                let da = store.markets[a.market].map { a.distance(from: $0.price) } ?? 1
                let db = store.markets[b.market].map { b.distance(from: $0.price) } ?? 1
                return da < db
            }
            ForEach(sorted) { AlertRow(alert: $0) }
            if !watched.isEmpty { composer }
        } header: {
            SectionTitle(L("Fiyat alarmları", "Price alerts"))
        } footer: {
            Footnote(L("Fiyat çizgiye gelince bir kez bildirim gelir. Tekrarlayan alarm, fiyat çizgiden %0,5 geri dönünce kendiliğinden yeniden kurulur. Alarm varken fiyatlar arka planda 30 saniyede bir okunur.",
                       "When the price reaches the line you get one notification. A repeating alert arms itself again once the price moves 0.5% back. While an alert is set, prices are read every 30 seconds in the background."))
        }
        .onAppear { pick(watched.first ?? "") }
        .onChange(of: market) { pick(market) }
    }

    private var current: Double? { store.markets[market]?.price }

    /// Up or down follows from the target: above today's price means "rises to", below means "falls to".
    private var above: Bool { (price ?? 0) >= (current ?? 0) }

    private var composer: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            HStack(spacing: Theme.Spacing.m) {
                Picker(L("Piyasa", "Market"), selection: $market) {
                    ForEach(watched, id: \.self) { Text(verbatim: store.markets[$0]?.name ?? $0).tag($0) }
                }
                .labelsHidden()
                .fixedSize()
                if let current {
                    Text(verbatim: Format.price(current)).font(Theme.bodyStrong).monospacedDigit()
                    if let change = store.markets[market]?.change {
                        Text(verbatim: Format.change(change)).font(Theme.small).monospacedDigit()
                            .foregroundStyle(change >= 0 ? Palette.green.mark : Theme.warning.mark)
                    }
                }
                Spacer()
            }
            HStack(spacing: Theme.Spacing.s) {
                Image(systemName: above ? "arrow.up.right" : "arrow.down.right")
                    .foregroundStyle(above ? Palette.green.mark : Theme.warning.mark)
                    .frame(width: Theme.menuIcon)
                Text(above ? L("Şu fiyata çıkınca:", "When it rises to:") : L("Şu fiyata düşünce:", "When it falls to:"))
                    .foregroundStyle(Theme.textMuted)
                TextField(L("Fiyat", "Price"), value: $price, format: .number)
                    .labelsHidden()
                    .textFieldStyle(.roundedBorder)
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()
                    .frame(width: 120)
                if let current, let price, current > 0 {
                    Text(verbatim: (price >= current ? "+" : "−") + Format.percent(abs(price / current - 1)))
                        .font(Theme.small).monospacedDigit().foregroundStyle(Theme.textMuted)
                }
                Spacer()
                Toggle(L("Tekrarla", "Repeat"), isOn: $repeats).toggleStyle(.checkbox)
                Button(L("Alarm kur", "Set alert")) { add() }
                    .buttonStyle(.borderedProminent)
                    .disabled(!valid)
            }
            HStack(spacing: Theme.Spacing.xs) {
                ForEach([-10, -5, -2, 2, 5, 10], id: \.self) { step in
                    Button { set(percent: step) } label: {
                        Text(verbatim: (step > 0 ? "+" : "−") + Format.percent(Double(abs(step)) / 100))
                            .font(Theme.small).monospacedDigit()
                            .lineLimit(1).fixedSize()
                            .padding(.horizontal, Theme.Spacing.s)
                            .padding(.vertical, Theme.Spacing.xs / 2)
                            .background(Theme.track, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(current == nil)
                }
            }
        }
        .padding(.vertical, Theme.Spacing.xs)
    }

    private var valid: Bool {
        guard let price, price > 0, !market.isEmpty else { return false }
        return price != current
    }

    private func add() {
        guard valid, let price else { return }
        alerts.add(market: market, above: above, price: price, repeats: repeats)
        Monitor.panelActions.flash(L("Alarm kuruldu", "Alert set"))
        set(percent: 5)
    }

    private func set(percent: Int) {
        guard let current else { return }
        price = Self.rounded(current * (1 + Double(percent) / 100))
    }

    /// Keeps three significant digits or so: 60,494 → 63,500, 1.2345 → 1.30.
    static func rounded(_ value: Double) -> Double {
        guard value > 0 else { return value }
        let step = pow(10, floor(log10(value)) - 2)
        return (value / step).rounded() * step
    }

    /// Selecting a market starts at +5% from its current price.
    private func pick(_ id: String) {
        if market.isEmpty { market = id }
        set(percent: 5)
    }
}

struct AlertRow: View {
    let alert: PriceAlert
    private let alerts = PriceAlerts.shared
    private let store = MarketStore.shared

    var body: some View {
        let now = store.markets[alert.market]?.price
        HStack(spacing: Theme.Spacing.m) {
            Image(systemName: alert.above ? "arrow.up.right.circle.fill" : "arrow.down.right.circle.fill")
                .foregroundStyle(alert.armed ? (alert.above ? Palette.green.mark : Theme.warning.mark) : Theme.textMuted)
            Text(verbatim: store.markets[alert.market]?.name ?? alert.market).font(Theme.bodyStrong)
            Text(verbatim: Format.price(alert.price)).monospacedDigit()
            if alert.armed, let now {
                Text(L("\(Format.percent(alert.distance(from: now))) uzakta", "\(Format.percent(alert.distance(from: now))) away"))
                    .font(Theme.small).monospacedDigit().foregroundStyle(Theme.textMuted)
            } else if let fired = alert.firedAt {
                Text(L("tetiklendi \(fired.formatted(.relative(presentation: .named).locale(Format.locale)))",
                       "fired \(fired.formatted(.relative(presentation: .named).locale(Format.locale)))"))
                    .font(Theme.small).foregroundStyle(Theme.textMuted)
            }
            Spacer()
            Button { alerts.setRepeats(alert, alert.repeats != true) } label: {
                Image(systemName: "repeat").foregroundStyle(alert.repeats == true ? Theme.accent : Theme.textMuted)
            }
            .buttonStyle(.borderless)
            .help(alert.repeats == true ? L("Tekrarlıyor", "Repeats") : L("Tekrarla", "Repeat"))
            if !alert.armed {
                Button(L("Yeniden kur", "Re-arm")) { alerts.rearm(alert) }.buttonStyle(.borderless)
            }
            Button { alerts.remove(alert) } label: { Image(systemName: "minus.circle") }
                .buttonStyle(.borderless).foregroundStyle(Theme.textMuted)
                .help(L("Sil", "Delete"))
        }
        .opacity(alert.armed ? 1 : 0.65)
    }
}
