// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation
import Testing
@testable import Nabiz

/// The quote of the day: what ships, how a day's quote is chosen, and and that it stays one a day.
@Suite("Quote of the day")
struct DailyQuoteTests {
    @Test func everyLineParsesWithBothLanguagesAndASource() {
        let lines = QuoteLibrary.raw.split(separator: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        #expect(DailyQuote.all.count == lines.count, "a line with a typo in its source or a missing field would be dropped")
        for quote in DailyQuote.all {
            #expect(!quote.textTR.isEmpty && !quote.textEN.isEmpty && !quote.whoTR.isEmpty && !quote.whoEN.isEmpty)
            #expect(quote.textTR != quote.textEN || quote.textTR.count < 12, "\(quote.whoEN): not translated")
        }
    }

    @Test func everySourceHasEnoughToRotate() {
        for source in QuoteSource.allCases {
            #expect(DailyQuote.count(source) >= 12, "\(source) has too few quotes")
        }
    }

    @Test func quotesAreUnique() {
        let texts = DailyQuote.all.map(\.textEN)
        #expect(Set(texts).count == texts.count)
    }

    @Test func linksAreSecureAndOnlyOnScripture() {
        for quote in DailyQuote.all {
            if let link = quote.link { #expect(link.scheme == "https") }
            if quote.source == .world { #expect(quote.link == nil) }
        }
    }

    @Test func sameQuoteAllDayAndADifferentOneTomorrow() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Europe/Istanbul"))
        let morning = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 29, hour: 0, minute: 5)))
        let night = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 29, hour: 23, minute: 55)))
        let tomorrow = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 30, hour: 0, minute: 5)))
        let today = DailyQuote.dayNumber(morning, calendar: calendar)
        #expect(DailyQuote.dayNumber(night, calendar: calendar) == today)
        #expect(DailyQuote.dayNumber(tomorrow, calendar: calendar) == today + 1)
        #expect(DailyQuote.pick(day: today, sources: [.world]) != DailyQuote.pick(day: today + 1, sources: [.world]))
    }

    @Test func aSourceShowsEveryQuoteOnceBeforeRepeating() {
        let count = DailyQuote.count(.islam)
        let shown = (0..<count).compactMap { DailyQuote.pick(day: 5_000 + $0, sources: [.islam])?.id }
        #expect(Set(shown).count == count)
    }

    @Test func chosenSourcesTakeTurns() {
        let sources: [QuoteSource] = [.world, .buddhism, .taoism]
        let picked = (0..<9).compactMap { DailyQuote.pick(day: 9_000 + $0, sources: sources)?.source }
        #expect(Set(picked) == Set(sources))
        for index in 3..<picked.count { #expect(picked[index] == picked[index - 3]) }
    }

    @Test func onlyChosenSourcesAppear() {
        for day in 0..<200 {
            let source = DailyQuote.pick(day: day, sources: [.judaism, .sikhism])?.source
            #expect(source == .judaism || source == .sikhism)
        }
        #expect(DailyQuote.pick(day: 1, sources: []) == nil)
    }

    @Test func oneQuoteADayFromTheStoredSources() {
        let now = Date()
        #expect(DailyQuote.today("world", now: now) == DailyQuote.pick(day: DailyQuote.dayNumber(now), sources: [.world]))
        #expect(DailyQuote.today("", now: now) == nil)
    }

    @Test func storedSourcesDropUnknownNames() {
        #expect(DailyQuote.sources("world,islam,zoroastrianism,") == [.world, .islam])
        #expect(DailyQuote.sources("") == [])
    }

    @Test func religionsAreInAlphabeticalOrder() {
        let titles = QuoteSource.religions.map(\.title)
        #expect(titles == titles.sorted { $0.localizedStandardCompare($1) == .orderedAscending })
        #expect(!QuoteSource.religions.contains(.world))
    }
}
