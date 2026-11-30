// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import SwiftUI

/// A change to an event waiting to be written: a new time or new words, or (with no change) deleting it.
struct CalendarPending: Identifiable {
    let id = UUID()
    let event: CalendarEvent
    let change: CalendarAgenda.Change?
    /// Undoing a move: written as asked, without asking again.
    var undoing = false
}

extension CalendarEvent {
    /// The same event after a change, as it will come back from the calendar.
    func applying(_ change: CalendarAgenda.Change, color: Color? = nil, calendarName: String? = nil) -> CalendarEvent {
        CalendarEvent(id: (eventID ?? id) + "@\(change.start.timeIntervalSince1970)", title: change.title, start: change.start, end: change.end,
                      allDay: change.allDay, calendar: calendarName ?? calendar, calendarID: change.calendarID, color: color ?? self.color,
                      location: change.location, meetingURL: meetingURL, notes: change.notes, eventID: eventID ?? id,
                      editable: editable, recurring: recurring)
    }

    /// Whether this event can be moved, resized, edited and deleted from Komuta.
    var changeable: Bool { editable && eventID != nil }
}

extension KomutaCalendarModel {
    /// Whether events can be added: the calendar is open with a calendar to put them in (or it's the made-up week).
    var canAdd: Bool { demo != nil || (CalendarAgenda.shared.authorized && !CalendarAgenda.shared.writable.isEmpty) }

    /// The calendars an event can go in, for the pickers: the Mac's, or the made-up week's.
    var writableCalendars: [(id: String, title: String, color: Color)] {
        guard demo != nil else { return CalendarAgenda.shared.writable }
        return demoCalendars(editable: true)
    }

    /// The made-up week's calendars, from its events.
    func demoCalendars(editable: Bool = false) -> [(id: String, title: String, color: Color)] {
        var seen: Set<String> = []
        return (demo ?? []).filter { !editable || $0.editable }
            .compactMap { event in seen.insert(event.calendarID).inserted ? (event.calendarID, event.calendar, event.color) : nil }
            .sorted { $0.title.localizedCompare($1.title) == .orderedAscending }
    }

    /// A change asked for: one that doesn't repeat is written now (a move can be undone with ⌘Z); a repeating one asks
    /// "this event or the ones after it too"; deleting always asks first.
    func request(_ event: CalendarEvent, _ change: CalendarAgenda.Change?) {
        if let change, change == CalendarAgenda.Change(event) { return }
        let pending = CalendarPending(event: event, change: change)
        if change == nil || event.recurring {
            asking = pending
        } else {
            commit(pending, future: false)
        }
    }

    /// The dialog's answer: nil leaves everything as it was.
    func answer(_ pending: CalendarPending, future: Bool?) {
        asking = nil
        if let future { commit(pending, future: future) } else { revision += 1 }
    }

    func commit(_ pending: CalendarPending, future: Bool) {
        defer { revision += 1 }
        let event = pending.event
        guard let change = pending.change else {
            remove(event, future: future)
            return
        }
        let calendar = writableCalendars.first { $0.id == change.calendarID }
        let moved = event.applying(change, color: calendar?.color, calendarName: calendar?.title)
        // Only a time change of an event that doesn't repeat can be put back in one step.
        let timeOnly = change.title == event.title && change.calendarID == event.calendarID && change.location == event.location
            && change.notes == event.notes
        undo = timeOnly && !event.recurring && !pending.undoing ? CalendarPending(event: moved, change: CalendarAgenda.Change(event), undoing: true) : nil
        if var list = demo {
            if let index = list.firstIndex(where: { $0.id == event.id }) { list[index] = moved }
            demo = list
            return
        }
        do {
            try CalendarAgenda.shared.save(event, as: change, future: future)
            if pending.undoing {
                Monitor.panelActions.flash(L("Geri alındı", "Undone"))
            } else if undo != nil {
                Monitor.panelActions.flash(L("Kaydedildi · ⌘Z geri alır", "Saved · ⌘Z undoes"))
            } else {
                Monitor.panelActions.flash(L("Etkinlik kaydedildi", "Event saved"))
            }
        } catch {
            undo = nil
            Monitor.panelActions.flash(L("Etkinlik değiştirilemedi", "Couldn't change the event"))
        }
    }

