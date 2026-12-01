// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import SwiftUI

/// Life → Health: your day at the Mac (screen time, the stretch you're in, last night as the Mac saw it), water and
/// weight you log, and a break reminder. Everything stays on this Mac; screen time is only "were you there this
/// minute", never what you did.
struct KomutaWellbeingPage: View {
    private let life = LifeStore.shared
    private let screen = ScreenTime.shared
    /// Moved on every minute, so the numbers keep up while the page stays open.
    @State private var now = Date()

    var body: some View {
        let calendar = Calendar.current
        let today = screen.day(now)
        let minutes = ScreenTimeMath.count(today)
        let night = screen.night(before: now)
        let stretch = screen.currentStretch(now: now)
        KomutaScroll {
            ShellPageHeader(symbol: KomutaPage.wellbeing.symbol, title: KomutaPage.wellbeing.title, subtitle: subtitle)
            KomutaTiles {
                StatTile(label: L("Ekran başında · bugün", "At the screen · today"), value: ScreenTimeMath.duration(minutes),
                         detail: averageText(calendar)) {}
                sleepTile(night)
                waterTile
                stretchTile(stretch)
            }
            KomutaHabitsSection()
            KomutaCard(L("Bugün", "Today"), summary: daySummary(today)) {
                DayTimeline(bits: today, now: ScreenTimeMath.minuteOfDay(now))
                    .padding(.horizontal, Theme.menuInset)
                    .padding(.vertical, Theme.Spacing.s)
                let longest = ScreenTimeMath.longestStretch(today)
                if longest > 0 {
                    PanelRow(icon: .symbol("timer"), title: L("En uzun oturum", "Longest stretch")) { _ in
                        Value(ScreenTimeMath.duration(longest), color: longest >= WellbeingPrefs.breakMinutes ? Theme.warning.mark : Theme.textMuted)
                    }
                }
            }
            KomutaMasonry(items: ["week", "water", "weight", "reminders"], most: 2) { card in
                switch card {
                case "week": weekCard(calendar)
                case "water": waterCard(calendar)
                case "weight": weightCard
                default: remindersCard
                }
            }
        }
        .task {
            while !Task.isCancelled {
                now = Date()
                try? await Task.sleep(for: .seconds(60))
            }
        }
    }

    private var subtitle: String {
        L("Alışkanlıkların, ekran süresi, uyku, su ve kilo · hepsi bu Mac'te", "Your habits, screen time, sleep, water and weight · all on this Mac")
    }

    // MARK: Tiles

    /// "7 h 10 min · 00:40 – 07:50", orange when you stayed up past one.
    private func sleepTile(_ night: ScreenTimeMath.Night?) -> some View {
        let late = (night?.bed ?? 0) >= ScreenTimeMath.minutesPerDay + 60
        let short = (night?.minutes ?? Int.max) < 6 * 60
        return StatTile(label: L("Uyku · Mac'e göre", "Sleep · as the Mac saw it"),
                        value: night.map { ScreenTimeMath.duration($0.minutes) } ?? "—",
                        detail: night.map { "\(ScreenTimeMath.clock($0.bed)) – \(ScreenTimeMath.clock($0.wake))" + (late ? L(" · geç yattın", " · a late one") : "") }
                            ?? L("dün geceden kayıt yok", "nothing from last night"),
                        valueColor: night == nil ? Theme.text : (late || short) ? Theme.warning.mark : Theme.text) {}
            .help(L("Akşam Mac'i son kullandığın andan sabah ilk kullandığına kadar: uyuyabileceğin en uzun süre.",
                    "From when you last used the Mac in the evening to when you first did in the morning: the most you could have slept."))
    }

    private var waterTile: some View {
        let glasses = life.water[HabitDays.key(now)] ?? 0, goal = WellbeingPrefs.waterGoal
        return StatTile(label: L("Su", "Water"), value: "\(glasses) / \(goal)",
                        detail: glasses >= goal ? L("bugünkü hedef tamam", "today's goal reached") : L("tıkla: bir bardak ekle", "click to add a glass"),
                        valueColor: glasses >= goal ? Theme.accent : Theme.text) { life.addWater(1) }
    }

