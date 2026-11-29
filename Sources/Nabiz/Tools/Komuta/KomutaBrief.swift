// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import SwiftUI

/// The day in two or three sentences at the top of Komuta's overview: built from what Komuta already knows (meetings,
/// what's due, habits, reading, the Mac), and, when Apple's on-device model is there and turned on, written up by it
/// in plain words. Nothing leaves the Mac: no other model is ever asked.
@MainActor
@Observable
final class KomutaBrief {
    static let shared = KomutaBrief()
    private(set) var text = ""
    /// Written by the on-device model (otherwise the facts as they are).
    private(set) var byModel = false
    private(set) var writing = false
    @ObservationIgnored private var factsKey = ""
    @ObservationIgnored private var writtenAt: Date?
    @ObservationIgnored private var task: Task<Void, Never>?

    /// Builds the brief again when the facts changed, at most every ten minutes unless asked (`force`).
    func refresh(monitor: Monitor, force: Bool = false) {
        guard Prefs.bool(Prefs.komutaBrief) else { text = ""; return }
        let facts = Self.facts(monitor: monitor)
        let key = facts.joined(separator: "|")
        let fresh = writtenAt.map { Date().timeIntervalSince($0) < 600 } ?? false
        guard force || key != factsKey || !fresh else { return }
        factsKey = key
        writtenAt = Date()
        text = facts.isEmpty ? L("Bugün için dikkat isteyen bir şey yok.", "Nothing needs you today.") : facts.joined(separator: " ")
        byModel = false
        guard !facts.isEmpty, Prefs.bool(Prefs.komutaBriefModel), OnDeviceAI.problem == nil else { return }
        task?.cancel()
        writing = true
        let request = AIRequest(engine: .onDevice, system: Self.system, prompt: facts.map { "- " + $0 }.joined(separator: "\n"))
        task = Task { [weak self] in
            var written = ""
            do {
                for try await progress in AIRunner.stream(request) { written = progress.text }
            } catch {
                written = ""
            }
            guard let self, !Task.isCancelled else { return }
            writing = false
            let clean = written.trimmingCharacters(in: .whitespacesAndNewlines)
            // A short, plain answer only; anything odd keeps the facts as they are.
            if !clean.isEmpty, clean.count < 600, !clean.contains("```") {
                text = clean
                byModel = true
            }
        }
    }

    private static var system: String {
        L("""
        Kullanıcının bugününü 2-3 kısa cümleyle, sıcak ve sade bir dille özetle. Yalnızca verilen bilgileri kullan, \
        yeni bilgi ekleme, liste yapma, selam verme. Önce saatli şeyleri, sonra yaklaşan işleri söyle. Türkçe yaz.
        """, """
        Sum up the user's day in 2-3 short, warm, plain sentences. Use only the facts given: add nothing, no lists, \
        no greeting. Say timed things first, then what's due. Write in English.
        """)
    }

    /// What the brief is built from, most pressing first, each a short sentence.
    static func facts(monitor: Monitor, now: Date = Date()) -> [String] {
        var list: [String] = []
        let calendar = Calendar.current
        let agenda = CalendarAgenda.shared
        if Prefs.bool(Prefs.calendarEnabled), agenda.authorized {
            let today = agenda.upcoming.filter { !$0.allDay && calendar.isDateInToday($0.start) && $0.end > now }
            if let first = today.first {
                let time = first.start.formatted(date: .omitted, time: .shortened)
                list.append(today.count == 1 ? L("Bugün bir toplantın var: \(time)'te \(first.title).", "One meeting today: \(first.title) at \(time).")
                    : L("Bugün \(today.count) toplantın var; ilki \(time)'te: \(first.title).", "\(today.count) meetings today; the first at \(time): \(first.title)."))
            }
        }
        let todos = NoteStore.shared.dueTodos(now: now)
        if !todos.isEmpty {
            let names = todos.prefix(3).map(\.meta.title).joined(separator: ", ")
            let late = todos.filter { TodoDates.overdue($0.meta, now: now) && !TodoDates.isToday($0.meta, now: now) }.count
            list.append(L("Bugünkü yapılacakların (\(todos.count)): \(names)" + (late > 0 ? "; \(late) tanesi gecikmiş." : "."),
                          "To-dos for today (\(todos.count)): \(names)" + (late > 0 ? "; \(late) late." : ".")))
        }
        for notice in CompanyStore.shared.notices.prefix(2) {
            let company = CompanyStore.shared.company(notice.company)?.name ?? ""
            list.append(L("\(company): \(notice.title), \(CompanyDates.text(notice.due)).", "\(company): \(notice.title), \(CompanyDates.text(notice.due))."))
        }
        for notice in LifeStore.shared.notices(now: now).prefix(2) {
            list.append(notice.id.hasPrefix("budget:") ? "\(notice.title) (\(notice.detail))." : "\(notice.title): \(CompanyDates.text(notice.due)).")
        }
        let habits = HabitStore.shared
        if !habits.habits.isEmpty {
            let done = habits.doneToday()
            if done < habits.habits.count {
                let left = habits.habits.filter { !$0.done(on: habits.today) }.map(\.title).joined(separator: ", ")
                list.append(L("Alışkanlıklardan kalan: \(left).", "Habits still to do: \(left)."))
            }
        }
        let reading = ReadingStore.shared
        if let plan = reading.active.first, !reading.readToday, let book = plan.book {
            list.append(L("Bugünkü okuman: \(reading.label(book)).", "Today's reading: \(reading.label(book))."))
        }
        if let worst = monitor.advice.first(where: { $0.level >= .warning }) {
            list.append(L("Mac: \(worst.title).", "Mac: \(worst.title)."))
        }
        return list
    }
}

/// The brief on the overview: a line of sparkles, the sentences, and refresh.
struct KomutaBriefCard: View {
    let monitor: Monitor
    private let brief = KomutaBrief.shared

    var body: some View {
        if !brief.text.isEmpty {
            HStack(alignment: .top, spacing: Theme.Spacing.s) {
                Image(systemName: "sparkles").font(Theme.body).foregroundStyle(Theme.accent)
                    .frame(width: Theme.menuIcon)
                VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                    Text(verbatim: brief.text).font(Theme.body).foregroundStyle(Theme.text)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                    if brief.byModel || brief.writing {
                        HStack(spacing: Theme.Spacing.xs) {
                            if brief.writing { ProgressView().controlSize(.mini) }
                            Text(brief.writing ? L("Cihaz içi model yazıyor…", "The on-device model is writing…")
                                 : L("Cihaz içi model yazdı · bu Mac'ten çıkmadı", "Written by the on-device model · never left this Mac"))
                                .font(Theme.small).foregroundStyle(Theme.textMuted)
                        }
                    }
                }
                Spacer(minLength: 0)
                BarButton(symbol: "arrow.clockwise", help: L("Özeti yenile", "Refresh the brief")) { brief.refresh(monitor: monitor, force: true) }
            }
            .padding(Theme.Spacing.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.track, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).strokeBorder(Theme.hairline) }
        }
    }
}