    private func remove(_ event: CalendarEvent, future: Bool) {
        undo = nil
        if var list = demo {
            list.removeAll { $0.id == event.id }
            demo = list
            return
        }
        do {
            try CalendarAgenda.shared.delete(event, future: future)
            Monitor.panelActions.flash(L("Etkinlik silindi", "Event deleted"))
        } catch {
            Monitor.panelActions.flash(L("Etkinlik silinemedi", "Couldn't delete the event"))
        }
    }

    /// ⌘Z: the last move or resize put back.
    func undoLast() {
        guard let undo else { return }
        self.undo = nil
        commit(undo, future: false)
    }

    /// Adds a new event: to the Mac's calendar, or to the made-up week.
    func add(title: String, start: Date, end: Date, allDay: Bool, calendarID: String?, location: String?) {
        if var list = demo {
            let calendar = writableCalendars.first { $0.id == calendarID } ?? writableCalendars.first
            list.append(CalendarEvent(id: "demo-\(UUID().uuidString)", title: title, start: start, end: end, allDay: allDay,
                                      calendar: calendar?.title ?? "", calendarID: calendar?.id ?? "", color: calendar?.color ?? Theme.accent,
                                      location: location, meetingURL: nil, eventID: nil, editable: true))
            demo = list
            revision += 1
            return
        }
        do {
            try CalendarAgenda.shared.add(title: title, start: start, end: end, allDay: allDay, calendarID: calendarID, location: location)
            Monitor.panelActions.flash(L("Etkinlik eklendi", "Event added"))
        } catch {
            Monitor.panelActions.flash(L("Etkinlik eklenemedi", "Couldn't add the event"))
        }
        revision += 1
    }
}

/// The question a change to a repeating event (or a delete) needs, on the calendar page.
struct CalendarAskModifier: ViewModifier {
    @Bindable var model: KomutaCalendarModel

    func body(content: Content) -> some View {
        content.confirmationDialog(title, isPresented: Binding(get: { model.asking != nil }, set: { if !$0, let pending = model.asking { model.answer(pending, future: nil) } }),
                                   titleVisibility: .visible, presenting: model.asking) { pending in
            if pending.event.recurring {
                Button(pending.change == nil ? L("Yalnız bunu sil", "Delete only this one") : L("Yalnız bunu değiştir", "Change only this one"),
                       role: pending.change == nil ? .destructive : nil) { model.answer(pending, future: false) }
                Button(pending.change == nil ? L("Bunu ve sonrakileri sil", "Delete this and the ones after") : L("Bunu ve sonrakileri değiştir", "Change this and the ones after"),
                       role: pending.change == nil ? .destructive : nil) { model.answer(pending, future: true) }
            } else {
                Button(L("Sil", "Delete"), role: .destructive) { model.answer(pending, future: false) }
            }
            Button(L("Vazgeç", "Cancel"), role: .cancel) { model.answer(pending, future: nil) }
        } message: { pending in
            Text(pending.event.recurring ? L("Bu etkinlik tekrarlanıyor.", "This event repeats.") : L("Takviminden de silinir.", "It goes from your calendar too."))
        }
    }

    private var title: String {
        guard let pending = model.asking else { return "" }
        return pending.change == nil ? L("\"\(pending.event.title)\" silinsin mi?", "Delete \"\(pending.event.title)\"?")
            : L("\"\(pending.event.title)\" değişsin mi?", "Change \"\(pending.event.title)\"?")
    }
}

// MARK: - Editing in the card

/// An event's words and time, edited in its card: title, all day, start and end, calendar, place and notes; Save writes
/// them (asking first for a repeating one), Delete asks.
struct CalendarEventEditor: View {
    let event: CalendarEvent
    let model: KomutaCalendarModel
    let done: () -> Void
    @State private var change: CalendarAgenda.Change
    @FocusState private var titleFocused: Bool

