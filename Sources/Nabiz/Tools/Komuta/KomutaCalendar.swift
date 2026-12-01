// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import SwiftUI

typealias CalendarEvent = CalendarAgenda.Event

/// How the calendar page lays out time.
enum CalendarMode: String, CaseIterable, Identifiable {
    case day, week, month, list

    var id: String { rawValue }

    var title: String {
        switch self {
        case .day: L("Gün", "Day")
        case .week: L("Hafta", "Week")
        case .month: L("Ay", "Month")
        case .list: L("Liste", "List")
        }
    }
}

/// The calendar page's place: which view, the day it is around, and the event being added.
@MainActor
@Observable
final class KomutaCalendarModel {
    var mode: CalendarMode = CalendarMode(rawValue: UserDefaults.standard.string(forKey: "komutaCalendarMode") ?? "") ?? .week {
        // Screenshots (with made-up events) don't change the view you keep.
        didSet { if demo == nil { UserDefaults.standard.set(mode.rawValue, forKey: "komutaCalendarMode") } }
    }
    /// The day the view is around (start of day).
    var anchor = Calendar.current.startOfDay(for: Date())
    /// A new event being added, with where it starts.
    var adding: NewEvent?
    /// Made-up events for screenshots (`--demo-calendar`), shown instead of the Mac's.
    var demo: [CalendarEvent]?
    /// A change waiting for an answer: "this event or the ones after it too", or "delete?".
    var asking: CalendarPending?
    /// The last move or resize, the other way round, for ⌘Z.
    var undo: CalendarPending?
    /// Bumped after every change, so the page reads the events again and dragged blocks let go of where they were.
    var revision = 0
    /// The day of the event being dragged, so its column draws over the others while it crosses them.
    var dragDay: Date?

    struct NewEvent: Identifiable {
        let id = UUID()
        let start: Date
        /// Where a drag on the grid ended; otherwise an hour after the start.
        var end: Date?
        var allDay = false
    }

    private var calendar: Calendar { Calendar.current }

    func step(_ direction: Int) {
        let unit: Calendar.Component = mode == .day ? .day : mode == .month ? .month : .weekOfYear
        anchor = calendar.date(byAdding: unit, value: direction, to: anchor) ?? anchor
    }

    func goToday() {
        anchor = calendar.startOfDay(for: Date())
        today = anchor
    }

    /// The day it was when the view was last on today: the app runs for days, so a calendar left on today follows
    /// the date (one moved to another day on purpose stays there).
    @ObservationIgnored private var today = Calendar.current.startOfDay(for: Date())

    func followToday() {
        let now = calendar.startOfDay(for: Date())
        guard anchor == today, now != today else { return }
        goToday()
    }

    func open(_ day: Date, as mode: CalendarMode) {
        anchor = calendar.startOfDay(for: day)
        self.mode = mode
    }

    /// The days on screen, first to last.
    var days: [Date] {
        switch mode {
        case .day: [anchor]
        case .week: CalendarLayout.week(of: anchor, calendar: calendar)
        case .month: CalendarLayout.monthGrid(for: anchor, calendar: calendar)
        case .list: (0..<35).compactMap { calendar.date(byAdding: .day, value: $0, to: anchor) }
        }
    }

    var range: DateInterval {
        let days = days
        let start = days.first ?? anchor
        let end = calendar.date(byAdding: .day, value: 1, to: days.last ?? anchor) ?? start
        return DateInterval(start: start, end: end)
    }

    /// "November 2026", "30 Nov – 6 Dec 2026", "Monday, 30 November 2026".
    var title: String {
        let locale = Format.locale
        switch mode {
        case .month:
            return anchor.formatted(.dateTime.month(.wide).year().locale(locale))
        case .day:
            return anchor.formatted(.dateTime.weekday(.wide).day().month(.wide).year().locale(locale))
        case .week, .list:
            let first = days.first ?? anchor, last = days.last ?? anchor
            let sameMonth = calendar.isDate(first, equalTo: last, toGranularity: .month)
            let start = sameMonth ? first.formatted(.dateTime.day().locale(locale)) : first.formatted(.dateTime.day().month(.abbreviated).locale(locale))
            let span = "\(start) – \(last.formatted(.dateTime.day().month(.abbreviated).year().locale(locale)))"
            guard mode == .week else { return span }
            let week = calendar.component(.weekOfYear, from: anchor)
            return L("\(span) · \(week). hafta", "\(span) · week \(week)")
        }
    }

    /// Where a new event starts when added from the bar: the next half hour on the day on screen.
    var nextSlot: Date {
        let now = Date()
        let base = calendar.isDate(anchor, inSameDayAs: now) ? now : (calendar.date(bySettingHour: 9, minute: 0, second: 0, of: anchor) ?? anchor)
        let minute = calendar.component(.minute, from: base)
        let rounded = calendar.date(byAdding: .minute, value: (30 - minute % 30) % 30, to: base) ?? base
        return calendar.date(bySetting: .second, value: 0, of: rounded) ?? rounded
    }
}

/// The calendar's arithmetic, kept apart from the views so it can be tested.
enum CalendarLayout {
    /// The week `date` is in, from the locale's first weekday (Monday in Turkey).
    static func week(of date: Date, calendar: Calendar) -> [Date] {
        let start = calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? calendar.startOfDay(for: date)
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }

    /// Six weeks from the start of the week the month begins in: a month's grid with its edges filled in.
    static func monthGrid(for date: Date, calendar: Calendar) -> [Date] {
        let first = calendar.dateInterval(of: .month, for: date)?.start ?? calendar.startOfDay(for: date)
        let start = calendar.dateInterval(of: .weekOfYear, for: first)?.start ?? first
        return (0..<42).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }

    /// How many of the grid's six weeks hold a day of the month (four to six).
    static func weeks(in grid: [Date], month: Date, calendar: Calendar) -> Int {
        let last = grid.lastIndex { calendar.isDate($0, equalTo: month, toGranularity: .month) } ?? 41
        return last / 7 + 1
    }

    struct Slot: Equatable {
        let column: Int
        let columns: Int
    }

    /// Side-by-side columns for timed events that overlap, like Calendar.app: each event takes the first free column of
    /// its group, and every event in a group shares the group's number of columns.
    static func columns(_ spans: [(start: Date, end: Date)]) -> [Slot] {
        var result = Array(repeating: Slot(column: 0, columns: 1), count: spans.count)
        let order = spans.indices.sorted { spans[$0].start != spans[$1].start ? spans[$0].start < spans[$1].start : spans[$0].end > spans[$1].end }
        var group: [Int] = []
        var groupEnd = Date.distantPast
        var columnEnds: [Date] = []
        func close() {
            for index in group { result[index] = Slot(column: result[index].column, columns: max(columnEnds.count, 1)) }
            group = []
            columnEnds = []
        }
        for index in order {
            let span = spans[index]
            if !group.isEmpty && span.start >= groupEnd { close() }
            let column: Int
            if let free = columnEnds.firstIndex(where: { $0 <= span.start }) {
                columnEnds[free] = span.end
                column = free
            } else {
                columnEnds.append(span.end)
                column = columnEnds.count - 1
            }
            result[index] = Slot(column: column, columns: 1)
            group.append(index)
            groupEnd = max(groupEnd, span.end)
        }
        close()
        return result
    }

    /// Gaps of at least `minimum` between busy times, inside `from`…`to`.
    static func free(busy: [(start: Date, end: Date)], from: Date, to: Date, minimum: TimeInterval = 30 * 60) -> [DateInterval] {
        var cursor = from
        var gaps: [DateInterval] = []
        for span in busy.sorted(by: { $0.start < $1.start }) where span.end > cursor {
            if span.start >= to { break }
            if span.start.timeIntervalSince(cursor) >= minimum { gaps.append(DateInterval(start: cursor, end: min(span.start, to))) }
            cursor = max(cursor, span.end)
        }
        if to.timeIntervalSince(cursor) >= minimum { gaps.append(DateInterval(start: cursor, end: to)) }
        return gaps
    }

    /// "1 h 30 min", "45 min", "2 h".
    static func duration(_ seconds: TimeInterval) -> String {
        let minutes = Int(seconds / 60)
        let hours = minutes / 60, rest = minutes % 60
        if hours == 0 { return L("\(rest) dk", "\(rest) min") }
        return rest == 0 ? L("\(hours) sa", "\(hours) h") : L("\(hours) sa \(rest) dk", "\(hours) h \(rest) min")
    }

    /// "10:00–11:30".
    static func timeRange(_ event: CalendarEvent) -> String {
        if event.allDay { return L("Tüm gün", "All day") }
        let style = Date.FormatStyle(date: .omitted, time: .shortened).locale(Format.locale)
        return "\(event.start.formatted(style))–\(event.end.formatted(style))"
    }
}

