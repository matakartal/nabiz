// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation
import Testing
@testable import Nabiz

/// Books and the reading plan: splitting a book into days, naming a day's reading, reading a downloaded file,
/// refusing a changed one, and when the reminder comes.
@Suite("Reading plan")
struct ReadingPlanTests {
    private func book(_ chapters: [(String, [String])], bible: Bool = false) throws -> Book {
        let json: [String: Any] = [
            "id": "test", "format": 1, "language": "tr", "title": "Test", "credit": "",
            "chapters": chapters.enumerated().map { index, chapter -> [String: Any] in
                var item: [String: Any] = ["n": index + 1, "name": chapter.0,
                                           "verses": chapter.1.enumerated().map { ["n": $0.offset + 1, "t": $0.element] }]
                if bible { item["ref"] = "MAT.\(index + 1)" }
                return item
            },
        ]
        return try JSONDecoder().decode(Book.self, from: JSONSerialization.data(withJSONObject: json))
    }

    @Test func everyVerseIsReadOnceInOrder() {
        let weights = [[50, 10, 10], [5, 5, 5, 5, 5, 5], [200], [1, 1]]
        for days in [1, 2, 3, 5, 12, 400] {
            let portions = ReadingSplit.portions(weights, days: days)
            #expect(portions.count == min(days, 12))
            var expected = ReadingPosition(chapter: 0, verse: 0)
            for portion in portions {
                #expect(portion.start == expected)
                // The next portion starts right after this one ends.
                let next = portion.end.verse + 1 < weights[portion.end.chapter].count
                    ? ReadingPosition(chapter: portion.end.chapter, verse: portion.end.verse + 1)
                    : ReadingPosition(chapter: portion.end.chapter + 1, verse: 0)
                expected = next
            }
            #expect(portions.last?.end == ReadingPosition(chapter: 3, verse: 1))
        }
    }

    @Test func daysGetAboutTheSameAmount() {
        let weights = [Array(repeating: 100, count: 300)]
        let portions = ReadingSplit.portions(weights, days: 30)
        let sizes = portions.map { $0.end.verse - $0.start.verse + 1 }
        #expect(sizes.allSatisfy { $0 == 10 })
    }

    @Test func labelsNameTheChaptersAndVerses() throws {
        let quran = try book([("Fâtiha", ["a", "b", "c"]), ("Bakara", ["a", "b", "c", "d"])])
        #expect(ReadingPortion(start: .init(chapter: 0, verse: 0), end: .init(chapter: 0, verse: 2)).label(in: quran) == "Fâtiha")
        #expect(ReadingPortion(start: .init(chapter: 1, verse: 1), end: .init(chapter: 1, verse: 2)).label(in: quran) == "Bakara 2–3")
        #expect(ReadingPortion(start: .init(chapter: 0, verse: 1), end: .init(chapter: 1, verse: 1)).label(in: quran) == "Fâtiha 2 – Bakara 2")
        #expect(ReadingPortion(start: .init(chapter: 0, verse: 0), end: .init(chapter: 1, verse: 3)).label(in: quran) == "Fâtiha – Bakara")
        let bible = try book([("Matta 5", ["a", "b", "c"])], bible: true)
        #expect(ReadingPortion(start: .init(chapter: 0, verse: 0), end: .init(chapter: 0, verse: 1)).label(in: bible) == "Matta 5:1–2")
    }

    @Test func aPortionListsItsVerses() throws {
        let quran = try book([("A", ["1", "2", "3"]), ("B", ["4", "5"])])
        let verses = ReadingPortion(start: .init(chapter: 0, verse: 2), end: .init(chapter: 1, verse: 0)).verses(in: quran)
        #expect(verses.map(\.verse.t) == ["3", "4"])
        #expect(verses.map(\.chapter) == [0, 1])
    }

    @Test func referencesFindTheirChapter() throws {
        let quran = try book([("Fâtiha", ["a"]), ("Bakara", ["a", "b"])])
        let ref = try #require(BookRef("quran:2:1-2"))
        #expect(ref.verses == 1...2)
        #expect(quran.chapterIndex(ref) == 1)
        let bible = try book([("Matta 1", ["a"]), ("Matta 2", ["a"])], bible: true)
        #expect(bible.chapterIndex(try #require(BookRef("bible:MAT.2:1"))) == 1)
        #expect(BookRef("quran:2") == nil)
        #expect(BookRef("bible:5:9") == nil)
        #expect(BookRef("talmud:1:1") == nil)
        #expect(BookRef("quran:2:5-3") == nil)
    }

    @MainActor
    @Test func aSinglePlanFromBeforeBecomesOneOfSeveral() throws {
        let defaults = UserDefaults.standard
        let savedOne = defaults.data(forKey: Prefs.readingPlan), savedMany = defaults.data(forKey: Prefs.readingPlans)
        defer {
            defaults.set(savedOne, forKey: Prefs.readingPlan)
            defaults.set(savedMany, forKey: Prefs.readingPlans)
        }
        defaults.removeObject(forKey: Prefs.readingPlans)
        let old = ReadingPlan(family: "incil", days: 90, done: 4, started: Date(), lastRead: nil)
        defaults.set(try JSONEncoder().encode(old), forKey: Prefs.readingPlan)
        let store = ReadingStore()
        #expect(store.plans == [old])
        #expect(store.plan(.incil)?.done == 4)
        #expect(store.plan(.quran) == nil)
        #expect(store.progress(.incil) == L("Gün 5/90", "Day 5 of 90"))

        // Several at once, always in the books' order; a plan from a book that no longer exists is dropped.
        let many = [ReadingPlan(family: "incil", days: 30, done: 0, started: Date(), lastRead: nil),
                    ReadingPlan(family: "bible", days: 30, done: 0, started: Date(), lastRead: nil),
                    ReadingPlan(family: "quran", days: 30, done: 30, started: Date(), lastRead: Date())]
        defaults.set(try JSONEncoder().encode(many), forKey: Prefs.readingPlans)
        let both = ReadingStore()
        #expect(both.plans.map(\.family) == ["quran", "incil"])
        #expect(both.active.map(\.family) == ["incil"])
        #expect(both.plan?.family == "incil")
        #expect(!both.readToday)
    }