    init(event: CalendarEvent, model: KomutaCalendarModel, done: @escaping () -> Void) {
        self.event = event
        self.model = model
        self.done = done
        _change = State(initialValue: CalendarAgenda.Change(event))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            TextField(L("Başlık", "Title"), text: $change.title)
                .textFieldStyle(.plain).font(Theme.title).foregroundStyle(Theme.text)
                .focused($titleFocused)
            Grid(alignment: .leading, horizontalSpacing: Theme.Spacing.s, verticalSpacing: Theme.Spacing.s) {
                GridRow {
                    label(L("Tüm gün", "All day"))
                    Toggle("", isOn: $change.allDay).labelsHidden().toggleStyle(.switch).controlSize(.mini)
                }
                GridRow {
                    label(L("Başlar", "Starts"))
                    DatePicker("", selection: startBinding, displayedComponents: change.allDay ? .date : [.date, .hourAndMinute]).labelsHidden()
                }
                GridRow {
                    label(L("Biter", "Ends"))
                    DatePicker("", selection: endBinding, in: change.start..., displayedComponents: change.allDay ? .date : [.date, .hourAndMinute]).labelsHidden()
                }
                GridRow {
                    label(L("Takvim", "Calendar"))
                    Picker("", selection: $change.calendarID) {
                        ForEach(model.writableCalendars, id: \.id) { calendar in
                            Text(verbatim: calendar.title).tag(calendar.id)
                        }
                    }
                    .labelsHidden().fixedSize()
                    .disabled(event.recurring)
                    .help(event.recurring ? L("Tekrarlanan bir etkinliğin takvimi Takvim uygulamasında değiştirilir.", "A repeating event's calendar is changed in Calendar.") : "")
                }
                GridRow {
                    label(L("Yer", "Place"))
                    TextField("", text: Binding(get: { change.location ?? "" }, set: { change.location = $0.isEmpty ? nil : $0 }),
                              prompt: Text(L("Adres ya da oda", "Address or room")))
                        .modifier(CalendarField())
                }
            }
            TextField("", text: Binding(get: { change.notes ?? "" }, set: { change.notes = $0.isEmpty ? nil : $0 }),
                      prompt: Text(L("Notlar", "Notes")), axis: .vertical)
                .lineLimit(3...8)
                .modifier(CalendarField())
            HStack(spacing: Theme.Spacing.s) {
                Button(L("Sil…", "Delete…"), role: .destructive) {
                    done()
                    model.request(event, nil)
                }
                .buttonStyle(TextButtonStyle(font: Theme.body, color: Theme.danger))
                Spacer(minLength: 0)
                Button(L("Vazgeç", "Cancel"), action: done).keyboardShortcut(.cancelAction)
                Button(L("Kaydet", "Save")) {
                    var final = change
                    final.title = final.title.trimmingCharacters(in: .whitespaces)
                    if final.title.isEmpty { final.title = event.title }
                    if final.allDay {
                        // An all-day event runs from the start of its first day to the start of the day after its last.
                        let calendar = Calendar.current
                        final.start = calendar.startOfDay(for: final.start)
                        let last = calendar.startOfDay(for: max(final.end.addingTimeInterval(-1), final.start))
                        final.end = calendar.date(byAdding: .day, value: 1, to: last) ?? final.start
                    }
                    done()
                    model.request(event, final)
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
            }
            .padding(.top, Theme.Spacing.xs)
        }
        .environment(\.locale, Format.locale)
        .onAppear { titleFocused = true }
    }

    private func label(_ text: String) -> some View {
        Text(verbatim: text).font(Theme.small).foregroundStyle(Theme.textMuted).gridColumnAlignment(.trailing)
    }

    /// Moving the start keeps the length, as in Calendar.app.
    private var startBinding: Binding<Date> {
        Binding(get: { change.start }, set: { start in
            let length = change.end.timeIntervalSince(change.start)
            change.start = start
            change.end = start.addingTimeInterval(max(length, 0))
        })
    }

    private var endBinding: Binding<Date> {
        Binding(get: { change.end }, set: { change.end = max($0, change.start) })
    }
}

/// A soft field in the card, like the panel's: no bezel, the field fill, rounded by 6.
private struct CalendarField: ViewModifier {
    func body(content: Content) -> some View {
        content
            .textFieldStyle(.plain)
            .font(Theme.body)
            .padding(.horizontal, Theme.Spacing.s)
            .padding(.vertical, Theme.Spacing.xs)
            .background(Theme.field, in: RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous))
    }
}

// MARK: - New event