// MARK: - Bar

/// Komuta's bar on the calendar page: the period on screen, back / today / forward, the views, and a new event.
struct KomutaCalendarBar: View {
    @Bindable var model: KomutaCalendarModel
    @AppStorage(Prefs.calendarHidden) private var hidden = ""
    private let agenda = CalendarAgenda.shared

    var body: some View {
        HStack(spacing: Theme.Spacing.s) {
            Text(verbatim: model.title).font(Theme.bodyStrong).foregroundStyle(Theme.text).lineLimit(1)
                .contentTransition(.numericText())
            Spacer(minLength: 0)
            HStack(spacing: BarButton.spacing) {
                BarButton(symbol: "chevron.left", help: L("Önceki  ←", "Previous  ←")) { model.step(-1) }
                Button(L("Bugün", "Today")) { model.goToday() }
                    .buttonStyle(TextButtonStyle(font: Theme.body, color: Theme.text))
                    .padding(.horizontal, Theme.Spacing.xs)
                    .help(L("Bugüne dön  T", "Back to today  T"))
                BarButton(symbol: "chevron.right", help: L("Sonraki  →", "Next  →")) { model.step(1) }
            }
            Picker(L("Görünüm", "View"), selection: $model.mode) {
                ForEach(CalendarMode.allCases) { Text(verbatim: $0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .help(L("Gün D · Hafta W · Ay M · Liste L", "Day D · Week W · Month M · List L"))
            HStack(spacing: BarButton.spacing) {
                BarButton(symbol: "plus", help: L("Yeni etkinlik  N", "New event  N")) {
                    model.adding = .init(start: model.nextSlot)
                }
                .disabled(!model.canAdd)
                BarMenu(symbol: "ellipsis", help: L("Daha fazla", "More")) {
                    if agenda.calendars.count > 1 {
                        Button(L("Bütün takvimleri göster", "Show every calendar"), systemImage: "eye") {
                            hidden = ""
                            agenda.reload()
                        }
                        .disabled(hidden.isEmpty)
                    }
                    // The calendars to show, under the account each comes from.
                    ForEach(agenda.accounts) { account in
                        Section(account.title == account.kind ? account.title : "\(account.title) · \(account.kind)") {
                            ForEach(agenda.calendars.filter { account.calendars.contains($0.id) }, id: \.id) { calendar in
                                Toggle(calendar.title, isOn: shown(calendar.id))
                            }
                        }
                    }
                    if !agenda.accounts.isEmpty { Divider() }
                    Button(L("Google ya da başka bir hesap ekle…", "Add Google or another account…"), systemImage: "person.crop.circle.badge.plus") {
                        agenda.addAccount()
                    }
                    Button(L("Takvim uygulamasını aç", "Open Calendar"), systemImage: "calendar") { agenda.openInCalendar() }
                    Button(L("Takvim ayarları…", "Calendar settings…"), systemImage: "gearshape") { SettingsWindow.show(.calendar) }
                }
            }
        }
    }

    private func shown(_ id: String) -> Binding<Bool> {
        Binding(get: { !hidden.split(separator: ",").contains(Substring(id)) }, set: { show in
            var set = Set(hidden.split(separator: ",").map(String.init))
            if show { set.remove(id) } else { set.insert(id) }
            hidden = set.sorted().joined(separator: ",")
            agenda.reload()
        })
    }
}

// MARK: - Page

struct KomutaCalendarPage: View {
    @Bindable var model: KomutaCalendarModel
    @AppStorage(Prefs.calendarEnabled) private var enabled = false
    @AppStorage(Prefs.calendarHidden) private var hidden = ""
    private let agenda = CalendarAgenda.shared
    @State private var events: [CalendarEvent] = []
    /// How much room there is: buckets, so resizing doesn't redraw the calendar on every pixel.
    @State private var room = Room.narrow

    enum Room { case narrow, medium, wide }

    var body: some View {
        Group {
            if model.demo == nil && (!enabled || !agenda.authorized) {
                CalendarAccess(enabled: enabled, denied: agenda.denied) {
                    enabled = true
                    agenda.update()
                }
            } else {
                HStack(spacing: 0) {
                    main.frame(maxWidth: .infinity, maxHeight: .infinity)
                    if showsSide {
                        Rectangle().fill(Theme.hairline).frame(width: 1)
                        CalendarSide(model: model, visible: events)
                            .frame(width: Theme.calendarSide)
                    }
                }
            }
        }
        .onGeometryChange(for: Room.self) { $0.size.width >= 980 ? .wide : $0.size.width >= 640 ? .medium : .narrow } action: { room = $0 }
        .onAppear { model.followToday() }
        // Read at once (not in a task) so a moved event is in its new place in the same frame its drag lets go.
        .onAppear { load() }
        .onChange(of: loadKey) { load() }
        .onAppear { if enabled { agenda.update() } }
        .sheet(item: $model.adding) { CalendarNewEventSheet(model: model, start: $0.start, end: $0.end, allDay: $0.allDay) }
        .modifier(CalendarAskModifier(model: model))
        .environment(model)
        .background {
            CalendarKeys { model.key(code: $0, flags: $1, characters: $2) }
            Group {
                Button("") { model.step(-1) }.keyboardShortcut(.leftArrow, modifiers: .command)
                Button("") { model.step(1) }.keyboardShortcut(.rightArrow, modifiers: .command)
                Button("") { model.goToday() }.keyboardShortcut("t", modifiers: .command)
                Button("") { if model.canAdd { model.adding = .init(start: model.nextSlot) } }.keyboardShortcut("n", modifiers: .command)
                Button("") { model.mode = .day }.keyboardShortcut("1", modifiers: .command)
                Button("") { model.mode = .week }.keyboardShortcut("2", modifiers: .command)
                Button("") { model.mode = .month }.keyboardShortcut("3", modifiers: .command)
                Button("") { model.mode = .list }.keyboardShortcut("4", modifiers: .command)
            }
            .hidden()
        }
    }

    /// The side column: beside the week and month when there's room, beside a single day sooner (one column needs
    /// less), never beside the list (it is a list itself).
    private var showsSide: Bool {
        switch model.mode {
        case .list: false
        case .day: room != .narrow
        case .week, .month: room == .wide
        }
    }

    @ViewBuilder private var main: some View {
        if allHidden {
            KomutaEmpty(symbol: "eye.slash", title: L("Bütün takvimler gizli", "Every calendar is hidden"),
                        text: L("Görmek istediklerini ⋯ menüsünden ya da yandaki listeden aç.", "Turn the ones you want on in the ⋯ menu or the list beside."),
                        button: L("Hepsini göster", "Show them all")) {
                hidden = ""
                agenda.reload()
            }
        } else {
            switch model.mode {
            case .day, .week: CalendarTimeGrid(model: model, days: model.days, events: events)
            case .month: CalendarMonthGrid(model: model, events: events)
            case .list: CalendarList(model: model, events: events)
            }
        }
    }

    /// Every calendar turned off: say so, instead of an empty week that looks like a free one.
    private var allHidden: Bool {
        guard model.demo == nil, !agenda.calendars.isEmpty else { return false }
        let off = Set(hidden.split(separator: ",").map(String.init))
        return agenda.calendars.allSatisfy { off.contains($0.id) }
    }

    private var loadKey: String {
        let range = model.range
        return "\(range.start.timeIntervalSince1970)|\(range.end.timeIntervalSince1970)|\(agenda.revision)|\(hidden)|\(agenda.authorized)|\(model.revision)"
    }

    private func load() {
        let range = model.range
        if let demo = model.demo {
            let off = Set(hidden.split(separator: ",").map(String.init))
            events = demo.filter { $0.end > range.start && $0.start < range.end && !off.contains($0.calendarID) }
                .sorted { ($0.allDay ? 0 : 1, $0.start) < ($1.allDay ? 0 : 1, $1.start) }
        } else {
            events = agenda.events(from: range.start, to: range.end)
        }
    }
}

/// The calendar isn't on, or macOS said no: what it gives you and the one thing to do.
private struct CalendarAccess: View {
    let enabled: Bool
    let denied: Bool
    let turnOn: () -> Void

    var body: some View {
        VStack(spacing: Theme.Spacing.m) {
            Image(systemName: "calendar").font(Theme.title).foregroundStyle(Theme.textMuted)
            Text(denied ? L("Takvim izni kapalı", "No calendar access") : L("Takvimini bağla", "Connect your calendar"))
                .font(Theme.bodyStrong).foregroundStyle(Theme.text)
            Text(L("Hafta, ay, gün ve liste görünümü; toplantıya tek tıkla katılma, boş zamanların ve buradan etkinlik ekleme. Mac'e eklediğin Google, iCloud ve Outlook takvimlerinin hepsi burada görünür; takvimin bu Mac'te kalır.",
                   "Week, month, day and list views; join a call in one click, see your free time and add events from here. Every Google, iCloud and Outlook calendar on your Mac shows here; your calendar stays on this Mac."))
                .font(Theme.small).foregroundStyle(Theme.textMuted).multilineTextAlignment(.center)
                .frame(maxWidth: Theme.komutaColumn * 1.5)
            if denied {
                Button(L("Sistem Ayarları'nda izin ver…", "Allow in System Settings…")) {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") { NSWorkspace.shared.open(url) }
                }
            } else {
                Button(enabled ? L("İzin ver…", "Allow…") : L("Takvimi bağla", "Connect the calendar"), action: turnOn)
                    .buttonStyle(.borderedProminent)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Day and week

/// Day columns under one time line: all-day events on top, timed ones as blocks, overlapping ones side by side, and a
/// line at the present moment. Drag on an empty time to add an event there (or double-click); drag an event to move
/// it, its bottom edge to make it longer or shorter.
private struct CalendarTimeGrid: View {
    let model: KomutaCalendarModel
    let days: [Date]
    let events: [CalendarEvent]
    private let calendar = Calendar.current

    var body: some View {
        VStack(spacing: 0) {
            CalendarDayHeaders(model: model, days: days)
            if !allDay.isEmpty {
                CalendarAllDayRow(model: model, days: days, events: allDay)
            }
            Rectangle().fill(Theme.hairline).frame(height: 1)
            ScrollViewReader { proxy in
                ScrollView {
                    // An hour a row, each with its id, as the scroll view's own content so it can scroll to one; the
                    // grid is drawn over them.
                    VStack(spacing: 0) {
                        ForEach(0..<24, id: \.self) { hour in
                            Color.clear.frame(height: Theme.calendarHour).id(hour)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .overlay(alignment: .topLeading) {
                        GeometryReader { geometry in grid(width: geometry.size.width) }
                    }
                }
                .scrollIndicators(.never)
                // After the first layout, or the hours aren't there to scroll to yet.
                .task(id: "\(model.anchor)|\(model.mode)") {
                    try? await Task.sleep(for: .milliseconds(80))
                    proxy.scrollTo(firstHour, anchor: .top)
                }
            }
        }
    }

    /// All-day events, and timed ones a day or longer (a three-day conference), go in the row on top.
    private var allDay: [CalendarEvent] { events.filter(Self.onTop) }

    static func onTop(_ event: CalendarEvent) -> Bool { event.allDay || event.end.timeIntervalSince(event.start) >= 24 * 3600 }

    /// Opens an hour before now on today, otherwise at 8.
    private var firstHour: Int {
        days.contains(where: calendar.isDateInToday) ? max(calendar.component(.hour, from: Date()) - 1, 0) : 8
    }

    private func grid(width: CGFloat) -> some View {
        let column = (width - Theme.calendarGutter) / CGFloat(max(days.count, 1))
        let today = days.firstIndex(where: calendar.isDateInToday)
        return ZStack(alignment: .topLeading) {
            CalendarHourLines(showsNow: today != nil)
            ForEach(Array(days.enumerated()), id: \.offset) { index, day in
                CalendarDayColumn(model: model, day: day, index: index, count: days.count, events: timed(on: day), width: column)
                    .frame(width: column, height: Theme.calendarHour * 24)
                    .offset(x: Theme.calendarGutter + column * CGFloat(index))
                    // The column of an event being dragged draws over the others, so it stays on top as it crosses them.
                    .zIndex(model.dragDay == day ? 1 : 0)
            }
            if let today {
                CalendarNowLine(today: today, column: column).zIndex(2)
            }
        }
    }

    private func timed(on day: Date) -> [CalendarEvent] {
        let end = calendar.date(byAdding: .day, value: 1, to: day) ?? day
        return events.filter { !Self.onTop($0) && $0.start < end && $0.end > day }
    }
}

/// "Mon 30" over each column; today's number in the accent circle. A click opens that day.
private struct CalendarDayHeaders: View {
    let model: KomutaCalendarModel
    let days: [Date]
    private let calendar = Calendar.current

    var body: some View {
        HStack(spacing: 0) {
            // Only as tall as the names: a bare Color.clear would stretch the row down the page.
            Color.clear.frame(width: Theme.calendarGutter, height: 0)
            ForEach(days, id: \.self) { day in
                let today = calendar.isDateInToday(day)
                let weekend = calendar.isDateInWeekend(day)
                Button {
                    if model.mode == .week { model.open(day, as: .day) }
                } label: {
                    HStack(spacing: Theme.Spacing.xs) {
                        Text(verbatim: day.formatted(.dateTime.weekday(days.count == 1 ? .wide : .abbreviated).locale(Format.locale)))
                            .font(Theme.small).foregroundStyle(today ? Theme.text : Theme.textMuted)
                        Text(verbatim: day.formatted(.dateTime.day().locale(Format.locale)))
                            .font(today ? Theme.bodyStrong : Theme.body).monospacedDigit()
                            .foregroundStyle(today ? .white : weekend ? Theme.textMuted : Theme.text)
                            .frame(minWidth: Theme.calendarBlock + Theme.Spacing.xs, minHeight: Theme.calendarBlock + Theme.Spacing.xs)
                            .background(today ? Theme.accent : .clear, in: Circle())
                    }
                    .frame(maxWidth: .infinity, minHeight: Theme.shellRow + Theme.Spacing.s)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(model.mode == .week ? L("Bu günü aç", "Open this day") : "")
            }
        }
    }
}

/// All-day events above the hours as bars across their days, three lines at most and "+N" for the rest (a click
/// shows them all).
private struct CalendarAllDayRow: View {
    let model: KomutaCalendarModel
    let days: [Date]
    let events: [CalendarEvent]
    @State private var expanded = false
    private let calendar = Calendar.current
    private static let line = Theme.calendarChip + Theme.Spacing.xs / 2

    var body: some View {
        let row = CalendarLayout.row(events.map { (start: $0.start, end: $0.end, allDay: true) }, days: days, room: expanded ? 12 : 3, calendar: calendar)
        HStack(alignment: .top, spacing: 0) {
            Button {
                expanded.toggle()
            } label: {
                Text(L("tüm gün", "all day")).font(Theme.small).foregroundStyle(Theme.textMuted)
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
            .buttonStyle(.plain)
            .disabled(!expanded && row.more.allSatisfy { $0 == 0 })
            .frame(width: Theme.calendarGutter - Theme.Spacing.s, alignment: .trailing)
            .padding(.trailing, Theme.Spacing.s)
            GeometryReader { geometry in
                let column = geometry.size.width / CGFloat(max(days.count, 1))
                ZStack(alignment: .topLeading) {
                    ForEach(row.bars, id: \.index) { bar in
                        CalendarChip(event: events[bar.index], model: model, filled: true)
                            .frame(width: column * CGFloat(bar.last - bar.first + 1) - Theme.Spacing.xs)
                            .offset(x: column * CGFloat(bar.first) + Theme.Spacing.xs / 2, y: CGFloat(bar.lane) * Self.line)
                    }
                    ForEach(Array(row.more.enumerated()), id: \.offset) { index, more in
                        if more > 0 {
                            Button(L("+\(more) daha", "+\(more) more")) { expanded = true }
                                .buttonStyle(TextButtonStyle(font: Theme.small, color: Theme.textMuted))
                                .frame(height: Theme.calendarChip)
                                .offset(x: column * CGFloat(index) + Theme.Spacing.xs, y: CGFloat(max(row.lanes - 1, 0)) * Self.line)
                        }
                    }
                }
            }
            .frame(height: CGFloat(max(row.lanes, 1)) * Self.line)
        }
        .padding(.vertical, Theme.Spacing.xs)
    }
}

/// The hours down the side and a hairline across at each; the hour next to the present moment steps aside for it.
private struct CalendarHourLines: View {
    let showsNow: Bool

    var body: some View {
        if showsNow {
            TimelineView(.everyMinute) { context in lines(now: context.date) }
        } else {
            lines(now: nil)
        }
    }

    private func lines(now: Date?) -> some View {
        let minute = now.map { Int($0.timeIntervalSince(Calendar.current.startOfDay(for: $0)) / 60) }
        return ZStack(alignment: .topLeading) {
            Color.clear.frame(height: Theme.calendarHour * 24)
            ForEach(1..<24, id: \.self) { hour in
                let y = Theme.calendarHour * CGFloat(hour)
                Rectangle().fill(Theme.hairline).frame(height: 1)
                    .padding(.leading, Theme.calendarGutter)
                    .offset(y: y)
                if minute.map({ abs($0 - hour * 60) >= 15 }) ?? true {
                    Text(verbatim: Self.label(hour)).font(Theme.small).monospacedDigit().foregroundStyle(Theme.textMuted)
                        .frame(width: Theme.calendarGutter - Theme.Spacing.s, alignment: .trailing)
                        .offset(y: y - Theme.Spacing.s)
                }
            }
        }
    }

    static func label(_ hour: Int) -> String {
        let date = Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: Date()) ?? Date()
        return date.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(Format.locale))
    }
}

/// One day's events as blocks, today faintly filled. A drag on an empty time sketches a new event and opens it to be
/// named; a double click adds one at that time.
private struct CalendarDayColumn: View {
    let model: KomutaCalendarModel
    let day: Date
    let index: Int
    let count: Int
    let events: [CalendarEvent]
    let width: CGFloat
    /// The event being sketched, in minutes after midnight.
    @State private var sketch: (start: Int, end: Int)?
    private let calendar = Calendar.current

    var body: some View {
        let slots = CalendarLayout.columns(events.map { (start: max($0.start, day), end: min($0.end, dayEnd)) })
        ZStack(alignment: .topLeading) {
            Rectangle()
                .fill(calendar.isDateInToday(day) ? Theme.track : .clear)
                .contentShape(Rectangle())
                .onTapGesture(count: 2) { point in
                    if model.canAdd { model.adding = .init(start: time(at: point.y)) }
                }
                .gesture(create, including: model.canAdd ? .all : .subviews)
            Rectangle().fill(Theme.hairline).frame(width: 1)
            ForEach(Array(events.enumerated()), id: \.element.id) { index, event in
                let frame = frame(event, slot: slots[index])
                CalendarBlock(model: model, event: event, day: day, height: frame.height, column: width, index: self.index, count: count)
                    .frame(width: frame.width)
                    .offset(x: frame.minX, y: frame.minY)
            }
            if let sketch {
                CalendarSketch(start: date(sketch.start), end: date(sketch.end))
                    .frame(width: width - Theme.Spacing.xs - 2, height: CGFloat(sketch.end - sketch.start) / 60 * Theme.calendarHour - 2)
                    .offset(x: Theme.Spacing.xs / 2 + 1, y: CGFloat(sketch.start) / 60 * Theme.calendarHour + 1)
            }
        }
    }

    private var create: some Gesture {
        DragGesture(minimumDistance: Theme.Spacing.xs)
            .onChanged { value in
                let span = CalendarLayout.span(from: value.startLocation.y, to: value.location.y, hour: Theme.calendarHour)
                sketch = (span.start, span.end)
            }
            .onEnded { _ in
                guard let sketch else { return }
                self.sketch = nil
                model.adding = .init(start: date(sketch.start), end: date(sketch.end))
            }
    }

    private var dayEnd: Date { calendar.date(byAdding: .day, value: 1, to: day) ?? day }

    private func date(_ minutes: Int) -> Date { calendar.date(byAdding: .minute, value: minutes, to: day) ?? day }

    private func frame(_ event: CalendarEvent, slot: CalendarLayout.Slot) -> CGRect {
        let start = max(event.start, day), end = min(event.end, dayEnd)
        let top = CGFloat(start.timeIntervalSince(day) / 3600) * Theme.calendarHour
        let height = max(CGFloat(end.timeIntervalSince(start) / 3600) * Theme.calendarHour, Theme.calendarBlock) - 2
        let inner = width - Theme.Spacing.xs * 2
        let share = inner / CGFloat(slot.columns)
        return CGRect(x: Theme.Spacing.xs / 2 + share * CGFloat(slot.column) + 1, y: top + 1, width: share - 2, height: height)
    }

    /// The time at a point down the column, to the quarter hour.
    private func time(at y: CGFloat) -> Date {
        let minutes = Int((y / Theme.calendarHour * 60 / 15).rounded(.down)) * 15
        return date(min(max(minutes, 0), 24 * 60 - 15))
    }
}

/// The event a drag is sketching: its time and length, in the accent, until it is let go and named.
private struct CalendarSketch: View {
    let start: Date
    let end: Date

    var body: some View {
        let style = Date.FormatStyle(date: .omitted, time: .shortened).locale(Format.locale)
        VStack(alignment: .leading, spacing: 0) {
            Text(L("Yeni etkinlik", "New event")).font(Theme.smallStrong).foregroundStyle(Theme.text).lineLimit(1)
            Text(verbatim: "\(start.formatted(style))–\(end.formatted(style)) · \(CalendarLayout.duration(end.timeIntervalSince(start)))")
                .font(Theme.small).monospacedDigit().foregroundStyle(Theme.textMuted).lineLimit(1)
        }
        .padding(.horizontal, Theme.Spacing.xs)
        .padding(.vertical, Theme.Spacing.xs / 2)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.accent.opacity(0.18), in: RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous).strokeBorder(Theme.accent) }
        .allowsHitTesting(false)
    }
}

/// A timed event: its calendar's colour as a bar and a light fill, the title, then the time and place when there's room.
/// A click shows the whole event; one you can change moves by dragging (to the quarter hour, and across days in the
/// week) and lengthens or shortens by its bottom edge, saying the new time as it goes.
private struct CalendarBlock: View {
    let model: KomutaCalendarModel
    let event: CalendarEvent
    let day: Date
    let height: CGFloat
    /// A day column's width, for moving across days.
    let column: CGFloat
    let index: Int
    let count: Int
    @State private var showing = false
    @State private var hovering = false
    /// Where a drag has it so far: minutes later (or earlier), days across, and minutes longer.
    @State private var moved = 0
    @State private var across = 0
    @State private var stretched = 0
    @State private var dragging = false
    @State private var resizeCursor = false
    private let calendar = Calendar.current

    var body: some View {
        let start = shifted(event.start)
        let end = shifted(event.end).addingTimeInterval(TimeInterval(stretched * 60))
        let shownHeight = max(height + CGFloat(stretched) / 60 * Theme.calendarHour, Theme.calendarBlock - 2)
        let short = shownHeight < Theme.calendarHour * 0.75
        HStack(alignment: .top, spacing: Theme.Spacing.xs) {
            RoundedRectangle(cornerRadius: 1.5, style: .continuous).fill(event.color).frame(width: 3) // nabiz-ui: ignore the calendar colour's thin bar, as in Calendar.app
            VStack(alignment: .leading, spacing: 0) {
                if short {
                    Text(verbatim: "\(event.title)  \(start.formatted(date: .omitted, time: .shortened))")
                        .font(Theme.small).foregroundStyle(Theme.text).lineLimit(1)
                } else {
                    Text(verbatim: event.title).font(Theme.smallStrong).foregroundStyle(Theme.text)
                        .lineLimit(shownHeight > Theme.calendarHour * 1.5 ? 3 : 2) // nabiz-ui: ignore an event block, not a panel row
                    Text(verbatim: range(start, end)).font(Theme.small).monospacedDigit()
                        .foregroundStyle(dragging ? Theme.text : Theme.textMuted).lineLimit(1)
                    if let location = event.location, shownHeight > Theme.calendarHour * 1.4 {
                        Text(verbatim: location).font(Theme.small).foregroundStyle(Theme.textMuted).lineLimit(1)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, short ? 1 : Theme.Spacing.xs / 2) // nabiz-ui: ignore one point keeps a 20 pt block's line inside it
        .padding(.trailing, Theme.Spacing.xs)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .frame(height: shownHeight, alignment: .top)
        .background(event.color.opacity(hovering || showing || dragging ? 0.32 : 0.2), in: RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous))
        .overlay {
            if dragging { RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous).strokeBorder(event.color) }
        }
        .overlay(alignment: .bottom) { if event.changeable && height >= Theme.calendarBlock { handle } }
        .opacity(event.end < Date() && !dragging ? 0.6 : 1)
        .contentShape(Rectangle())
        .offset(x: CGFloat(across) * column, y: CGFloat(moved) / 60 * Theme.calendarHour)
        .onHover { hovering = $0 }
        .gesture(move, including: event.changeable ? .all : .subviews)
        .onTapGesture { showing = true }
        .popover(isPresented: $showing, arrowEdge: .trailing) { CalendarEventCard(event: event, model: model) }
        .onChange(of: model.revision) { reset() }
        .help("\(event.title) · \(CalendarLayout.timeRange(event))")
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private func shifted(_ date: Date) -> Date {
        (calendar.date(byAdding: .day, value: across, to: date) ?? date).addingTimeInterval(TimeInterval(moved * 60))
    }

    private func range(_ start: Date, _ end: Date) -> String {
        let style = Date.FormatStyle(date: .omitted, time: .shortened).locale(Format.locale)
        return "\(start.formatted(style))–\(end.formatted(style))"
    }

    private func reset() {
        moved = 0
        across = 0
        stretched = 0
    }

    private var move: some Gesture {
        DragGesture(minimumDistance: Theme.Spacing.xs)
            .onChanged { value in
                if !dragging {
                    dragging = true
                    model.dragDay = day
                }
                moved = CalendarLayout.minutes(value.translation.height, hour: Theme.calendarHour)
                let days = column > 0 ? Int((value.translation.width / column).rounded()) : 0
                across = min(max(days, -index), count - 1 - index)
            }
            .onEnded { _ in
                dragging = false
                model.dragDay = nil
                save()
            }
    }

    /// The bottom edge: a resize cursor, and a drag that moves only the end, never shorter than a quarter hour.
    private var handle: some View {
        Color.clear
            .frame(height: Theme.Spacing.s)
            .contentShape(Rectangle())
            .onHover { inside in
                guard inside != resizeCursor else { return }
                resizeCursor = inside
                if inside { NSCursor.resizeUpDown.push() } else { NSCursor.pop() }
            }
            .onDisappear { if resizeCursor { NSCursor.pop(); resizeCursor = false } }
            .gesture(
                DragGesture(minimumDistance: 1)
                    .onChanged { value in
                        dragging = true
                        let length = Int(event.end.timeIntervalSince(event.start) / 60)
                        stretched = max(CalendarLayout.minutes(value.translation.height, hour: Theme.calendarHour), 15 - length)
                    }
                    .onEnded { _ in
                        dragging = false
                        save()
                    }
            )
    }

    private func save() {
        guard moved != 0 || across != 0 || stretched != 0 else { return }
        var change = CalendarAgenda.Change(event)
        change.start = shifted(event.start)
        change.end = shifted(event.end).addingTimeInterval(TimeInterval(stretched * 60))
        model.request(event, change)
    }
}

/// The present moment: a line across today's column with a dot at its start, faint across the other days, and the
/// time in the hours' column.
private struct CalendarNowLine: View {
    let today: Int
    let column: CGFloat

    var body: some View {
        TimelineView(.everyMinute) { context in
            let start = Calendar.current.startOfDay(for: context.date)
            let y = CGFloat(context.date.timeIntervalSince(start) / 3600) * Theme.calendarHour
            ZStack(alignment: .topLeading) {
                Rectangle().fill(Theme.accent.opacity(0.35)).frame(height: 1)
                    .padding(.leading, Theme.calendarGutter)
                    .offset(y: y - 0.5)
                ZStack(alignment: .leading) {
                    Rectangle().fill(Theme.accent).frame(height: 2)
                    Circle().fill(Theme.accent).frame(width: Theme.Spacing.s, height: Theme.Spacing.s)
                        .offset(x: -Theme.Spacing.xs)
                }
                .frame(width: column, height: Theme.Spacing.s)
                .offset(x: Theme.calendarGutter + column * CGFloat(today), y: y - Theme.Spacing.xs)
                Text(verbatim: context.date.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(Format.locale)))
                    .font(Theme.smallStrong).monospacedDigit().foregroundStyle(.white)
                    .padding(.horizontal, Theme.Spacing.xs)
                    .background(Theme.accent, in: Capsule())
                    .frame(width: Theme.calendarGutter - Theme.Spacing.xs, alignment: .trailing)
                    .offset(y: y - Theme.Spacing.s)
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Month

/// The month as weeks of day squares; events as lines in each week, all-day and multi-day ones as bars across their
/// days, and "+N more" when a day is full. A click on a day opens it, a double click adds an event.
private struct CalendarMonthGrid: View {
    let model: KomutaCalendarModel
    let events: [CalendarEvent]
    private let calendar = Calendar.current

    var body: some View {
        let grid = CalendarLayout.monthGrid(for: model.anchor, calendar: calendar)
        let weeks = CalendarLayout.weeks(in: grid, month: model.anchor, calendar: calendar)
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(grid.prefix(7), id: \.self) { day in
                    Text(verbatim: day.formatted(.dateTime.weekday(.abbreviated).locale(Format.locale)))
                        .font(Theme.small).foregroundStyle(Theme.textMuted)
                        .frame(maxWidth: .infinity, minHeight: Theme.shellRow)
                }
            }
            Rectangle().fill(Theme.hairline).frame(height: 1)
            GeometryReader { geometry in
                let height = (geometry.size.height - CGFloat(weeks - 1)) / CGFloat(weeks)
                VStack(spacing: 0) {
                    ForEach(0..<weeks, id: \.self) { week in
                        let days = Array(grid[week * 7 ..< week * 7 + 7])
                        CalendarMonthWeek(model: model, days: days, events: events(in: days), height: height)
                            .frame(height: height)
                        if week < weeks - 1 { Rectangle().fill(Theme.hairline).frame(height: 1) }
                    }
                }
            }
        }
    }

    private func events(in days: [Date]) -> [CalendarEvent] {
        guard let first = days.first, let last = days.last, let end = calendar.date(byAdding: .day, value: 1, to: last) else { return [] }
        return events.filter { $0.start < end && $0.end > first }
    }
}

/// A week of the month: seven squares with their numbers, and the week's events laid over them in lines.
private struct CalendarMonthWeek: View {
    let model: KomutaCalendarModel
    let days: [Date]
    let events: [CalendarEvent]
    let height: CGFloat
    private let calendar = Calendar.current
    private static let header = Theme.calendarBlock + Theme.Spacing.s
    private static let line = Theme.calendarChip + Theme.Spacing.xs / 2

    var body: some View {
        let room = max(Int((height - Self.header - Theme.Spacing.xs) / Self.line), 0)
        let row = CalendarLayout.row(events.map { (start: $0.start, end: $0.end, allDay: $0.allDay) }, days: days, room: room, calendar: calendar)
        GeometryReader { geometry in
            let column = geometry.size.width / 7
            ZStack(alignment: .topLeading) {
                HStack(spacing: 0) {
                    ForEach(Array(days.enumerated()), id: \.offset) { index, day in
                        CalendarMonthDay(model: model, day: day)
                        if index < 6 { Rectangle().fill(Theme.hairline).frame(width: 1) }
                    }
                }
                ForEach(row.bars, id: \.index) { bar in
                    let event = events[bar.index]
                    CalendarChip(event: event, model: model, filled: event.allDay || bar.last > bar.first)
                        .frame(width: column * CGFloat(bar.last - bar.first + 1) - Theme.Spacing.xs)
                        .offset(x: column * CGFloat(bar.first) + Theme.Spacing.xs / 2, y: Self.header + CGFloat(bar.lane) * Self.line)
                }
                ForEach(Array(row.more.enumerated()), id: \.offset) { index, more in
                    if more > 0 {
                        Button(L("+\(more) daha", "+\(more) more")) { model.open(days[index], as: .day) }
                            .buttonStyle(TextButtonStyle(font: Theme.small, color: Theme.textMuted))
                            .frame(height: Theme.calendarChip)
                            .offset(x: column * CGFloat(index) + Theme.Spacing.s, y: Self.header + CGFloat(max(room - 1, 0)) * Self.line)
                            .help(L("Günü aç", "Open the day"))
                    }
                }
            }
        }
    }
}

private struct CalendarMonthDay: View {
    let model: KomutaCalendarModel
    let day: Date
    @State private var hovering = false
    private let calendar = Calendar.current

    var body: some View {
        let inMonth = calendar.isDate(day, equalTo: model.anchor, toGranularity: .month)
        let today = calendar.isDateInToday(day)
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Spacer(minLength: 0)
                Text(verbatim: day.formatted(.dateTime.day().locale(Format.locale)))
                    .font(today ? Theme.smallStrong : Theme.small).monospacedDigit()
                    .foregroundStyle(today ? .white : inMonth ? Theme.text : Theme.textMuted.opacity(0.6))
                    .frame(minWidth: Theme.calendarBlock, minHeight: Theme.calendarBlock)
                    .background(today ? Theme.accent : .clear, in: Circle())
            }
            Spacer(minLength: 0)
        }
        .padding(Theme.Spacing.xs)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(hovering ? Theme.hover.opacity(0.5) : inMonth ? .clear : Theme.track)
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture(count: 2) {
            if model.canAdd { model.adding = .init(start: calendar.date(bySettingHour: 9, minute: 0, second: 0, of: day) ?? day) }
        }
        .onTapGesture { model.open(day, as: .day) }
        .help(L("Tıkla: günü aç · çift tıkla: etkinlik ekle", "Click: open the day · double-click: add an event"))
    }
}

/// An event in one line: a dot, the time and the title, or a filled bar with the title for all-day and multi-day ones.
/// A click shows it all.
private struct CalendarChip: View {
    let event: CalendarEvent
    var model: KomutaCalendarModel?
    var filled = false
    @State private var showing = false
    @State private var hovering = false

    var body: some View {
        HStack(spacing: Theme.Spacing.xs) {
            if !filled {
                Circle().fill(event.color).frame(width: Theme.dot, height: Theme.dot)
                Text(verbatim: event.start.formatted(date: .omitted, time: .shortened)).font(Theme.small).monospacedDigit()
                    .foregroundStyle(Theme.textMuted)
            }
            Text(verbatim: event.title).font(Theme.small).foregroundStyle(Theme.text).lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Theme.Spacing.xs)
        .frame(height: Theme.calendarChip)
        .background(filled ? event.color.opacity(hovering || showing ? 0.38 : 0.25) : hovering || showing ? Theme.hover : .clear,
                    in: RoundedRectangle(cornerRadius: Theme.fieldRadius / 2, style: .continuous))
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture { showing = true }
        .popover(isPresented: $showing, arrowEdge: .trailing) { CalendarEventCard(event: event, model: model) }
        .help("\(event.title) · \(CalendarLayout.timeRange(event))")
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: - List

/// Five weeks from the day on screen, a heading a day; empty days left out. A day whose meetings clash says so.
private struct CalendarList: View {
    let model: KomutaCalendarModel
    let events: [CalendarEvent]
    private let calendar = Calendar.current

    var body: some View {
        let days = model.days.filter { !events(on: $0).isEmpty }
        if days.isEmpty {
            KomutaEmpty(symbol: "calendar", title: L("Beş hafta boş", "Five weeks free"),
                        text: L("Bu günden sonraki beş haftada etkinlik yok.", "No events in the five weeks from this day."),
                        button: model.canAdd ? L("Etkinlik ekle…", "Add an event…") : nil) { model.adding = .init(start: model.nextSlot) }
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: Theme.Spacing.l) {
                    ForEach(days, id: \.self) { day in
                        let list = events(on: day)
                        let clashes = CalendarLayout.clashes(list.filter { !$0.allDay }.map { (start: $0.start, end: $0.end) })
                        KomutaCard(title(day), summary: summary(list, clashes: clashes.count), summaryColor: clashes.isEmpty ? Theme.textMuted : Theme.warning.mark) {
                            ForEach(list) { CalendarListRow(event: $0, model: model) }
                        }
                    }
                }
                .padding(.horizontal, Theme.komutaInset)
                .padding(.vertical, Theme.komutaTop)
                .frame(maxWidth: Theme.komutaColumn * 3, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.never)
        }
    }

    private func events(on day: Date) -> [CalendarEvent] {
        let end = calendar.date(byAdding: .day, value: 1, to: day) ?? day
        return events.filter { $0.start < end && $0.end > day }
    }

    private func title(_ day: Date) -> String {
        let date = day.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Format.locale))
        if calendar.isDateInToday(day) { return L("Bugün · \(date)", "Today · \(date)") }
        if calendar.isDateInTomorrow(day) { return L("Yarın · \(date)", "Tomorrow · \(date)") }
        return date
    }

    private func summary(_ list: [CalendarEvent], clashes: Int) -> String {
        let timed = list.filter { !$0.allDay }
        guard !timed.isEmpty else { return "" }
        let busy = timed.reduce(0) { $0 + $1.end.timeIntervalSince($1.start) }
        let base = L("\(timed.count) etkinlik · \(CalendarLayout.duration(busy))", "\(timed.count) \(timed.count == 1 ? "event" : "events") · \(CalendarLayout.duration(busy))")
        return clashes > 0 ? L("\(base) · \(clashes) çakışıyor", "\(base) · \(clashes) clash") : base
    }
}

private struct CalendarListRow: View {
    let event: CalendarEvent
    var model: KomutaCalendarModel?
    @State private var showing = false

    var body: some View {
        PanelRow(icon: .dot(event.color), title: event.title, subtitle: event.location ?? event.calendar, hoverable: true,
                 action: { showing = true }) { hovering in
            if hovering && event.meetingURL != nil {
                InlineButton(L("Katıl", "Join")) { CalendarAgenda.shared.join(event) }
            } else {
                // An all-day event "now" on every day it spans isn't news; a meeting going on is.
                Value(CalendarLayout.timeRange(event), color: event.isNow && !event.allDay ? Theme.accent : Theme.textMuted)
            }
        }
        .popover(isPresented: $showing, arrowEdge: .trailing) { CalendarEventCard(event: event, model: model) }
    }
}

// MARK: - Event card

/// The whole event: its calendar, title, when and how long, whether it repeats, where (opens Maps), notes, Join and Show
/// in Calendar; Edit turns the card into its editor when the event's calendar takes changes.
struct CalendarEventCard: View {
    let event: CalendarEvent
    var model: KomutaCalendarModel?
    @State private var editing = false
    @Environment(\.dismiss) private var dismiss
    private let agenda = CalendarAgenda.shared

    var body: some View {
        Group {
            if editing, let model {
                CalendarEventEditor(event: event, model: model) { dismiss() }
            } else {
                card
            }
        }
        .padding(Theme.Spacing.l)
        .frame(width: Theme.calendarSide + Theme.Spacing.xl)
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            HStack(spacing: Theme.Spacing.xs) {
                Circle().fill(event.color).frame(width: Theme.dot, height: Theme.dot)
                Text(verbatim: event.calendar).font(Theme.small).foregroundStyle(Theme.textMuted).lineLimit(1)
                if !event.editable && event.eventID != nil {
                    Text(L("· yalnız okunur", "· read-only")).font(Theme.small).foregroundStyle(Theme.textMuted).lineLimit(1)
                }
            }
            Text(verbatim: event.title).font(Theme.title).foregroundStyle(Theme.text)
                .fixedSize(horizontal: false, vertical: true)
            Label {
                Text(verbatim: when).font(Theme.body).foregroundStyle(Theme.text)
            } icon: {
                Image(systemName: "clock").foregroundStyle(Theme.textMuted)
            }
            if event.recurring {
                Label {
                    Text(L("Tekrarlanıyor", "Repeats")).font(Theme.body).foregroundStyle(Theme.text)
                } icon: {
                    Image(systemName: "repeat").foregroundStyle(Theme.textMuted)
                }
            }
            if let location = event.location {
                Button {
                    let query = location.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
                    if let url = URL(string: "maps://?q=\(query)") { NSWorkspace.shared.open(url) }
                } label: {
                    Label {
                        Text(verbatim: location).font(Theme.body).foregroundStyle(Theme.text).lineLimit(2) // nabiz-ui: ignore an address in a popover
                    } icon: {
                        Image(systemName: "mappin.and.ellipse").foregroundStyle(Theme.textMuted)
                    }
                }
                .buttonStyle(.plain)
                .help(L("Haritalar'da aç", "Open in Maps"))
            }
            if let notes = event.notes {
                Rectangle().fill(Theme.hairline).frame(height: 1)
                // Short notes as tall as they are; long ones scroll, so the card doesn't run off the screen.
                if notes.count <= 280 {
                    notesText(notes).fixedSize(horizontal: false, vertical: true)
                } else {
                    ScrollView { notesText(notes) }.frame(maxHeight: Theme.calendarHour * 3)
                }
            }
            HStack(spacing: Theme.Spacing.s) {
                if event.meetingURL != nil {
                    Button(L("Katıl", "Join")) { agenda.join(event) }
                        .buttonStyle(.borderedProminent)
                }
                if model != nil && event.changeable {
                    Button(L("Düzenle", "Edit")) { editing = true }
                        .keyboardShortcut("e", modifiers: .command)
                        .help(L("Düzenle  ⌘E", "Edit  ⌘E"))
                }
                Spacer(minLength: 0)
                Button(L("Takvim'de göster", "Show in Calendar")) { agenda.show(event) }
                    .buttonStyle(TextButtonStyle(font: Theme.small, color: Theme.textMuted))
            }
            .padding(.top, Theme.Spacing.xs)
        }
    }

    private func notesText(_ notes: String) -> some View {
        Text(verbatim: notes).font(Theme.small).foregroundStyle(Theme.textMuted).textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// "Monday 30 November · 10:00–11:30 (1 h 30 min)"; "1–3 December · all day" across days.
    private var when: String {
        let locale = Format.locale
        let day = event.start.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(locale))
        let calendar = Calendar.current
        if event.allDay {
            let last = event.end.addingTimeInterval(-1)
            if calendar.isDate(last, inSameDayAs: event.start) { return L("\(day) · tüm gün", "\(day) · all day") }
            let span = "\(event.start.formatted(.dateTime.day().month(.wide).locale(locale))) – \(last.formatted(.dateTime.day().month(.wide).locale(locale)))"
            return L("\(span) · tüm gün", "\(span) · all day")
        }
        return "\(day) · \(CalendarLayout.timeRange(event)) (\(CalendarLayout.duration(event.end.timeIntervalSince(event.start))))"
    }
}

// MARK: - Side

/// Beside the week and month: a small month to jump around, the day's events (saying when they clash), its free time
/// between 9 and 6, the view in two numbers, and the calendars to show, each turned on and off right here.
private struct CalendarSide: View {
    let model: KomutaCalendarModel
    let visible: [CalendarEvent]
    private let calendar = Calendar.current

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.l) {
                CalendarMiniMonth(model: model, busyDays: busyDays)
                KomutaCard(dayTitle, summary: daySummary, summaryColor: clashes.isEmpty ? Theme.textMuted : Theme.warning.mark) {
                    if dayEvents.isEmpty {
                        PanelRow(icon: .symbol("sun.max"), title: L("Etkinlik yok", "Nothing planned"), titleColor: Theme.textMuted) { _ in EmptyView() }
                    }
                    ForEach(dayEvents) { CalendarListRow(event: $0, model: model) }
                }
                KomutaCard(L("Boş zamanlar", "Free time"), summary: L("09–18", "9–6")) {
                    if free.isEmpty {
                        PanelRow(icon: .symbol("clock.badge.checkmark"), title: freeNote, titleColor: Theme.textMuted) { _ in EmptyView() }
                    }
                    ForEach(free, id: \.start) { slot in
                        PanelRow(icon: .symbol("clock"), title: slotText(slot), hoverable: true,
                                 action: { add(slot) }) { hovering in
                            if hovering && model.canAdd {
                                InlineButton(L("Ekle", "Add")) { add(slot) }
                            } else {
                                Value(CalendarLayout.duration(slot.duration))
                            }
                        }
                    }
                }
                KomutaCard(L("Bu görünüm", "On screen")) {
                    PanelRow(icon: .symbol("calendar"), title: L("Etkinlik", "Events")) { _ in Value("\(visible.count)") }
                    PanelRow(icon: .symbol("person.2"), title: L("Toplantıda", "In meetings")) { _ in Value(CalendarLayout.duration(meetingTime)) }
                }
                CalendarChoices(model: model)
            }
            .padding(Theme.Spacing.l)
        }
        .scrollIndicators(.never)
        .task(id: "\(model.anchor)|\(CalendarAgenda.shared.revision)|\(model.revision)") { loadMonth() }
    }

    @State private var month: [CalendarEvent] = []

    /// A free slot becomes an event of up to an hour, starting there.
    private func add(_ slot: DateInterval) {
        guard model.canAdd else { return }
        model.adding = .init(start: slot.start, end: min(slot.end, slot.start.addingTimeInterval(3600)))
    }

    private func loadMonth() {
        let grid = CalendarLayout.monthGrid(for: model.anchor, calendar: calendar)
        guard let start = grid.first, let last = grid.last, let end = calendar.date(byAdding: .day, value: 1, to: last) else { return }
        month = model.demo?.filter { $0.end > start && $0.start < end } ?? CalendarAgenda.shared.events(from: start, to: end)
    }

    private var busyDays: Set<Date> {
        Set(month.map { calendar.startOfDay(for: $0.start) })
    }

    /// The day the side talks about: the one on screen (today when it is in view).
    private var focus: Date {
        let days = model.days
        if model.mode != .day, let today = days.first(where: calendar.isDateInToday) { return today }
        return model.anchor
    }

    private var dayTitle: String {
        if calendar.isDateInToday(focus) { return L("Bugün", "Today") }
        if calendar.isDateInTomorrow(focus) { return L("Yarın", "Tomorrow") }
        return focus.formatted(.dateTime.weekday(.wide).day().month(.abbreviated).locale(Format.locale))
    }

    private var dayEvents: [CalendarEvent] {
        let end = calendar.date(byAdding: .day, value: 1, to: focus) ?? focus
        return (visible + month).reduce(into: [CalendarEvent]()) { list, event in
            if event.start < end && event.end > focus && !list.contains(where: { $0.id == event.id }) { list.append(event) }
        }
        .sorted { ($0.allDay ? 0 : 1, $0.start) < ($1.allDay ? 0 : 1, $1.start) }
    }

    private var clashes: Set<Int> {
        CalendarLayout.clashes(dayEvents.filter { !$0.allDay }.map { (start: $0.start, end: $0.end) })
    }

    /// "3", or "3 · 2 clash" in orange when meetings overlap.
    private var daySummary: String? {
        guard !dayEvents.isEmpty else { return nil }
        return clashes.isEmpty ? "\(dayEvents.count)" : L("\(dayEvents.count) · \(clashes.count) çakışıyor", "\(dayEvents.count) · \(clashes.count) clash")
    }

    private var free: [DateInterval] {
        guard let from = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: focus),
              let to = calendar.date(bySettingHour: 18, minute: 0, second: 0, of: focus) else { return [] }
        let start = calendar.isDateInToday(focus) ? max(from, Date()) : from
        guard start < to else { return [] }
        return CalendarLayout.free(busy: dayEvents.filter { !$0.allDay }.map { (start: $0.start, end: $0.end) }, from: start, to: to)
    }

    /// Why there's no free time to show: today's working hours are over, or the day is full.
    private var freeNote: String {
        let end = calendar.date(bySettingHour: 18, minute: 0, second: 0, of: focus) ?? focus
        return Date() >= end ? L("Bu günün mesaisi bitti", "This day's working hours are over") : L("Gün dolu", "The day is full")
    }

    private var meetingTime: TimeInterval {
        visible.filter { !$0.allDay }.reduce(0) { $0 + $1.end.timeIntervalSince($1.start) }
    }

    private func slotText(_ slot: DateInterval) -> String {
        let style = Date.FormatStyle(date: .omitted, time: .shortened).locale(Format.locale)
        return "\(slot.start.formatted(style))–\(slot.end.formatted(style))"
    }
}

/// The calendars, under the account each comes from, each turned on or off with a click (no trip to Settings), and
/// the way to add Google (or Outlook, Exchange) through the Mac's Internet Accounts.
private struct CalendarChoices: View {
    let model: KomutaCalendarModel
    @AppStorage(Prefs.calendarHidden) private var hidden = ""
    private let agenda = CalendarAgenda.shared

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.l) {
            if model.demo != nil {
                KomutaCard(L("Takvimler", "Calendars"), summary: summary(model.demoCalendars().map(\.id))) {
                    ForEach(model.demoCalendars(), id: \.id) { row(id: $0.id, title: $0.title, color: $0.color) }
                }
            } else {
                ForEach(agenda.accounts) { account in
                    KomutaCard(account.title, summary: summary(account.calendars, kind: account.title == account.kind ? nil : account.kind)) {
                        ForEach(agenda.calendars.filter { account.calendars.contains($0.id) }, id: \.id) { row(id: $0.id, title: $0.title, color: $0.color) }
                    }
                }
            }
            KomutaCard {
                PanelRow(icon: .symbol("person.crop.circle.badge.plus"), title: L("Google hesabı ekle…", "Add a Google account…"),
                         subtitle: L("ya da Outlook, Exchange", "or Outlook, Exchange"), titleColor: Theme.textMuted,
                         action: { agenda.addAccount() }) { _ in EmptyView() }
                    .help(L("Sistem Ayarları → İnternet Hesapları açılır. Hesabı ekleyip Takvimler'i açınca burada görünür; eklediğin etkinlikler de oraya gider.",
                            "Opens System Settings → Internet Accounts. Add the account with Calendars on and it shows here; events you add go there too."))
            }
        }
    }

