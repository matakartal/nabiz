// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import SwiftUI

/// One thing Komuta's search found, and how to open it.
struct KomutaHit: Identifiable {
    let id: String
    let section: KomutaHitSection
    let symbol: String
    let title: String
    var detail: String?
    let open: @MainActor () -> Void
}

/// Where a result comes from; the sidebar lists them in this order, each under its heading.
enum KomutaHitSection: Int, CaseIterable, Comparable {
    case pages, companies, notes, chats, calendar, life, settings

    static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }

    var title: String {
        switch self {
        case .pages: L("Sayfalar", "Pages")
        case .companies: L("Şirketler", "Companies")
        case .notes: L("Notlar", "Notes")
        case .chats: L("Sohbetler", "Chats")
        case .calendar: L("Takvim", "Calendar")
        case .life: L("Hayat", "Life")
        case .settings: L("Ayarlar", "Settings")
        }
    }
}

/// Komuta's sidebar search: every page, and inside them what you wrote and keep (companies and their work, people,
/// decisions and links; notes; chats; the next two months of the calendar; goals, dates and the journal; Settings).
/// All read here, on this Mac.
@MainActor
enum KomutaSearch {
    /// Up to `each` results a section, best first within it.
    static func hits(_ query: String, state: KomutaState, pages: [KomutaPage], each: Int = 6) -> [KomutaHit] {
        let words = query.trimmingCharacters(in: .whitespaces)
        guard !words.isEmpty else { return [] }
        let found: (String?) -> Bool = { text in text.map { matches($0, words) } ?? false }
        var list: [KomutaHit] = []

        // Pages, companies and products by name or what they hold.
        for page in pages where found(page.title) || found(page.keywords) || found(page.group?.title) {
            list.append(KomutaHit(id: "page:\(page.id)", section: .pages, symbol: page.symbol, title: page.title,
                                  detail: page.parentTitle) { state.go(page) })
        }

        // Inside each company: its work, people, decisions, links and details.
        for company in CompanyStore.shared.companies {
            let go: @MainActor () -> Void = { state.go(.company(company.id)) }
            for task in company.tasks where found(task.title) {
                list.append(KomutaHit(id: "task:\(task.id)", section: .companies, symbol: task.done == nil ? "circle" : "checkmark.circle",
                                      title: task.title, detail: company.name, open: go))
            }
            for person in company.people where found(person.name) || found(person.role) || found(person.email) {
                list.append(KomutaHit(id: "person:\(person.id)", section: .companies, symbol: "person.crop.circle",
                                      title: person.name, detail: [person.role, company.name].filter { !$0.isEmpty }.joined(separator: " · "), open: go))
            }
            for decision in company.decisions where found(decision.text) {
                list.append(KomutaHit(id: "decision:\(decision.id)", section: .companies, symbol: "checkmark.seal",
                                      title: decision.text, detail: company.name, open: go))
            }
            for link in company.links where found(link.title) || found(link.url) {
                list.append(KomutaHit(id: "link:\(link.id)", section: .companies, symbol: "link", title: link.title, detail: company.name, open: go))
            }
            for item in company.details.filled where found(item.value) {
                list.append(KomutaHit(id: "detail:\(company.id):\(item.label)", section: .companies, symbol: "building.2",
                                      title: item.label, detail: company.name, open: go))
            }
        }

        // Notes, by their text.
        for note in NoteStore.shared.notes where found(note.text) {
            let title = note.text.split(separator: "\n").first.map(String.init) ?? ""
            list.append(KomutaHit(id: "note:\(note.id)", section: .notes, symbol: "note.text", title: title.isEmpty ? L("Not", "Note") : title,
                                  detail: snippet(note.text, words)) {
                NoteStore.shared.select(note.id)
                state.go(.notes)
            })
        }

        // Chats, by their title (the saved chats are read once, when you search).
        AIChatStore.shared.loadIfNeeded()
        for chat in AIChatStore.shared.conversations where found(chat.title) {
            list.append(KomutaHit(id: "chat:\(chat.id)", section: .chats, symbol: "bubble.left.and.bubble.right", title: chat.title,
                                  detail: chat.engine.shortName) { AIChatWindow.show(chat) })
        }

        // The next two months of the calendar.
        let agenda = CalendarAgenda.shared
        if Prefs.bool(Prefs.calendarEnabled), agenda.authorized {
            for event in agenda.events(days: 60) where found(event.title) || found(event.location) {
                list.append(KomutaHit(id: "event:\(event.id)", section: .calendar, symbol: "calendar", title: event.title,
                                      detail: event.start.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute().locale(Format.locale))) {
                    state.calendar.open(event.start, as: .day)
                    state.go(.calendar)
                })
            }
        }