    private func stretchTile(_ stretch: Int?) -> some View {
        let long = (stretch ?? 0) >= WellbeingPrefs.breakMinutes
        return StatTile(label: L("Şu an", "Right now"),
                        value: stretch.map { ScreenTimeMath.duration($0) } ?? L("Molada", "On a break"),
                        detail: stretch == nil ? L("Mac başında değilsin", "away from the Mac")
                            : long ? L("aralıksız · mola vakti", "without a break · time for one") : L("aralıksız", "without a break"),
                        valueColor: long ? Theme.warning.mark : Theme.text) {}
    }

    /// "7-day average 6 h 3 min" over the days with any screen time.
    private func averageText(_ calendar: Calendar) -> String {
        let days = (1...7).compactMap { calendar.date(byAdding: .day, value: -$0, to: now) }.map { screen.minutes(on: $0) }.filter { $0 > 0 }
        guard !days.isEmpty else { return L("ortalama için birkaç gün gerek", "a few days for an average") }
        return L("7 gün ort. ", "7-day avg ") + ScreenTimeMath.duration(days.reduce(0, +) / days.count)
    }

    /// "first 08:05 · last 23:10 · 4 sessions".
    private func daySummary(_ bits: Data) -> String {
        let sessions = ScreenTimeMath.sessions(bits)
        guard let first = sessions.first, let last = sessions.last else { return "" }
        return L("ilk \(ScreenTimeMath.clock(first.lowerBound)) · son \(ScreenTimeMath.clock(last.upperBound)) · \(sessions.count) oturum",
                 "first \(ScreenTimeMath.clock(first.lowerBound)) · last \(ScreenTimeMath.clock(last.upperBound)) · \(sessions.count) \(sessions.count == 1 ? "session" : "sessions")")
    }

    // MARK: Cards

    /// The last seven days: screen time as a bar, the night before as the subtitle.
    private func weekCard(_ calendar: Calendar) -> some View {
        let days = (0..<7).compactMap { calendar.date(byAdding: .day, value: -$0, to: calendar.startOfDay(for: now)) }
        let most = max(days.map { screen.minutes(on: $0) }.max() ?? 0, 1)
        return KomutaCard(L("Son 7 gün", "The last 7 days")) {
            ForEach(days, id: \.self) { day in
                let minutes = screen.minutes(on: day)
                let night = screen.night(before: day)
                PanelRow(icon: .none, title: dayName(day, calendar),
                         subtitle: night.map { L("uyku ", "sleep ") + ScreenTimeMath.duration($0.minutes) }) { _ in
                    HStack(spacing: Theme.Spacing.s) {
                        MeterBar(value: Double(minutes) / Double(most), fill: Theme.accent)
                            .frame(width: Theme.komutaTile / 2, height: Theme.meter)
                        Value(minutes > 0 ? ScreenTimeMath.duration(minutes) : "—")
                            .frame(minWidth: Theme.komutaTile / 2, alignment: .trailing)
                    }
                }
            }
        }
    }

    private func waterCard(_ calendar: Calendar) -> some View {
        let glasses = life.water[HabitDays.key(now)] ?? 0, goal = WellbeingPrefs.waterGoal
        return KomutaCard(L("Su", "Water"), summary: L("günde \(goal) bardak", "\(goal) glasses a day")) {
            PanelRow(icon: .symbol("drop"), title: L("Bugün", "Today"), subtitle: L("\(glasses) bardak", "\(glasses) \(glasses == 1 ? "glass" : "glasses")"),
                     hoverable: true, action: { life.addWater(1) }) { hovering in
                if hovering {
                    HStack(spacing: Theme.Spacing.m) {
                        InlineButton("+1") { life.addWater(1) }
                        if glasses > 0 { InlineButton("−1") { life.addWater(-1) } }
                    }
                } else {
                    // The last seven days, today on the right, full when the goal was reached.
                    HStack(spacing: Theme.dayGap) {
                        ForEach(HabitDays.recent(7, today: now), id: \.self) { day in
                            let count = life.water[HabitDays.key(day)] ?? 0
                            DaySquare(level: HabitDays.level(count: count, goal: goal), size: Theme.dayCellSmall)
                        }
                    }
                    .accessibilityHidden(true)
                }
            }
            let reached = HabitDays.recent(7, today: now).filter { (life.water[HabitDays.key($0)] ?? 0) >= goal }.count
            PanelRow(icon: .symbol("calendar"), title: L("Son 7 günde hedef", "Goal in the last 7 days")) { _ in
                Value("\(reached)/7", color: reached >= 5 ? Theme.accent : Theme.textMuted)
            }
        }
    }