    private var off: Set<String> { Set(hidden.split(separator: ",").map(String.init)) }

    /// "iCloud · 3/4": the kind of account and how many of its calendars show.
    private func summary(_ ids: [String], kind: String? = nil) -> String {
        let shown = ids.filter { !off.contains($0) }.count
        let count = shown == ids.count ? "\(ids.count)" : "\(shown)/\(ids.count)"
        return [kind, count].compactMap { $0 }.joined(separator: " · ")
    }

    private func row(id: String, title: String, color: Color) -> some View {
        let on = !off.contains(id)
        return PanelRow(icon: .dot(on ? color : Theme.textMuted.opacity(0.4)), title: title, titleColor: on ? nil : Theme.textMuted, hoverable: true,
                        action: { toggle(id) }) { _ in
            if on { Image(systemName: "checkmark").font(Theme.small).foregroundStyle(Theme.textMuted) }
        }
        .help(on ? L("Gizle", "Hide") : L("Göster", "Show"))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func toggle(_ id: String) {
        var set = off
        if set.contains(id) { set.remove(id) } else { set.insert(id) }
        hidden = set.sorted().joined(separator: ",")
        agenda.reload()
    }
}

/// A small month: its own month to page through with the arrows, a click picks the day, a dot under days with
/// something on, and the week or day on screen lightly marked.
private struct CalendarMiniMonth: View {
    let model: KomutaCalendarModel
    let busyDays: Set<Date>
    /// Paging the small month doesn't move the big one until a day is picked.
    @State private var shown: Date?
    private let calendar = Calendar.current

