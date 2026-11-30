// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation
import Testing
@testable import Nabiz

/// The overview's brief: plain sentences, time said aloud, and the right Turkish ending after a clock time.
@MainActor
@Suite("Komuta brief", .serialized)
struct KomutaBriefTests {
    init() {
        Prefs.registerDefaults()
        UserDefaults.standard.set("en", forKey: Prefs.language)
    }

    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Istanbul") ?? .current
        return calendar
    }()

    /// `days` after Monday 30 November 2026, at `hour:minute`.
    private func date(_ days: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        let monday = calendar.date(from: DateComponents(year: 2026, month: 11, day: 30)) ?? Date()
        let day = calendar.date(byAdding: .day, value: days, to: monday) ?? monday
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day
    }

    @Test func turkishEndingFollowsTheLastNumberSaidAloud() {
        let expected = [0: "da", 1: "de", 2: "de", 3: "te", 4: "te", 5: "te", 6: "da", 7: "de", 8: "de", 9: "da",
                        10: "da", 12: "de", 14: "te", 16: "da", 20: "de", 23: "te", 30: "da", 40: "ta", 45: "te", 50: "de"]
        for (number, ending) in expected {
            #expect(KomutaBrief.locative(spoken: number) == ending, "\(number)")
        }
        #expect(KomutaBrief.locative(date(0, 14), calendar: calendar) == "te")
        #expect(KomutaBrief.locative(date(0, 12), calendar: calendar) == "de")
        #expect(KomutaBrief.locative(date(0, 9, 30), calendar: calendar) == "da")
        #expect(KomutaBrief.locative(date(0, 9, 45), calendar: calendar) == "te")
        #expect(KomutaBrief.locative(date(0, 0), calendar: calendar) == "da")
    }

    @Test func timeIsSaidAsAPersonWould() {
        let night = date(0, 23, 50)
        #expect(KomutaBrief.when(night.addingTimeInterval(1800), now: night, calendar: calendar) == "within the hour")
        #expect(KomutaBrief.when(night.addingTimeInterval(3 * 3600 + 60), now: night, calendar: calendar) == "in 3 hours")
        // 1 day 10 hours from Monday 23:50 is Wednesday 09:50.
        #expect(KomutaBrief.when(night.addingTimeInterval(34 * 3600), now: night, calendar: calendar) == "Wednesday morning")
        #expect(KomutaBrief.when(date(1, 19), now: date(0, 10), calendar: calendar) == "tomorrow evening")
        #expect(KomutaBrief.when(date(0, 15), now: date(0, 8), calendar: calendar) == "this afternoon")
        // The small hours belong to the night before.
        #expect(KomutaBrief.when(date(1, 2), now: date(0, 20), calendar: calendar) == "tonight")
        #expect(KomutaBrief.when(date(2, 2), now: date(1, 1), calendar: calendar) == "tomorrow night")
        #expect(KomutaBrief.when(date(0, 10).addingTimeInterval(8 * 86_400), now: date(0, 10), calendar: calendar) == "in 8 days")
    }

    @Test func sentencesInEnglish() {
        #expect(KomutaBrief.life(habitsLeft: ["Sport"], readingLeft: true) == "Still to do today: Sport and your reading.")
        #expect(KomutaBrief.life(habitsLeft: [], readingLeft: true) == "Still to do today: your reading.")
        #expect(KomutaBrief.life(habitsLeft: [], readingLeft: false) == nil)
        #expect(KomutaBrief.todos(count: 1, late: 0, first: "Pay rent") == "One to-do today: Pay rent.")
        #expect(KomutaBrief.todos(count: 1, late: 1, first: "Pay rent") == "One late to-do: Pay rent.")
        #expect(KomutaBrief.todos(count: 3, late: 1, first: "Pay rent") == "3 to-dos today, 1 late.")
        #expect(KomutaBrief.todos(count: 2, late: 2, first: "Pay rent") == "2 to-dos today, all late.")
        #expect(KomutaBrief.company(name: "Acme", title: "VAT return", due: "tomorrow") == "Acme: VAT return, tomorrow.")
        #expect(KomutaBrief.company(name: nil, title: "VAT return", due: "tomorrow") == "VAT return: tomorrow.")
        let meeting = KomutaBrief.meeting(title: "Design review", start: date(0, 14), now: date(0, 10), more: 2)
        #expect(meeting.hasPrefix("Design review at ") && meeting.hasSuffix(", then 2 more."))
        #expect(KomutaBrief.meeting(title: "Design review", start: date(0, 9), now: date(0, 10), more: 0) == "On now: Design review.")
        #expect(KomutaBrief.calm(habitsDone: false, readingDone: false) == "Nothing is waiting for you today.")
    }

    @Test func sentencesInTurkish() {
        UserDefaults.standard.set("tr", forKey: Prefs.language)
        defer { UserDefaults.standard.set("en", forKey: Prefs.language) }
        #expect(KomutaBrief.life(habitsLeft: ["Spor"], readingLeft: true) == "Bugün Spor ve okuman kaldı.")
        #expect(KomutaBrief.life(habitsLeft: ["Spor", "Namaz"], readingLeft: false) == "Bugün Spor ve Namaz kaldı.")
        #expect(KomutaBrief.todos(count: 3, late: 1, first: "Faturayı öde") == "Bugün 3 işin var, 1 tanesi gecikmiş.")
        #expect(KomutaBrief.todos(count: 1, late: 0, first: "Faturayı öde") == "Bugün bir işin var: Faturayı öde.")
        #expect(KomutaBrief.company(name: "Finqt Veri", title: "KDV beyannamesi", due: "yarın") == "Finqt Veri için KDV beyannamesi: yarın.")
        #expect(KomutaBrief.meeting(title: "Tasarım incelemesi", start: date(0, 14), now: date(0, 10), more: 2)
            .hasSuffix("'te Tasarım incelemesi var, ardından 2 etkinlik daha."))
        let night = date(0, 23, 50)
        #expect(KomutaBrief.aiBurn(provider: "Claude", runsOut: night.addingTimeInterval(34 * 3600), now: night, calendar: calendar)
            == "Claude kullanımın hızlı gidiyor; bu hızla Çarşamba sabahı, sıfırlanmadan önce biter.")
        #expect(KomutaBrief.when(date(1, 19), now: date(0, 10), calendar: calendar) == "yarın akşam")
        #expect(KomutaBrief.calm(habitsDone: true, readingDone: true)
            == "Bugünkü alışkanlıkların ve okuman tamam; seni bekleyen başka bir şey yok.")
    }

    @Test func onlyTheMacItselfCountsAsTheMac() {
        #expect(AdviceKind.disk.isAboutMac)
        #expect(AdviceKind.memory.isAboutMac)
        #expect(!AdviceKind.aiBurn.isAboutMac)
        #expect(!AdviceKind.unpushed.isAboutMac)
        #expect(!AdviceKind.devCleanup.isAboutMac)
    }
}