    @Test func searchFindsVersesWithEveryWordIgnoringAccents() throws {
        let quran = try book([("Bakara", ["Sabır ve namazla yardım dileyin.", "Allah sabredenlerle beraberdir.", "Başka bir ayet."]),
                              ("Âl-i İmrân", ["Sabrederseniz ve sakınırsanız."])])
        #expect(quran.search("sabir").map(\.verse) == [1])
        #expect(quran.search("SABR").map { "\($0.chapter):\($0.verse)" } == ["0:2", "1:1"])
        #expect(quran.search("sabır yardım").count == 1)
        #expect(quran.search("a").isEmpty, "one letter finds nothing")
        #expect(quran.search("ayet", limit: 1).count == 1)
    }

    @Test func eachBookRemembersItsChapter() throws {
        let name = "nabiz-place-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let quran = try book((1...20).map { ("Sure \($0)", ["a", "b"]) })
        #expect(ReaderPlace.place(.incil, in: quran, defaults: defaults) == nil)
        ReaderPlace.remember(.incil, chapter: 4, verse: 1, in: quran, defaults: defaults)
        ReaderPlace.remember(.quran, chapter: 17, verse: 2, in: quran, defaults: defaults)
        #expect(ReaderPlace.place(.incil, in: quran, defaults: defaults)?.chapter == 4)
        #expect(ReaderPlace.place(.quran, in: quran, defaults: defaults)?.chapter == 17)
        #expect(ReaderPlace.place(.tevrat, in: quran, defaults: defaults) == nil)
    }

    @Test func theBibleReadsAsTevratAndIncil() throws {
        #expect(BookID.Family.bible("GEN") == .tevrat)
        #expect(BookID.Family.bible("PSA") == .tevrat)
        #expect(BookID.Family.bible("MAL") == .tevrat)
        #expect(BookID.Family.bible("MAT") == .incil)
        #expect(BookID.Family.bible("REV") == .incil)
        #expect(BookID.Family.oldTestament.count == 39)
        #expect(try #require(BookRef("bible:PRO.15:1")).family == .tevrat)
        #expect(try #require(BookRef("bible:MAT.5:9")).family == .incil)
        let json = #"{"id":"b","format":1,"language":"tr","title":"T","credit":"","chapters":[{"n":1,"name":"Yaratılış 1","ref":"GEN.1","verses":[{"n":1,"t":"a"}]},{"n":2,"name":"Matta 1","ref":"MAT.1","verses":[{"n":1,"t":"b"}]}]}"#
        let bible = try JSONDecoder().decode(Book.self, from: Data(json.utf8))
        #expect(bible.only(.tevrat).chapters.map(\.name) == ["Yaratılış 1"])
        #expect(bible.only(.incil).chapters.map(\.name) == ["Matta 1"])
        #expect(BookID.Family.tevrat.reading == BookID.Family.incil.reading)
    }

    @Test func scriptureQuotesPointIntoTheBooks() {
        let refs = DailyQuote.all.compactMap(\.ref)
        #expect(refs.count >= 50)
        #expect(DailyQuote.all.filter { $0.source == .world }.allSatisfy { $0.ref == nil })
    }

    @Test func aDownloadedFileOpensOnlyIfItIsTheExpectedOne() throws {
        let json = #"{"id":"x","format":1,"language":"tr","title":"T","credit":"","chapters":[{"n":1,"name":"A","verses":[{"n":1,"t":"Söz"}]}]}"#
        let packed = try (Data(json.utf8) as NSData).compressed(using: .zlib) as Data
        let decoded = try #require(Book.decode(packed))
        #expect(decoded.chapters.first?.verses.first?.t == "Söz")
        #expect(Book.decode(Data("not a book".utf8)) == nil)
        let sha = "0000000000000000000000000000000000000000000000000000000000000000"
        #expect(!BookCheck.matches(packed, size: packed.count, sha256: sha))
        #expect(!BookCheck.matches(packed, size: packed.count + 1, sha256: sha))
    }

    @Test func everyBookHasAFingerprintAndAnHTTPSAddress() {
        for id in BookID.allCases {
            #expect(id.sha256.count == 64)
            #expect(id.size > 100_000)
            #expect(id.url?.scheme == "https")
            #expect(id.url?.host() == "github.com")
        }
    }

    @Test func theReminderComesOnDaysNotYetRead() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Europe/Istanbul"))
        let morning = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 29, hour: 9)))
        let evening = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 29, hour: 22)))
        let todayAt20 = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 29, hour: 20)))
        let tomorrowAt20 = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 30, hour: 20)))
        #expect(ReadingStore.nextReminder(hour: 20, readToday: false, now: morning, calendar: calendar) == todayAt20)
        #expect(ReadingStore.nextReminder(hour: 20, readToday: true, now: morning, calendar: calendar) == tomorrowAt20)
        #expect(ReadingStore.nextReminder(hour: 20, readToday: false, now: evening, calendar: calendar) == tomorrowAt20)
    }
}