    var body: some View {
        let month = shown ?? model.anchor
        let grid = CalendarLayout.monthGrid(for: month, calendar: calendar)
        let weeks = CalendarLayout.weeks(in: grid, month: month, calendar: calendar)
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            HStack(spacing: 0) {
                Text(verbatim: month.formatted(.dateTime.month(.wide).year().locale(Format.locale)))
                    .font(Theme.bodyStrong).foregroundStyle(Theme.text)
                    .padding(.leading, Theme.Spacing.xs)
                Spacer(minLength: 0)
                BarButton(symbol: "chevron.left", help: L("Önceki ay", "Previous month")) { page(-1) }
                BarButton(symbol: "chevron.right", help: L("Sonraki ay", "Next month")) { page(1) }
            }
            Grid(horizontalSpacing: 0, verticalSpacing: Theme.Spacing.xs / 2) {
                GridRow {
                    ForEach(grid.prefix(7), id: \.self) { day in
                        Text(verbatim: String(day.formatted(.dateTime.weekday(.narrow).locale(Format.locale))))
                            .font(Theme.small).foregroundStyle(Theme.textMuted)
                            .frame(maxWidth: .infinity)
                    }
                }
                ForEach(0..<weeks, id: \.self) { week in
                    GridRow {
                        ForEach(0..<7, id: \.self) { index in
                            dayButton(grid[week * 7 + index], month: month)
                        }
                    }
                }
            }
        }
        .onChange(of: model.anchor) { shown = nil }
    }