/// Adding an event: a sentence ("yarın 15:00 Ali ile kahve 1 saat") fills in the rest as you type, with what it
/// understood said under it; every field can still be set by hand. Saved only on Save.
struct CalendarNewEventSheet: View {
    let model: KomutaCalendarModel
    @State private var sentence = ""
    @State private var title = ""
    @State private var start: Date
    @State private var end: Date
    @State private var allDay: Bool
    @State private var location = ""
    @State private var calendarID: String?
    @FocusState private var sentenceFocused: Bool
    /// Where the add started (a click, a drag, the next half hour), what the sentence fills in from.
    private let base: Date
    private let length: TimeInterval

    init(model: KomutaCalendarModel, start: Date, end: Date?, allDay: Bool, sentence: String = "") {
        self.model = model
        _sentence = State(initialValue: sentence)
        let finish = end ?? start.addingTimeInterval(allDay ? 24 * 3600 : 3600)
        base = start
        length = max(finish.timeIntervalSince(start), 15 * 60)
        _start = State(initialValue: start)
        _end = State(initialValue: allDay ? start : finish)
        _allDay = State(initialValue: allDay)
    }

    var body: some View {
        KomutaSheet(title: L("Yeni etkinlik", "New event"), height: 440,
                    canSave: !title.trimmingCharacters(in: .whitespaces).isEmpty, save: save) {
            Section {
                TextField(L("Yaz", "Type it"), text: $sentence, prompt: Text(L("yarın 15:00 Ali ile kahve 1 saat", "lunch with Sam tomorrow at 1")))
                    .focused($sentenceFocused)
                    .onChange(of: sentence) { read() }
                HStack(spacing: Theme.Spacing.xs) {
                    Image(systemName: parsed.understood ? "sparkles" : "text.cursor").foregroundStyle(parsed.understood ? Theme.accent : Theme.textMuted)
                    Text(verbatim: preview).font(Theme.small).foregroundStyle(Theme.textMuted).lineLimit(1)
                }
                .help(L("Gün (yarın, cuma, 5 aralık), saat (15:00, 3'te, 10-11), süre (1 saat, 30 dk), tüm gün, @yer ve #takvim anlaşılır.",
                        "Understands a day (tomorrow, friday, dec 5), a time (3pm, 15:00, 10-11), a length (1 hour, 30 min), all day, @place and #calendar."))
            }
            Section {
                TextField(L("Başlık", "Title"), text: $title, prompt: Text(L("Toplantı, randevu…", "Meeting, appointment…")))
                Toggle(L("Tüm gün", "All day"), isOn: $allDay)
                DatePicker(L("Başlar", "Starts"), selection: startBinding, displayedComponents: allDay ? .date : [.date, .hourAndMinute])
                DatePicker(L("Biter", "Ends"), selection: $end, in: start..., displayedComponents: allDay ? .date : [.date, .hourAndMinute])
                Picker(L("Takvim", "Calendar"), selection: $calendarID) {
                    ForEach(model.writableCalendars, id: \.id) { calendar in
                        let account = model.demo == nil ? CalendarAgenda.shared.account(of: calendar.id)?.title : nil
                        Text(verbatim: account.map { "\(calendar.title) · \($0)" } ?? calendar.title).tag(Optional(calendar.id))
                    }
                }
                TextField(L("Yer", "Place"), text: $location, prompt: Text(L("İsteğe bağlı", "Optional")))
            }
        }
        .environment(\.locale, Format.locale)
        .onAppear {
            calendarID = model.demo == nil ? CalendarAgenda.shared.defaultCalendarID : model.writableCalendars.first?.id
            sentenceFocused = true
            if !sentence.isEmpty { read() }
        }
    }

    private var parsed: CalendarQuickAdd {
        CalendarQuickAdd.parse(sentence, now: Date(), calendar: .current, turkish: Prefs.isTurkish)
    }

