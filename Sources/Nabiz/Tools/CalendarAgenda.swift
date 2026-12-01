// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import EventKit
import SwiftUI

/// Today's meetings from the Mac's calendars (iCloud, Google, Exchange… whatever Calendar.app has): the panel
/// section, launcher rows, a heads-up a minute before a meeting, and one click to join its call.
/// Nothing is read until the calendar is turned on, which is when macOS asks for access.
@MainActor
@Observable
final class CalendarAgenda {
    static let shared = CalendarAgenda()

    struct Event: Identifiable, Equatable {
        let id: String
        let title: String
        let start: Date
        let end: Date
        let allDay: Bool
        let calendar: String
        let calendarID: String
        let color: Color
        let location: String?
        let meetingURL: URL?
        /// The event's notes, for Komuta's event card.
        var notes: String?
        /// Calendar.app's own id for it, to show it there.
        var eventID: String?
        /// Its calendar takes changes (not a subscription, birthdays or a shared calendar you can only read).
        var editable = false
        /// It repeats, so a change asks whether it is for this one or the ones after it too.
        var recurring = false

        var isNow: Bool { start <= Date() && end > Date() }
    }

    private(set) var authorized = false
    private(set) var denied = false
    /// Every event left today, then tomorrow's when today is done.
    private(set) var upcoming: [Event] = []
    private(set) var calendars: [(id: String, title: String, color: Color)] = []
    /// The calendars new events can go in (not birthdays, holidays or subscriptions).
    private(set) var writable: [(id: String, title: String, color: Color)] = []
    /// Bumped whenever the calendars change, so views showing other days read them again.
    private(set) var revision = 0
    /// The accounts the calendars come from (iCloud, Google, Exchange…), as the Mac's Internet Accounts have them.
    private(set) var accounts: [Account] = []

    struct Account: Identifiable, Equatable {
        let id: String
        let title: String
        /// "iCloud", "Google", "Exchange", "On My Mac"…
        let kind: String
        let calendars: [String]
    }