    private func page(_ direction: Int) {
        shown = calendar.date(byAdding: .month, value: direction, to: shown ?? model.anchor)
    }

    private func dayButton(_ day: Date, month: Date) -> some View {
        let today = calendar.isDateInToday(day)
        let onScreen = model.mode == .day ? calendar.isDate(day, inSameDayAs: model.anchor) : model.days.contains { calendar.isDate($0, inSameDayAs: day) }
        let inMonth = calendar.isDate(day, equalTo: month, toGranularity: .month)
        return Button {
            model.anchor = calendar.startOfDay(for: day)
            shown = nil
        } label: {
            VStack(spacing: Theme.Spacing.xs / 4) {
                Text(verbatim: day.formatted(.dateTime.day().locale(Format.locale)))
                    .font(today ? Theme.smallStrong : Theme.small).monospacedDigit()
                    .foregroundStyle(today ? .white : inMonth ? Theme.text : Theme.textMuted.opacity(0.6))
                    .frame(width: Theme.calendarBlock + Theme.Spacing.xs, height: Theme.calendarBlock + Theme.Spacing.xs)
                    .background(today ? Theme.accent : onScreen && model.mode != .month ? Theme.hover : .clear, in: Circle())
                Circle().fill(busyDays.contains(calendar.startOfDay(for: day)) && !today ? Theme.textMuted : .clear)
                    .frame(width: 3, height: 3)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Screenshots

extension KomutaCalendarModel {
    /// A made-up month for screenshots (`--demo-calendar`): never the Mac's own calendar. This week is full (with two
    /// meetings that clash, one that repeats, a three-day conference and a read-only holiday); the weeks around it
    /// have a few things each. Changes to it (drags, edits) stay in memory.
    static func demoEvents(now: Date = Date()) -> [CalendarEvent] {
        let calendar = Calendar.current
        let week = CalendarLayout.week(of: now, calendar: calendar)
        let colors: [Color] = [Color(nsColor: .systemBlue), Color(nsColor: .systemPurple), Color(nsColor: .systemGreen), Color(nsColor: .systemOrange),
                               Color(nsColor: .systemRed)]
        let names = [L("İş", "Work"), L("Kişisel", "Personal"), L("Ekip", "Team"), L("Aile", "Family"), L("Tatiller", "Holidays")]
        func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
            let base = calendar.date(byAdding: .day, value: day, to: week[0]) ?? now
            return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: base) ?? now
        }
        // Title, day from this week's first, start, end, calendar, place, a call, repeats.
        let plan: [(String, Int, Int, Int, Int, Int, Int, String?, Bool, Bool)] = [
            (L("Haftalık planlama", "Weekly planning"), 0, 9, 30, 10, 30, 2, nil, true, true),
            (L("Tasarım incelemesi", "Design review"), 0, 14, 0, 15, 0, 0, L("Toplantı odası 2", "Room 2"), false, false),
            (L("Spor", "Gym"), 1, 7, 30, 8, 30, 1, nil, false, false),
            (L("Müşteri görüşmesi", "Client call"), 1, 11, 0, 12, 0, 0, nil, true, false),
            (L("Öğle yemeği", "Lunch"), 1, 12, 30, 13, 30, 3, "Kadıköy", false, false),
            (L("Sprint demosu", "Sprint demo"), 2, 15, 0, 16, 30, 2, nil, true, false),
            (L("Kod incelemesi", "Code review"), 2, 15, 30, 16, 0, 0, nil, false, false),
            (L("Muhasebeci", "Accountant"), 3, 10, 0, 11, 0, 0, L("Ofis", "Office"), false, false),
            (L("1:1 Ayşe", "1:1 with Ayşe"), 3, 16, 0, 16, 30, 2, nil, true, true),
            (L("Yatırımcı sunumu", "Investor pitch"), 4, 13, 0, 14, 30, 0, nil, true, false),
            (L("Akşam yemeği", "Dinner"), 5, 19, 30, 21, 30, 3, nil, false, false),
            // The weeks around it.
            (L("Haftalık planlama", "Weekly planning"), -7, 9, 30, 10, 30, 2, nil, true, true),
            (L("Diş hekimi", "Dentist"), -5, 16, 0, 17, 0, 1, nil, false, false),
            (L("Yönetim kurulu", "Board meeting"), -3, 10, 0, 12, 0, 0, nil, false, false),
            (L("Haftalık planlama", "Weekly planning"), 7, 9, 30, 10, 30, 2, nil, true, true),
            (L("Vergi beyannamesi", "Tax return"), 9, 11, 0, 12, 0, 0, nil, false, false),
            (L("Yoga", "Yoga"), 10, 18, 0, 19, 0, 1, nil, false, false),
            (L("Haftalık planlama", "Weekly planning"), 14, 9, 30, 10, 30, 2, nil, true, true),
            (L("Ürün lansmanı", "Product launch"), 16, 14, 0, 15, 30, 0, nil, true, false),
        ]
        var list = plan.enumerated().map { index, item in
            CalendarEvent(id: "demo\(index)", title: item.0, start: at(item.1, item.2, item.3), end: at(item.1, item.4, item.5),
                          allDay: false, calendar: names[item.6], calendarID: "c\(item.6)", color: colors[item.6], location: item.7,
                          meetingURL: item.8 ? URL(string: "https://meet.example.com/abc") : nil,
                          notes: item.8 ? L("Gündem: geçen haftanın notları, bu haftanın önceliği.", "Agenda: last week's notes, this week's priority.") : nil,
                          eventID: "demo\(index)", editable: true, recurring: item.9)
        }
        func allDay(_ id: String, _ title: String, from: Int, days: Int, calendar index: Int, editable: Bool) -> CalendarEvent {
            let start = calendar.date(byAdding: .day, value: from, to: week[0]) ?? now
            return CalendarEvent(id: id, title: title, start: start, end: calendar.date(byAdding: .day, value: days, to: start) ?? now,
                                 allDay: true, calendar: names[index], calendarID: "c\(index)", color: colors[index], location: nil, meetingURL: nil,
                                 eventID: id, editable: editable)
        }
        list.append(allDay("demo-conf", L("Web Zirvesi", "Web Summit"), from: 2, days: 3, calendar: 0, editable: true))
        list.append(allDay("demo-holiday", L("Bayram tatili", "Holiday"), from: 5, days: 2, calendar: 4, editable: false))
        list.append(allDay("demo-birthday", L("Annemin doğum günü", "Mum's birthday"), from: 12, days: 1, calendar: 3, editable: true))
        return list
    }
}