    /// What the sentence came to: "Tue 1 Dec · 15:00–16:00 · Ali ile kahve · Kadıköy".
    private var preview: String {
        guard !sentence.trimmingCharacters(in: .whitespaces).isEmpty else {
            return L("Yaz, gerisi kendiliğinden dolsun", "Type a sentence and the rest fills in")
        }
        let locale = Format.locale
        let day = start.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(locale))
        let time: String
        if allDay {
            let last = Calendar.current.date(byAdding: .day, value: -1, to: end) ?? end
            time = Calendar.current.isDate(last, inSameDayAs: start) || last < start ? L("tüm gün", "all day")
                : L("tüm gün, \(last.formatted(.dateTime.day().month(.abbreviated).locale(locale)))'e kadar", "all day, until \(last.formatted(.dateTime.day().month(.abbreviated).locale(locale)))")
        } else {
            let style = Date.FormatStyle(date: .omitted, time: .shortened).locale(locale)
            time = "\(start.formatted(style))–\(end.formatted(style)) (\(CalendarLayout.duration(end.timeIntervalSince(start))))"
        }
        return [day, time, title.isEmpty ? nil : title, location.isEmpty ? nil : location].compactMap { $0 }.joined(separator: " · ")
    }

    /// Fills the fields from the sentence as it is typed.
    private func read() {
        let quick = parsed
        title = quick.title
        let span = quick.interval(base: base, length: length, calendar: .current)
        allDay = span.allDay
        start = span.start
        // The end field of an all-day event shows its last day.
        end = span.allDay ? (Calendar.current.date(byAdding: .day, value: -1, to: span.end) ?? span.start) : span.end
        location = quick.location ?? ""
        if let wanted = quick.calendar.map(CalendarQuickAdd.fold),
           let found = model.writableCalendars.first(where: { CalendarQuickAdd.fold($0.title).hasPrefix(wanted) }) {
            calendarID = found.id
        }
    }

    /// Moving the start keeps the length.
    private var startBinding: Binding<Date> {
        Binding(get: { start }, set: { value in
            let length = end.timeIntervalSince(start)
            start = value
            end = value.addingTimeInterval(max(length, 0))
        })
    }

    private func save() {
        let calendar = Calendar.current
        let begin = allDay ? calendar.startOfDay(for: start) : start
        let finish = allDay ? (calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: max(end, start))) ?? begin) : max(end, start.addingTimeInterval(15 * 60))
        model.add(title: title.trimmingCharacters(in: .whitespaces), start: begin, end: finish, allDay: allDay, calendarID: calendarID,
                  location: location.trimmingCharacters(in: .whitespaces).isEmpty ? nil : location)
    }
}

// MARK: - Keys

/// The calendar's single keys, only while its window is in front and no text is being typed: ← → move, T today,
/// D W M L the views, N a new event, ⌘Z undoes a move.
struct CalendarKeys: NSViewRepresentable {
    /// A key pressed: its code, its modifiers and its letter; true when the calendar used it.
    typealias Handler = (UInt16, NSEvent.ModifierFlags, String?) -> Bool
    let handle: Handler

    func makeNSView(context: Context) -> KeyView {
        let view = KeyView()
        view.handle = handle
        return view
    }

    func updateNSView(_ view: KeyView, context: Context) { view.handle = handle }

    final class KeyView: NSView {
        var handle: Handler?
        private var monitor: Any?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            guard window != nil else { return }
            let number = window?.windowNumber
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard event.windowNumber == number else { return event }
                let code = event.keyCode, flags = event.modifierFlags, characters = event.charactersIgnoringModifiers
                let handled = MainActor.assumeIsolated {
                    // Not while typing, nor under a sheet or a popover of its own.
                    guard let self, let window = self.window, window.isKeyWindow, window.attachedSheet == nil,
                          !(window.firstResponder is NSText), let handle = self.handle else { return false }
                    return handle(code, flags, characters)
                }
                return handled ? nil : event
            }
        }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}

extension KomutaCalendarModel {
    /// What a key does on the calendar page; false lets it go on to the rest of the window.
    func key(code: UInt16, flags all: NSEvent.ModifierFlags, characters: String?) -> Bool {
        let flags = all.intersection([.command, .control, .option])
        if flags == .command, characters?.lowercased() == "z", undo != nil {
            undoLast()
            return true
        }
        guard flags.isEmpty, adding == nil, asking == nil else { return false }
        switch code {
        case 123: step(-1); return true
        case 124: step(1); return true
        default: break
        }
        switch characters?.lowercased() {
        case "t": goToday()
        case "d", "g": mode = .day
        case "w", "h": mode = .week
        case "m", "a": mode = .month
        case "l": mode = .list
        case "n": if canAdd { adding = .init(start: nextSlot) } else { return false }
        default: return false
        }
        return true
    }
}
