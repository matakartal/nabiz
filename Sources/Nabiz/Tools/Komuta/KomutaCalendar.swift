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

    struct NewEvent: Identifiable {
        let id = UUID()
        let start: Date
        var allDay = false
    }

    private var calendar: Calendar { Calendar.current }

    func step(_ direction: Int) {
        let unit: Calendar.Component = mode == .day ? .day : mode == .month ? .month : .weekOfYear
        anchor = calendar.date(byAdding: unit, value: direction, to: anchor) ?? anchor
    }

    func goToday() { anchor = calendar.startOfDay(for: Date()) }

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
                BarButton(symbol: "chevron.left", help: L("Önceki (⌘←)", "Previous (⌘←)")) { model.step(-1) }
                Button(L("Bugün", "Today")) { model.goToday() }
                    .buttonStyle(TextButtonStyle(font: Theme.body, color: Theme.text))
                    .padding(.horizontal, Theme.Spacing.xs)
                    .help(L("Bugüne dön (⌘T)", "Back to today (⌘T)"))
                BarButton(symbol: "chevron.right", help: L("Sonraki (⌘→)", "Next (⌘→)")) { model.step(1) }
            }
            Picker(L("Görünüm", "View"), selection: $model.mode) {
                ForEach(CalendarMode.allCases) { Text(verbatim: $0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            HStack(spacing: BarButton.spacing) {
                BarButton(symbol: "plus", help: L("Yeni etkinlik (⌘N)", "New event (⌘N)")) {
                    model.adding = .init(start: model.nextSlot)
                }
                .disabled(!agenda.authorized || agenda.writable.isEmpty)
                BarMenu(symbol: "ellipsis", help: L("Daha fazla", "More")) {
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
    /// Room for the side column: a yes or no, so resizing doesn't redraw the calendar on every pixel.
    @State private var roomy = false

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
                    if roomy && model.mode != .list {
                        Rectangle().fill(Theme.hairline).frame(width: 1)
                        CalendarSide(model: model, visible: events)
                            .frame(width: Theme.calendarSide)
                    }
                }
            }
        }
        .onGeometryChange(for: Bool.self) { $0.size.width >= 980 } action: { roomy = $0 }
        .task(id: loadKey) { load() }
        .onAppear { if enabled { agenda.update() } }
        .sheet(item: $model.adding) { CalendarNewEventSheet(start: $0.start, allDay: $0.allDay) }
        .background {
            Group {
                Button("") { model.step(-1) }.keyboardShortcut(.leftArrow, modifiers: .command)
                Button("") { model.step(1) }.keyboardShortcut(.rightArrow, modifiers: .command)
                Button("") { model.goToday() }.keyboardShortcut("t", modifiers: .command)
                Button("") { model.adding = .init(start: model.nextSlot) }.keyboardShortcut("n", modifiers: .command)
                Button("") { model.mode = .day }.keyboardShortcut("1", modifiers: .command)
                Button("") { model.mode = .week }.keyboardShortcut("2", modifiers: .command)
                Button("") { model.mode = .month }.keyboardShortcut("3", modifiers: .command)
                Button("") { model.mode = .list }.keyboardShortcut("4", modifiers: .command)
            }
            .hidden()
        }
    }

    @ViewBuilder private var main: some View {
        switch model.mode {
        case .day, .week: CalendarTimeGrid(model: model, days: model.days, events: events)
        case .month: CalendarMonthGrid(model: model, events: events)
        case .list: CalendarList(model: model, events: events)
        }
    }

    private var loadKey: String {
        let range = model.range
        return "\(range.start.timeIntervalSince1970)|\(range.end.timeIntervalSince1970)|\(agenda.revision)|\(hidden)|\(agenda.authorized)|\(model.demo?.count ?? -1)"
    }

    private func load() {
        let range = model.range
        if let demo = model.demo {
            events = demo.filter { $0.end > range.start && $0.start < range.end }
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
/// line at the present moment. A double click adds an event at that time.
private struct CalendarTimeGrid: View {
    let model: KomutaCalendarModel
    let days: [Date]
    let events: [CalendarEvent]
    private let calendar = Calendar.current

    var body: some View {
        VStack(spacing: 0) {
            CalendarDayHeaders(model: model, days: days)
            if !allDay.isEmpty {
                CalendarAllDayRow(days: days, events: allDay)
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

    private var allDay: [CalendarEvent] { events.filter(\.allDay) }

    /// Opens an hour before now on today, otherwise at 8.
    private var firstHour: Int {
        days.contains(where: calendar.isDateInToday) ? max(calendar.component(.hour, from: Date()) - 1, 0) : 8
    }

    private func grid(width: CGFloat) -> some View {
        let column = (width - Theme.calendarGutter) / CGFloat(max(days.count, 1))
        return ZStack(alignment: .topLeading) {
            CalendarHourLines()
            ForEach(Array(days.enumerated()), id: \.offset) { index, day in
                CalendarDayColumn(model: model, day: day, events: timed(on: day), width: column)
                    .frame(width: column, height: Theme.calendarHour * 24)
                    .offset(x: Theme.calendarGutter + column * CGFloat(index))
            }
            if let today = days.firstIndex(where: calendar.isDateInToday) {
                CalendarNowLine()
                    .frame(width: column)
                    .offset(x: Theme.calendarGutter + column * CGFloat(today))
            }
        }
    }

    private func timed(on day: Date) -> [CalendarEvent] {
        let end = calendar.date(byAdding: .day, value: 1, to: day) ?? day
        return events.filter { !$0.allDay && $0.start < end && $0.end > day }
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

/// All-day events above the hours: up to two a day, then "+N".
private struct CalendarAllDayRow: View {
    let days: [Date]
    let events: [CalendarEvent]
    private let calendar = Calendar.current

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            Text(L("tüm gün", "all day")).font(Theme.small).foregroundStyle(Theme.textMuted)
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(width: Theme.calendarGutter - Theme.Spacing.s, alignment: .trailing)
                .padding(.trailing, Theme.Spacing.s)
                .padding(.top, Theme.Spacing.xs)
            ForEach(days, id: \.self) { day in
                let list = events.filter { $0.start < (calendar.date(byAdding: .day, value: 1, to: day) ?? day) && $0.end > day }
                VStack(alignment: .leading, spacing: Theme.Spacing.xs / 2) {
                    ForEach(list.prefix(2)) { CalendarChip(event: $0, filled: true) }
                    if list.count > 2 {
                        Text(L("+\(list.count - 2) daha", "+\(list.count - 2) more")).font(Theme.small).foregroundStyle(Theme.textMuted)
                    }
                }
                .padding(.horizontal, Theme.Spacing.xs / 2)
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
        }
        .padding(.vertical, Theme.Spacing.xs)
    }
}

/// The hours down the side and a hairline across at each.
private struct CalendarHourLines: View {
    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear.frame(height: Theme.calendarHour * 24)
            ForEach(1..<24, id: \.self) { hour in
                let y = Theme.calendarHour * CGFloat(hour)
                Rectangle().fill(Theme.hairline).frame(height: 1)
                    .padding(.leading, Theme.calendarGutter)
                    .offset(y: y)
                Text(verbatim: Self.label(hour)).font(Theme.small).monospacedDigit().foregroundStyle(Theme.textMuted)
                    .frame(width: Theme.calendarGutter - Theme.Spacing.s, alignment: .trailing)
                    .offset(y: y - Theme.Spacing.s)
            }
        }
    }

    static func label(_ hour: Int) -> String {
        let date = Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: Date()) ?? Date()
        return date.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(Format.locale))
    }
}

/// One day's events as blocks, today faintly filled; a double click on an empty time adds an event there.
private struct CalendarDayColumn: View {
    let model: KomutaCalendarModel
    let day: Date
    let events: [CalendarEvent]
    let width: CGFloat
    private let calendar = Calendar.current

    var body: some View {
        let slots = CalendarLayout.columns(events.map { (start: max($0.start, day), end: min($0.end, dayEnd)) })
        ZStack(alignment: .topLeading) {
            Rectangle()
                .fill(calendar.isDateInToday(day) ? Theme.track : .clear)
                .contentShape(Rectangle())
                .onTapGesture(count: 2) { point in
                    model.adding = .init(start: time(at: point.y))
                }
            Rectangle().fill(Theme.hairline).frame(width: 1)
            ForEach(Array(events.enumerated()), id: \.element.id) { index, event in
                let frame = frame(event, slot: slots[index])
                CalendarBlock(event: event, height: frame.height)
                    .frame(width: frame.width, height: frame.height)
                    .offset(x: frame.minX, y: frame.minY)
            }
        }
    }

    private var dayEnd: Date { calendar.date(byAdding: .day, value: 1, to: day) ?? day }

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
        return calendar.date(byAdding: .minute, value: min(max(minutes, 0), 24 * 60 - 15), to: day) ?? day
    }
}

/// A timed event: its calendar's colour as a bar and a light fill, the title, then the time and place when there's room.
/// A click shows the whole event.
private struct CalendarBlock: View {
    let event: CalendarEvent
    let height: CGFloat
    @State private var showing = false
    @State private var hovering = false

    var body: some View {
        let short = height < Theme.calendarHour * 0.75
        HStack(alignment: .top, spacing: Theme.Spacing.xs) {
            RoundedRectangle(cornerRadius: 1.5, style: .continuous).fill(event.color).frame(width: 3) // nabiz-ui: ignore the calendar colour's thin bar, as in Calendar.app
            VStack(alignment: .leading, spacing: 0) {
                if short {
                    Text(verbatim: "\(event.title)  \(event.start.formatted(date: .omitted, time: .shortened))")
                        .font(Theme.small).foregroundStyle(Theme.text).lineLimit(1)
                } else {
                    Text(verbatim: event.title).font(Theme.smallStrong).foregroundStyle(Theme.text)
                        .lineLimit(height > Theme.calendarHour * 1.5 ? 3 : 2) // nabiz-ui: ignore an event block, not a panel row
                    Text(verbatim: CalendarLayout.timeRange(event)).font(Theme.small).monospacedDigit().foregroundStyle(Theme.textMuted).lineLimit(1)
                    if let location = event.location, height > Theme.calendarHour * 1.4 {
                        Text(verbatim: location).font(Theme.small).foregroundStyle(Theme.textMuted).lineLimit(1)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, short ? 1 : Theme.Spacing.xs / 2) // nabiz-ui: ignore one point keeps a 20 pt block's line inside it
        .padding(.trailing, Theme.Spacing.xs)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(event.color.opacity(hovering || showing ? 0.32 : 0.2), in: RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous))
        .opacity(event.end < Date() ? 0.6 : 1)
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture { showing = true }
        .popover(isPresented: $showing, arrowEdge: .trailing) { CalendarEventCard(event: event) }
        .help("\(event.title) · \(CalendarLayout.timeRange(event))")
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

/// The present moment across today's column.
private struct CalendarNowLine: View {
    var body: some View {
        TimelineView(.everyMinute) { context in
            let start = Calendar.current.startOfDay(for: context.date)
            let y = CGFloat(context.date.timeIntervalSince(start) / 3600) * Theme.calendarHour
            ZStack(alignment: .leading) {
                Rectangle().fill(Theme.accent).frame(height: 2)
                Circle().fill(Theme.accent).frame(width: Theme.Spacing.s, height: Theme.Spacing.s)
                    .offset(x: -Theme.Spacing.xs)
            }
            .offset(y: y - 1)
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Month

/// The month as weeks of day squares, a few events in each and "+N more"; a click opens the day, a double click adds.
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
                let height = geometry.size.height / CGFloat(weeks)
                VStack(spacing: 0) {
                    ForEach(0..<weeks, id: \.self) { week in
                        HStack(spacing: 0) {
                            ForEach(0..<7, id: \.self) { index in
                                let day = grid[week * 7 + index]
                                CalendarMonthDay(model: model, day: day, events: events(on: day), height: height)
                                if index < 6 { Rectangle().fill(Theme.hairline).frame(width: 1) }
                            }
                        }
                        .frame(height: height)
                        if week < weeks - 1 { Rectangle().fill(Theme.hairline).frame(height: 1) }
                    }
                }
            }
        }
    }

    private func events(on day: Date) -> [CalendarEvent] {
        let end = calendar.date(byAdding: .day, value: 1, to: day) ?? day
        return events.filter { $0.start < end && $0.end > day }
    }
}

private struct CalendarMonthDay: View {
    let model: KomutaCalendarModel
    let day: Date
    let events: [CalendarEvent]
    let height: CGFloat
    @State private var hovering = false
    private let calendar = Calendar.current

    var body: some View {
        let inMonth = calendar.isDate(day, equalTo: model.anchor, toGranularity: .month)
        let today = calendar.isDateInToday(day)
        let room = max(Int((height - Theme.calendarBlock - Theme.Spacing.m) / Theme.calendarChip), 0)
        let shown = events.count > room ? max(room - 1, 0) : events.count
        VStack(alignment: .leading, spacing: Theme.Spacing.xs / 2) {
            HStack {
                Spacer(minLength: 0)
                Text(verbatim: day.formatted(.dateTime.day().locale(Format.locale)))
                    .font(today ? Theme.smallStrong : Theme.small).monospacedDigit()
                    .foregroundStyle(today ? .white : inMonth ? Theme.text : Theme.textMuted.opacity(0.6))
                    .frame(minWidth: Theme.calendarBlock, minHeight: Theme.calendarBlock)
                    .background(today ? Theme.accent : .clear, in: Circle())
            }
            ForEach(events.prefix(shown)) { CalendarChip(event: $0, filled: $0.allDay) }
            if events.count > shown {
                Text(L("+\(events.count - shown) daha", "+\(events.count - shown) more")).font(Theme.small).foregroundStyle(Theme.textMuted)
                    .padding(.leading, Theme.Spacing.xs)
            }
            Spacer(minLength: 0)
        }
        .padding(Theme.Spacing.xs)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(hovering ? Theme.hover.opacity(0.5) : inMonth ? .clear : Theme.track)
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture(count: 2) {
            model.adding = .init(start: calendar.date(bySettingHour: 9, minute: 0, second: 0, of: day) ?? day)
        }
        .onTapGesture { model.open(day, as: .day) }
        .help(L("Tıkla: günü aç · çift tıkla: etkinlik ekle", "Click: open the day · double-click: add an event"))
    }
}

/// An event in one line: a dot (or a filled bar for all-day ones), the time and the title. A click shows it all.
private struct CalendarChip: View {
    let event: CalendarEvent
    var filled = false
    @State private var showing = false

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
        .background(filled ? event.color.opacity(0.25) : .clear, in: RoundedRectangle(cornerRadius: Theme.fieldRadius / 2, style: .continuous))
        .contentShape(Rectangle())
        .onTapGesture { showing = true }
        .popover(isPresented: $showing, arrowEdge: .trailing) { CalendarEventCard(event: event) }
        .help("\(event.title) · \(CalendarLayout.timeRange(event))")
    }
}

// MARK: - List

/// Five weeks from the day on screen, a heading a day; empty days left out.
private struct CalendarList: View {
    let model: KomutaCalendarModel
    let events: [CalendarEvent]
    private let calendar = Calendar.current

    var body: some View {
        let days = model.days.filter { !events(on: $0).isEmpty }
        if days.isEmpty {
            KomutaEmpty(symbol: "calendar", title: L("Beş hafta boş", "Five weeks free"),
                        text: L("Bu günden sonraki beş haftada etkinlik yok.", "No events in the five weeks from this day."),
                        button: L("Etkinlik ekle…", "Add an event…")) { model.adding = .init(start: model.nextSlot) }
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: Theme.Spacing.l) {
                    ForEach(days, id: \.self) { day in
                        KomutaCard(title(day), summary: summary(day)) {
                            ForEach(events(on: day)) { CalendarListRow(event: $0) }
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

    private func summary(_ day: Date) -> String {
        let timed = events(on: day).filter { !$0.allDay }
        guard !timed.isEmpty else { return "" }
        let busy = timed.reduce(0) { $0 + $1.end.timeIntervalSince($1.start) }
        return L("\(timed.count) etkinlik · \(CalendarLayout.duration(busy))", "\(timed.count) \(timed.count == 1 ? "event" : "events") · \(CalendarLayout.duration(busy))")
    }
}

private struct CalendarListRow: View {
    let event: CalendarEvent
    @State private var showing = false

    var body: some View {
        PanelRow(icon: .dot(event.color), title: event.title, subtitle: event.location ?? event.calendar, hoverable: true,
                 action: { showing = true }) { hovering in
            if hovering && event.meetingURL != nil {
                InlineButton(L("Katıl", "Join")) { CalendarAgenda.shared.join(event) }
            } else {
                Value(CalendarLayout.timeRange(event), color: event.isNow ? Theme.accent : Theme.textMuted)
            }
        }
        .popover(isPresented: $showing, arrowEdge: .trailing) { CalendarEventCard(event: event) }
    }
}

// MARK: - Event card

/// The whole event: its calendar, title, when and how long, where (opens Maps), notes, Join and Show in Calendar.
struct CalendarEventCard: View {
    let event: CalendarEvent
    private let agenda = CalendarAgenda.shared

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            HStack(spacing: Theme.Spacing.xs) {
                Circle().fill(event.color).frame(width: Theme.dot, height: Theme.dot)
                Text(verbatim: event.calendar).font(Theme.small).foregroundStyle(Theme.textMuted).lineLimit(1)
            }
            Text(verbatim: event.title).font(Theme.title).foregroundStyle(Theme.text)
                .fixedSize(horizontal: false, vertical: true)
            Label {
                Text(verbatim: when).font(Theme.body).foregroundStyle(Theme.text)
            } icon: {
                Image(systemName: "clock").foregroundStyle(Theme.textMuted)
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
                ScrollView {
                    Text(verbatim: notes).font(Theme.small).foregroundStyle(Theme.textMuted).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: Theme.calendarHour * 3)
            }
            HStack(spacing: Theme.Spacing.s) {
                if event.meetingURL != nil {
                    Button(L("Katıl", "Join")) { agenda.join(event) }
                        .buttonStyle(.borderedProminent)
                }
                Button(L("Takvim'de göster", "Show in Calendar")) { agenda.show(event) }
                Spacer(minLength: 0)
            }
            .padding(.top, Theme.Spacing.xs)
        }
        .padding(Theme.Spacing.l)
        .frame(width: Theme.calendarSide + Theme.Spacing.xl)
    }

    /// "Monday 30 November · 10:00–11:30 (1 h 30 min)".
    private var when: String {
        let day = event.start.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Format.locale))
        if event.allDay { return L("\(day) · tüm gün", "\(day) · all day") }
        return "\(day) · \(CalendarLayout.timeRange(event)) (\(CalendarLayout.duration(event.end.timeIntervalSince(event.start))))"
    }
}

// MARK: - Side

/// Beside the week and month: a small month to jump around, the day's events, its free time between 9 and 6, and the
/// week in two numbers.
private struct CalendarSide: View {
    let model: KomutaCalendarModel
    let visible: [CalendarEvent]
    private let calendar = Calendar.current

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.l) {
                CalendarMiniMonth(model: model, busyDays: busyDays)
                KomutaCard(dayTitle, summary: dayEvents.isEmpty ? nil : "\(dayEvents.count)") {
                    if dayEvents.isEmpty {
                        PanelRow(icon: .symbol("sun.max"), title: L("Etkinlik yok", "Nothing planned"), titleColor: Theme.textMuted) { _ in EmptyView() }
                    }
                    ForEach(dayEvents) { CalendarListRow(event: $0) }
                }
                KomutaCard(L("Boş zamanlar", "Free time"), summary: L("09–18", "9–6")) {
                    if free.isEmpty {
                        PanelRow(icon: .symbol("clock.badge.checkmark"), title: freeNote, titleColor: Theme.textMuted) { _ in EmptyView() }
                    }
                    ForEach(free, id: \.start) { slot in
                        PanelRow(icon: .symbol("clock"), title: slotText(slot), hoverable: true,
                                 action: { model.adding = .init(start: slot.start) }) { hovering in
                            if hovering {
                                InlineButton(L("Ekle", "Add")) { model.adding = .init(start: slot.start) }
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
                CalendarAccounts()
            }
            .padding(Theme.Spacing.l)
        }
        .scrollIndicators(.never)
        .task(id: "\(model.anchor)|\(CalendarAgenda.shared.revision)|\(model.demo?.count ?? -1)") { loadMonth() }
    }

    @State private var month: [CalendarEvent] = []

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
        return (month + visible).reduce(into: [CalendarEvent]()) { list, event in
            if event.start < end && event.end > focus && !list.contains(where: { $0.id == event.id }) { list.append(event) }
        }
        .sorted { ($0.allDay ? 0 : 1, $0.start) < ($1.allDay ? 0 : 1, $1.start) }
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

/// Where the calendars come from, and the way to add Google (or Outlook, Exchange) through the Mac's Internet Accounts.
private struct CalendarAccounts: View {
    private let agenda = CalendarAgenda.shared

    var body: some View {
        KomutaCard(L("Hesaplar", "Accounts")) {
            ForEach(agenda.accounts) { account in
                PanelRow(icon: .symbol(symbol(account.kind)), title: account.title,
                         subtitle: account.title == account.kind ? nil : account.kind) { _ in
                    Value(L("\(account.calendars.count) takvim", "\(account.calendars.count) \(account.calendars.count == 1 ? "calendar" : "calendars")"))
                }
            }
            PanelRow(icon: .symbol("person.crop.circle.badge.plus"), title: L("Google hesabı ekle…", "Add a Google account…"),
                     subtitle: L("ya da Outlook, Exchange", "or Outlook, Exchange"), titleColor: Theme.textMuted,
                     action: { agenda.addAccount() }) { _ in EmptyView() }
                .help(L("Sistem Ayarları → İnternet Hesapları açılır. Hesabı ekleyip Takvimler'i açınca burada görünür; eklediğin etkinlikler de oraya gider.",
                        "Opens System Settings → Internet Accounts. Add the account with Calendars on and it shows here; events you add go there too."))
        }
    }

    private func symbol(_ kind: String) -> String {
        switch kind {
        case "iCloud": "icloud"
        case "Google": "g.circle"
        case "Exchange": "envelope.circle"
        default: "calendar.circle"
        }
    }
}

/// A small month: a click picks the day; a dot under days with something on.
private struct CalendarMiniMonth: View {
    let model: KomutaCalendarModel
    let busyDays: Set<Date>
    private let calendar = Calendar.current

    var body: some View {
        let grid = CalendarLayout.monthGrid(for: model.anchor, calendar: calendar)
        let weeks = CalendarLayout.weeks(in: grid, month: model.anchor, calendar: calendar)
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            Text(verbatim: model.anchor.formatted(.dateTime.month(.wide).year().locale(Format.locale)))
                .font(Theme.bodyStrong).foregroundStyle(Theme.text)
                .padding(.leading, Theme.Spacing.xs)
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
                            dayButton(grid[week * 7 + index])
                        }
                    }
                }
            }
        }
    }

    private func dayButton(_ day: Date) -> some View {
        let today = calendar.isDateInToday(day)
        let picked = calendar.isDate(day, inSameDayAs: model.anchor)
        let inMonth = calendar.isDate(day, equalTo: model.anchor, toGranularity: .month)
        return Button {
            model.anchor = calendar.startOfDay(for: day)
        } label: {
            VStack(spacing: Theme.Spacing.xs / 4) {
                Text(verbatim: day.formatted(.dateTime.day().locale(Format.locale)))
                    .font(today ? Theme.smallStrong : Theme.small).monospacedDigit()
                    .foregroundStyle(today ? .white : inMonth ? Theme.text : Theme.textMuted.opacity(0.6))
                    .frame(width: Theme.calendarBlock + Theme.Spacing.xs, height: Theme.calendarBlock + Theme.Spacing.xs)
                    .background(today ? Theme.accent : picked ? Theme.hover : .clear, in: Circle())
                Circle().fill(busyDays.contains(calendar.startOfDay(for: day)) && !today ? Theme.textMuted : .clear)
                    .frame(width: 3, height: 3)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - New event

/// Adding an event: a title, when, how long (or all day) and which calendar. Saved only on Save.
private struct CalendarNewEventSheet: View {
    @State private var title = ""
    @State private var start: Date
    @State private var allDay: Bool
    @State private var minutes = 60
    @State private var calendarID: String?
    @State private var problem: String?
    private let agenda = CalendarAgenda.shared

    init(start: Date, allDay: Bool) {
        _start = State(initialValue: start)
        _allDay = State(initialValue: allDay)
    }

    var body: some View {
        KomutaSheet(title: L("Yeni etkinlik", "New event"), height: allDay ? 300 : 340,
                    canSave: !title.trimmingCharacters(in: .whitespaces).isEmpty, save: save) {
            TextField(L("Başlık", "Title"), text: $title, prompt: Text(L("Toplantı, randevu…", "Meeting, appointment…")))
            Toggle(L("Tüm gün", "All day"), isOn: $allDay)
            DatePicker(L("Başlangıç", "Starts"), selection: $start, displayedComponents: allDay ? .date : [.date, .hourAndMinute])
            if !allDay {
                Picker(L("Süre", "Length"), selection: $minutes) {
                    ForEach([15, 30, 45, 60, 90, 120, 180], id: \.self) { Text(verbatim: CalendarLayout.duration(TimeInterval($0 * 60))).tag($0) }
                }
            }
            Picker(L("Takvim", "Calendar"), selection: $calendarID) {
                ForEach(agenda.writable, id: \.id) { calendar in
                    let account = agenda.account(of: calendar.id)?.title
                    Text(verbatim: account.map { "\(calendar.title) · \($0)" } ?? calendar.title).tag(Optional(calendar.id))
                }
            }
            if let problem {
                Text(verbatim: problem).font(Theme.small).foregroundStyle(Theme.danger)
            }
        }
        .onAppear { calendarID = agenda.defaultCalendarID }
    }

    private func save() {
        let day = Calendar.current.startOfDay(for: start)
        let begin = allDay ? day : start
        let end = allDay ? (Calendar.current.date(byAdding: .day, value: 1, to: day) ?? day) : start.addingTimeInterval(TimeInterval(minutes * 60))
        do {
            try agenda.add(title: title.trimmingCharacters(in: .whitespaces), start: begin, end: end, allDay: allDay, calendarID: calendarID)
            Monitor.panelActions.flash(L("Etkinlik eklendi", "Event added"))
        } catch {
            Monitor.panelActions.flash(L("Etkinlik eklenemedi", "Couldn't add the event"))
        }
    }
}

// MARK: - Screenshots

extension KomutaCalendarModel {
    /// A made-up week for screenshots (`--demo-calendar`): never the Mac's own calendar.
    static func demoEvents(now: Date = Date()) -> [CalendarEvent] {
        let calendar = Calendar.current
        let week = CalendarLayout.week(of: now, calendar: calendar)
        let colors: [Color] = [Color(nsColor: .systemBlue), Color(nsColor: .systemPurple), Color(nsColor: .systemGreen), Color(nsColor: .systemOrange)]
        let names = [L("İş", "Work"), L("Kişisel", "Personal"), L("Ekip", "Team"), L("Aile", "Family")]
        func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
            calendar.date(bySettingHour: hour, minute: minute, second: 0, of: week[min(day, 6)]) ?? now
        }
        let plan: [(String, Int, Int, Int, Int, Int, Int, String?, Bool)] = [
            (L("Haftalık planlama", "Weekly planning"), 0, 9, 30, 10, 30, 2, nil, true),
            (L("Tasarım incelemesi", "Design review"), 0, 14, 0, 15, 0, 0, L("Toplantı odası 2", "Room 2"), false),
            (L("Spor", "Gym"), 1, 7, 30, 8, 30, 1, nil, false),
            (L("Müşteri görüşmesi", "Client call"), 1, 11, 0, 12, 0, 0, nil, true),
            (L("Öğle yemeği", "Lunch"), 1, 12, 30, 13, 30, 3, "Kadıköy", false),
            (L("Sprint demosu", "Sprint demo"), 2, 15, 0, 16, 30, 2, nil, true),
            (L("Kod incelemesi", "Code review"), 2, 15, 30, 16, 0, 0, nil, false),
            (L("Muhasebeci", "Accountant"), 3, 10, 0, 11, 0, 0, L("Ofis", "Office"), false),
            (L("1:1", "1:1"), 3, 16, 0, 16, 30, 2, nil, true),
            (L("Yatırımcı sunumu", "Investor pitch"), 4, 13, 0, 14, 30, 0, nil, true),
            (L("Akşam yemeği", "Dinner"), 5, 19, 30, 21, 30, 3, nil, false),
        ]
        var list = plan.enumerated().map { index, item in
            CalendarEvent(id: "demo\(index)", title: item.0, start: at(item.1, item.2, item.3), end: at(item.1, item.4, item.5),
                          allDay: false, calendar: names[item.6], calendarID: "c\(item.6)", color: colors[item.6], location: item.7,
                          meetingURL: item.8 ? URL(string: "https://meet.example.com/abc") : nil,
                          notes: item.8 ? L("Gündem: geçen haftanın notları, bu haftanın önceliği.", "Agenda: last week's notes, this week's priority.") : nil)
        }
        list.append(CalendarEvent(id: "demo-all", title: L("Bayram tatili", "Holiday"), start: week[5], end: calendar.date(byAdding: .day, value: 2, to: week[5]) ?? now,
                                  allDay: true, calendar: names[3], calendarID: "c3", color: colors[3], location: nil, meetingURL: nil))
        return list
    }
}