        // Life: goals, dates, the journal, habits.
        let life = LifeStore.shared
        for goal in life.goals where found(goal.title) {
            list.append(KomutaHit(id: "goal:\(goal.id)", section: .life, symbol: "target", title: goal.title,
                                  detail: Format.percent(goal.fraction(life.value(goal)))) { state.go(.goals) })
        }
        for date in life.dates where found(date.title) {
            list.append(KomutaHit(id: "date:\(date.id)", section: .life, symbol: date.kind.symbol, title: date.title,
                                  detail: CompanyDates.text(date.next())) { state.go(.dates) })
        }
        for (key, day) in life.journal.sorted(by: { $0.key > $1.key }) where found(day.text) {
            list.append(KomutaHit(id: "journal:\(key)", section: .life, symbol: "book.closed", title: day.text, detail: key) { state.go(.journal) })
        }
        for habit in HabitStore.shared.habits where found(habit.title) {
            list.append(KomutaHit(id: "habit:\(habit.id)", section: .life, symbol: habit.symbol, title: habit.title,
                                  detail: L("Alışkanlık", "Habit")) { state.go(.habits) })
        }

        // Settings, with the same search Settings has.
        for hit in SettingsIndex.search(words, limit: each) {
            list.append(KomutaHit(id: "setting:\(hit.id)", section: .settings, symbol: hit.target.page.symbol, title: hit.title,
                                  detail: hit.target.page.title) { SettingsWindow.show(hit.target.page, anchor: hit.target.anchor) })
        }

        // Keep each section short, in section order.
        var counts: [KomutaHitSection: Int] = [:]
        return list.stableSorted { $0.section < $1.section }.filter { hit in
            counts[hit.section, default: 0] += 1
            return counts[hit.section, default: 0] <= each
        }
    }

    /// Every word found somewhere in the text, ignoring case and accents ("sirket" finds "Şirket").
    nonisolated static func matches(_ text: String, _ query: String) -> Bool {
        let haystack = Fuzzy.fold(text)
        return Fuzzy.fold(query).split(separator: " ").allSatisfy { haystack.contains($0) }
    }

    /// The part of a long text around the first word searched for.
    nonisolated static func snippet(_ text: String, _ query: String, length: Int = 60) -> String {
        let flat = text.replacingOccurrences(of: "\n", with: " ")
        guard let word = query.split(separator: " ").first,
              let range = flat.range(of: word, options: [.caseInsensitive, .diacriticInsensitive]) else { return String(flat.prefix(length)) }
        let start = flat.index(range.lowerBound, offsetBy: -20, limitedBy: flat.startIndex) ?? flat.startIndex
        let end = flat.index(start, offsetBy: length, limitedBy: flat.endIndex) ?? flat.endIndex
        return (start > flat.startIndex ? "…" : "") + flat[start..<end] + (end < flat.endIndex ? "…" : "")
    }
}

private extension Array {
    /// Sorted, keeping the order of equal elements.
    func stableSorted(by less: (Element, Element) -> Bool) -> [Element] {
        enumerated().sorted { a, b in less(a.element, b.element) || (!less(b.element, a.element) && a.offset < b.offset) }.map(\.element)
    }
}