    /// System Settings → Internet Accounts, where a Google (or Outlook, Exchange) account adds its calendars to the Mac.
    func addAccount() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Internet-Accounts-Settings.extension") { NSWorkspace.shared.open(url) }
    }

    /// The account a calendar belongs to, by its id.
    func account(of calendarID: String) -> Account? { accounts.first { $0.calendars.contains(calendarID) } }
    @ObservationIgnored private let store = EKEventStore()
    @ObservationIgnored private var observer: NSObjectProtocol?
    @ObservationIgnored private var loadedAt: Date?
    @ObservationIgnored private var alerted: Set<String> = []

    private init() { readStatus() }

    var enabled: Bool { Prefs.bool(Prefs.calendarEnabled) }

    /// The next timed event that hasn't ended, for the menu, the launcher and "join".
    var next: Event? { upcoming.first { !$0.allDay && $0.end > Date() } }

    private func readStatus() {
        let status = EKEventStore.authorizationStatus(for: .event)
        authorized = status == .fullAccess
        denied = status == .denied || status == .restricted
    }

    /// Follows the setting: asks for access the first time, then keeps the list fresh.
    func update() {
        guard enabled else {
            upcoming = []
            return
        }
        readStatus()
        if !authorized && !denied {
            Task {
                _ = try? await store.requestFullAccessToEvents()
                readStatus()
                if authorized { observeChanges(); reload() }
            }
            return
        }
        guard authorized else { return }
        observeChanges()
        refreshIfNeeded()
    }

    private func observeChanges() {
        guard observer == nil else { return }
        observer = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { _ in
            MainActor.assumeIsolated { CalendarAgenda.shared.reload() }
        }
    }

    func refreshIfNeeded() {
        guard enabled, authorized else { return }
        if let loadedAt, Date().timeIntervalSince(loadedAt) < 60, Calendar.current.isDateInToday(loadedAt) { return }
        // On the same day only the list of what's next can have moved on (a change to the calendars themselves comes
        // with `EKEventStoreChanged`); a new day reads everything again.
        if let loadedAt, Calendar.current.isDateInToday(loadedAt) {
            self.loadedAt = Date()
            let next = nextEvents()
            if next != upcoming { upcoming = next }
            return
        }
        reload()
    }

    func reload() {
        guard authorized else { return }
        loadedAt = Date()
        revision += 1
        let all = store.calendars(for: .event).sorted { $0.title.localizedCompare($1.title) == .orderedAscending }
        calendars = all.map { ($0.calendarIdentifier, $0.title, Color(nsColor: $0.color)) }
        accounts = Self.accounts(all)
        writable = all.filter(\.allowsContentModifications).map { ($0.calendarIdentifier, $0.title, Color(nsColor: $0.color)) }
        upcoming = nextEvents()
    }

    /// The rest of today, or (with no meetings left today) today's all-day ones and tomorrow's first few.
    private func nextEvents() -> [Event] {
        let today = events(from: Date(), to: Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: Date()))!)
        if today.contains(where: { !$0.allDay }) { return today }
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: Date()))!
        return today + events(from: tomorrow, to: Calendar.current.date(byAdding: .day, value: 1, to: tomorrow)!).filter { !$0.allDay }.prefix(3)
    }

    /// From now until the end of the given number of days.
    func events(days: Int) -> [Event] {
        let end = Calendar.current.date(byAdding: .day, value: days, to: Calendar.current.startOfDay(for: Date()))!
        return events(from: Date(), to: end)
    }

    /// Every event between two moments (any days, past or ahead), all-day ones first; hidden calendars left out.
    func events(from start: Date, to end: Date) -> [Event] {
        guard authorized, start < end else { return [] }
        let hidden = Set(Prefs.string(Prefs.calendarHidden).split(separator: ",").map(String.init))
        let wanted = store.calendars(for: .event).filter { !hidden.contains($0.calendarIdentifier) }
        guard !wanted.isEmpty else { return [] }
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: wanted)
        return store.events(matching: predicate)
            .filter { $0.endDate > start && $0.status != .canceled && !Self.declined($0) }
            .sorted { ($0.isAllDay ? 0 : 1, $0.startDate) < ($1.isAllDay ? 0 : 1, $1.startDate) }
            .map { event in
                Event(id: (event.eventIdentifier ?? UUID().uuidString) + "@\(event.startDate.timeIntervalSince1970)",
                      title: event.title?.isEmpty == false ? event.title : L("(Başlıksız)", "(No title)"),
                      start: event.startDate, end: event.endDate, allDay: event.isAllDay,
                      calendar: event.calendar.title, calendarID: event.calendar.calendarIdentifier,
                      color: Color(nsColor: event.calendar.color),
                      location: event.location.flatMap { $0.isEmpty ? nil : $0 },
                      meetingURL: Self.meetingURL(event.url, event.location, event.notes),
                      notes: event.notes.flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 },
                      eventID: event.eventIdentifier,
                      editable: event.calendar.allowsContentModifications,
                      recurring: event.hasRecurrenceRules)
            }
    }

    /// The calendars grouped by the account they come from, in the order the accounts first appear.
    private static func accounts(_ calendars: [EKCalendar]) -> [Account] {
        var order: [String] = []
        var found: [String: (source: EKSource, calendars: [String])] = [:]
        for calendar in calendars {
            guard let source = calendar.source else { continue }
            let id = source.sourceIdentifier
            if found[id] == nil { order.append(id); found[id] = (source, []) }
            found[id]?.calendars.append(calendar.calendarIdentifier)
        }
        return order.compactMap { id in
            guard let entry = found[id] else { return nil }
            return Account(id: id, title: entry.source.title, kind: kind(entry.source.sourceType, title: entry.source.title), calendars: entry.calendars)
        }
    }

    /// What kind of account a source is; a CalDAV one named after Google or Gmail is Google's.
    nonisolated static func kind(_ type: EKSourceType, title: String) -> String {
        switch type {
        case .mobileMe: return "iCloud"
        case .exchange: return "Exchange"
        case .local: return L("Bu Mac", "On My Mac")
        case .subscribed: return L("Abonelik", "Subscribed")
        case .birthdays: return L("Doğum günleri", "Birthdays")
        case .calDAV:
            let lower = title.lowercased()
            return lower.contains("google") || lower.contains("gmail") ? "Google" : "CalDAV"
        @unknown default: return L("Hesap", "Account")
        }
    }

    /// Meetings the user said no to stay out of the way.
    private static func declined(_ event: EKEvent) -> Bool {
        event.attendees?.first { $0.isCurrentUser }?.participantStatus == .declined
    }

    nonisolated private static let meetingHosts = ["zoom.us", "zoom.com", "meet.google.com", "teams.microsoft.com", "teams.live.com", "webex.com",
                                       "facetime.apple.com", "whereby.com", "around.co", "meet.jit.si", "gotomeeting.com", "chime.aws",
                                       "app.slack.com", "discord.gg", "discord.com"]

    /// The first link to a video call in the event's URL, location or notes.
    nonisolated static func meetingURL(_ url: URL?, _ location: String?, _ notes: String?) -> URL? {
        let isMeeting: (URL) -> Bool = { link in
            guard let host = link.host()?.lowercased() else { return false }
            return meetingHosts.contains { host == $0 || host.hasSuffix("." + $0) }
        }
        if let url, isMeeting(url) { return url }
        let text = [location, notes].compactMap { $0 }.joined(separator: "\n")
        guard !text.isEmpty, let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return nil }
        return detector.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap(\.url).first(where: isMeeting)
    }

    func join(_ event: Event) {
        guard let url = event.meetingURL else { return }
        NSWorkspace.shared.open(url)
    }

    func openInCalendar() {
        NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Calendar.app"))
    }

    /// The event itself in Calendar.app; the app alone when it can't be found.
    func show(_ event: Event) {
        let id = event.eventID?.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed)
        if let id, let url = URL(string: "ical://ekevent/\(id)?method=show&options=more"), NSWorkspace.shared.open(url) { return }
        openInCalendar()
    }

    /// The calendar new events go in unless another is picked: the Mac's default when it can take them.
    var defaultCalendarID: String? {
        guard authorized else { return nil }
        if let id = store.defaultCalendarForNewEvents?.calendarIdentifier, writable.contains(where: { $0.id == id }) { return id }
        return writable.first?.id
    }

    /// Adds an event you asked for (Komuta's "New event"); nothing is ever added on its own.
    func add(title: String, start: Date, end: Date, allDay: Bool, calendarID: String?, location: String? = nil) throws {
        guard authorized else { throw CocoaError(.featureUnsupported) }
        let event = EKEvent(eventStore: store)
        event.title = title
        event.location = location
        event.startDate = start
        event.endDate = max(end, start.addingTimeInterval(allDay ? 0 : 15 * 60))
        event.isAllDay = allDay
        guard let calendar = calendarID.flatMap({ store.calendar(withIdentifier: $0) }) ?? store.defaultCalendarForNewEvents else {
            throw CocoaError(.featureUnsupported)
        }
        event.calendar = calendar
        try store.save(event, span: .thisEvent, commit: true)
        reload()
    }

    /// What can be changed in an event from Komuta: its words, its time and its calendar.
    struct Change: Equatable {
        var title: String
        var start: Date
        var end: Date
        var allDay: Bool
        var calendarID: String
        var location: String?
        var notes: String?

        init(_ event: Event) {
            title = event.title
            start = event.start
            end = event.end
            allDay = event.allDay
            calendarID = event.calendarID
            location = event.location
            notes = event.notes
        }
    }

    /// The stored event behind one on screen: the occurrence on its day, so changing a repeating event's Tuesday
    /// doesn't change its first one.
    private func stored(_ event: Event) -> EKEvent? {
        guard authorized, let id = event.eventID, let calendar = store.calendar(withIdentifier: event.calendarID) else { return nil }
        let predicate = store.predicateForEvents(withStart: event.start.addingTimeInterval(-1), end: event.end.addingTimeInterval(1), calendars: [calendar])
        if let found = store.events(matching: predicate).first(where: { $0.eventIdentifier == id && $0.startDate == event.start }) { return found }
        // Only an event that doesn't repeat is safe to find by its id alone.
        guard let single = store.event(withIdentifier: id), !single.hasRecurrenceRules else { return nil }
        return single
    }

    /// Saves a change you made to an event (moved, resized or edited); for a repeating one, `future` says whether the
    /// ones after it change too. Only what changed is written, so notes and the rest stay as they were.
    func save(_ event: Event, as change: Change, future: Bool) throws {
        guard let stored = stored(event) else { throw CocoaError(.fileNoSuchFile) }
        let before = Change(event)
        if change.title != before.title { stored.title = change.title }
        if change.allDay != before.allDay { stored.isAllDay = change.allDay }
        if change.start != before.start || change.allDay != before.allDay { stored.startDate = change.start }
        if change.end != before.end || change.allDay != before.allDay {
            stored.endDate = max(change.end, change.start.addingTimeInterval(change.allDay ? 0 : 15 * 60))
        }
        if change.location != before.location { stored.location = change.location }
        if change.notes != before.notes { stored.notes = change.notes }
        if change.calendarID != before.calendarID, let calendar = store.calendar(withIdentifier: change.calendarID) { stored.calendar = calendar }
        try store.save(stored, span: future ? .futureEvents : .thisEvent, commit: true)
        reload()
    }

    /// Deletes an event you asked to delete; for a repeating one, `future` takes the ones after it too.
    func delete(_ event: Event, future: Bool) throws {
        guard let stored = stored(event) else { throw CocoaError(.fileNoSuchFile) }
        try store.remove(stored, span: future ? .futureEvents : .thisEvent, commit: true)
        reload()
    }

    /// Called every second: a notification a minute before each meeting, once.
    func tick() {
        guard enabled, authorized else { return }
        refreshIfNeeded()
        guard Prefs.bool(Prefs.calendarAlert) else { return }
        let now = Date()
        for event in upcoming where !event.allDay && !alerted.contains(event.id) {
            let left = event.start.timeIntervalSince(now)
            guard left <= 60 && left > -30 else { continue }
            alerted.insert(event.id)
            let body = event.meetingURL != nil
                ? L("Katılmak için panelde ya da başlatıcıda \"katıl\".", "Join from the panel, or type \"join\" in the launcher.")
                : event.location ?? event.calendar
            Notifier.shared.post(id: "calendar-\(event.id)", title: L("1 dk sonra: \(event.title)", "In 1 min: \(event.title)"), body: body,
                                 open: event.meetingURL.map { .url($0) } ?? .komuta(.calendar))
        }
    }

    /// "10:00–10:30", "now · until 10:30", "all day".
    static func timeText(_ event: Event) -> String {
        if event.allDay { return L("tüm gün", "all day") }
        let start = event.start.formatted(date: .omitted, time: .shortened)
        let end = event.end.formatted(date: .omitted, time: .shortened)
        if event.isNow { return L("şimdi · \(end)'e kadar", "now · until \(end)") }
        let day = Calendar.current.isDateInTomorrow(event.start) ? L("yarın ", "tomorrow ") : ""
        return "\(day)\(start)–\(end)"
    }

    /// "in 12 min", "in 2 h", for the next meeting.
    static func untilText(_ event: Event) -> String {
        if event.isNow { return L("şimdi", "now") }
        let minutes = Int(event.start.timeIntervalSinceNow / 60) + 1
        if minutes < 60 { return L("\(minutes) dk sonra", "in \(minutes) min") }
        let hours = minutes / 60
        return Calendar.current.isDateInToday(event.start) ? L("\(hours) sa sonra", "in \(hours) h") : timeText(event)
    }
}