    private var weightCard: some View {
        let log = life.weightLog
        return KomutaCard(L("Kilo", "Weight"), summary: log.last.map { Self.kilograms($0.kilograms) } ?? "") {
            if log.count >= 2 {
                WeightLine(values: log.suffix(30).map(\.kilograms))
                    .frame(height: Theme.Spacing.xxl)
                    .padding(.horizontal, Theme.menuInset)
                    .padding(.vertical, Theme.Spacing.s)
            }
            if let change = weightChange(log) {
                PanelRow(icon: .symbol(change < 0 ? "arrow.down.right" : "arrow.up.right"), title: L("Son 30 günde", "In the last 30 days")) { _ in
                    Value((change > 0 ? "+" : "") + Self.kilograms(change))
                }
            }
            ForEach(log.suffix(3).reversed(), id: \.day) { entry in
                PanelRow(icon: .symbol("scalemass"), title: Self.kilograms(entry.kilograms), hoverable: true) { hovering in
                    if hovering {
                        InlineButton(L("Sil", "Delete"), role: .destructive) {
                            if let date = HabitDays.date(from: entry.day) { life.setWeight(nil, on: date) }
                        }
                    } else {
                        Value(HabitDays.date(from: entry.day).map { $0.formatted(.dateTime.day().month(.abbreviated).locale(Format.locale)) } ?? entry.day)
                    }
                }
            }
            PanelRow(icon: .symbol("plus.circle"), title: L("Kilo gir…", "Log weight…"), titleColor: Theme.textMuted,
                     action: { KomutaSheets.shared.weight = true }) { _ in EmptyView() }
        }
    }

    private var remindersCard: some View {
        KomutaCard(L("Hatırlatmalar", "Reminders")) {
            PanelRow(icon: .symbol("figure.walk"), title: L("Mola hatırlat", "Remind me to take a break"),
                     subtitle: L("\(WellbeingPrefs.breakMinutes) dk aralıksız çalışınca", "after \(WellbeingPrefs.breakMinutes) min without one"),
                     action: { toggleBreak() }) { _ in
                Value(WellbeingPrefs.breakReminder ? L("Açık", "On") : L("Kapalı", "Off"),
                      color: WellbeingPrefs.breakReminder ? Theme.accent : Theme.textMuted)
            }
            .contextMenu { WellbeingMenu() }
            Text(L("Süreyi ve su hedefini ⋯ menüsünden değiştirebilirsin.", "Change the time and the water goal from the ⋯ menu."))
                .font(Theme.small).foregroundStyle(Theme.textMuted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Theme.menuInset)
                .padding(.vertical, Theme.Spacing.xs)
        }
    }

    private func toggleBreak() {
        WellbeingPrefs.breakReminder.toggle()
        if WellbeingPrefs.breakReminder { Notifier.shared.requestPermission(keepSetting: true) }
        now = Date()
    }

    // MARK: Helpers

    private func dayName(_ day: Date, _ calendar: Calendar) -> String {
        if calendar.isDateInToday(day) { return L("Bugün", "Today") }
        if calendar.isDateInYesterday(day) { return L("Dün", "Yesterday") }
        return day.formatted(.dateTime.weekday(.wide).day().month(.abbreviated).locale(Format.locale))
    }

    /// The newest weighing against the latest one at least 30 days older (or the oldest there is).
    private func weightChange(_ log: [(day: String, kilograms: Double)]) -> Double? {
        guard let last = log.last, log.count >= 2, let lastDate = HabitDays.date(from: last.day),
              let monthAgo = Calendar.current.date(byAdding: .day, value: -30, to: lastDate) else { return nil }
        let cutoff = HabitDays.key(monthAgo)
        let base = log.last(where: { $0.day <= cutoff }) ?? log.first
        guard let base, base.day != last.day else { return nil }
        return last.kilograms - base.kilograms
    }

    static func kilograms(_ value: Double) -> String { Format.number(value, maxDigits: 1) + " kg" }
}

/// Today from midnight to midnight: the minutes you were at the Mac as accent marks on a track, the hours under it,
/// and a line at now. One Canvas, so it costs nothing to redraw.
private struct DayTimeline: View {
    let bits: Data
    let now: Int

    var body: some View {
        Canvas { context, size in
            let track = CGRect(x: 0, y: 0, width: size.width, height: Theme.meter * 2)
            context.fill(Path(roundedRect: track, cornerRadius: Theme.dayRadius, style: .continuous), with: .color(Theme.track))
            let perMinute = size.width / CGFloat(ScreenTimeMath.minutesPerDay)
            var run: Int?
            for minute in 0...ScreenTimeMath.minutesPerDay {
                let used = minute < ScreenTimeMath.minutesPerDay && ScreenTimeMath.isSet(bits, minute)
                if used, run == nil { run = minute }
                if !used, let start = run {
                    let rect = CGRect(x: CGFloat(start) * perMinute, y: 0, width: max(CGFloat(minute - start) * perMinute, 1), height: track.height)
                    context.fill(Path(rect), with: .color(Theme.accent))
                    run = nil
                }
            }
            let x = CGFloat(now) * perMinute
            context.fill(Path(CGRect(x: x, y: -Theme.dayGap, width: 1, height: track.height + Theme.dayGap * 2)), with: .color(Theme.text))
            for hour in stride(from: 0, through: 24, by: 6) {
                let label = context.resolve(Text(verbatim: String(format: "%02d", hour)).font(Theme.small).foregroundStyle(Theme.textMuted))
                let point = CGPoint(x: min(max(CGFloat(hour * 60) * perMinute, 0), size.width), y: track.maxY + Theme.Spacing.xs)
                context.draw(label, at: point, anchor: hour == 0 ? .topLeading : hour == 24 ? .topTrailing : .top)
            }
        }
        .frame(height: Theme.meter * 2 + Theme.Spacing.l)
        .accessibilityElement()
        .accessibilityLabel(L("Bugün Mac başında olduğun saatler", "The hours you were at the Mac today"))
    }
}

/// Weighings as a line, lowest at the bottom.
private struct WeightLine: View {
    let values: [Double]

    var body: some View {
        Canvas { context, size in
            guard values.count >= 2, let low = values.min(), let high = values.max() else { return }
            let range = max(high - low, 0.5)
            var path = Path()
            for (index, value) in values.enumerated() {
                let point = CGPoint(x: size.width * CGFloat(index) / CGFloat(values.count - 1),
                                    y: size.height * (1 - CGFloat((value - low) / range)))
                if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            context.stroke(path, with: .color(Theme.accent), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
        }
        .accessibilityHidden(true)
    }
}

/// Health's choices for a menu: the break reminder and its minutes, and the water goal.
struct WellbeingMenu: View {
    var body: some View {
        Toggle(L("Mola hatırlat", "Remind me to take a break"), isOn: Binding(
            get: { WellbeingPrefs.breakReminder },
            set: { on in
                WellbeingPrefs.breakReminder = on
                if on { Notifier.shared.requestPermission(keepSetting: true) }
            }))
        Picker(L("Mola süresi", "Break after"), selection: Binding(get: { WellbeingPrefs.breakMinutes }, set: { WellbeingPrefs.breakMinutes = $0 })) {
            ForEach(WellbeingPrefs.breakChoices, id: \.self) { Text(L("\($0) dk aralıksız", "\($0) min straight")).tag($0) }
        }
        Picker(L("Su hedefi", "Water goal"), selection: Binding(get: { WellbeingPrefs.waterGoal }, set: { WellbeingPrefs.waterGoal = $0 })) {
            ForEach(4...12, id: \.self) { Text(L("Günde \($0) bardak", "\($0) glasses a day")).tag($0) }
        }
    }
}

/// Logging a weighing: kilograms and the day.
struct WeightSheet: View {
    @State private var kilograms: Double?
    @State private var day = Date()
    private let life = LifeStore.shared

    var body: some View {
        KomutaSheet(title: L("Kilo gir", "Log weight"), height: 240, canSave: (kilograms ?? 0) > 0,
                    save: { life.setWeight(kilograms, on: day) }) {
            TextField(L("Kilo (kg)", "Weight (kg)"), value: $kilograms, format: .number, prompt: Text(verbatim: "72,5"))
            DatePicker(L("Gün", "Day"), selection: $day, in: ...Date(), displayedComponents: .date)
        }
        .onAppear { kilograms = life.weightLog.last?.kilograms }
    }
}
