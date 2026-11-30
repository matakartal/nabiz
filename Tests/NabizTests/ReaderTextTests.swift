// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import Foundation
import Testing
@testable import Nabiz

/// The reading window's text: every verse found where it is written, its number selecting it, the Arabic and the
/// footnotes around it; and where you left off, kept by chapter and verse.
@Suite("Reading window text and place")
@MainActor
struct ReaderTextTests {
    private func book(_ chapters: [(String, [String])], bible: Bool = false, codes: [String]? = nil,
                      footnote: (chapter: Int, verse: Int, text: String)? = nil) throws -> Book {
        let json: [String: Any] = [
            "id": "test", "format": 1, "language": "tr", "title": "Test", "credit": "",
            "chapters": chapters.enumerated().map { index, chapter -> [String: Any] in
                var item: [String: Any] = [
                    "n": index + 1, "name": chapter.0,
                    "verses": chapter.1.enumerated().map { offset, text -> [String: Any] in
                        var verse: [String: Any] = ["n": offset + 1, "t": text]
                        if let footnote, footnote.chapter == index, footnote.verse == offset + 1 { verse["f"] = footnote.text }
                        return verse
                    },
                ]
                if bible { item["ref"] = codes?[index] ?? "MAT.\(index + 1)" }
                return item
            },
        ]
        return try JSONDecoder().decode(Book.self, from: JSONSerialization.data(withJSONObject: json))
    }

    private func long(_ count: Int) -> [String] {
        (1...count).map { "Ayet \($0) " + String(repeating: "söz ", count: 30) }
    }

    /// A defaults suite of its own, emptied right away so nothing stays behind on the Mac.
    private func defaults() throws -> UserDefaults {
        let name = "nabiz-reader-test-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func everyVerseIsFoundWhereItIsWritten() throws {
        let book = try book([("Fâtiha", ["Hamd  Allah'a", "Rahmân", "Rahîm"]), ("Bakara", long(20))])
        let sections = [
            ReaderSection(chapter: 0, title: "Fâtiha", detail: "1. sure", verses: book.chapters[0].verses),
            ReaderSection(chapter: 1, title: "Bakara", detail: nil, verses: book.chapters[1].verses),
        ]
        let page = ReaderComposer.compose(sections, size: 15, highlight: nil, original: nil)
        let text = page.text.string as NSString
        #expect(page.spans.count == 23)
        for span in page.spans {
            let verse = try #require(book.chapters[span.chapter].verses.first { $0.n == span.verse })
            #expect(text.substring(with: span.words) == ReaderComposer.words(verse))
            // The number stays with its first word on the same line.
            #expect(text.substring(with: span.range) == "\(verse.n)\u{202F}" + ReaderComposer.words(verse))
            #expect(page.span(at: span.words.location) == span)
            #expect(page.span(at: span.range.location) == span)
        }
        #expect(text.substring(with: page.spans[0].words) == "Hamd Allah'a")
        // In order and apart.
        for (earlier, later) in zip(page.spans, page.spans.dropFirst()) {
            #expect(NSMaxRange(earlier.range) <= later.range.location)
        }
        // A heading stands for the verse under it.
        #expect(page.span(at: 0) == page.spans[0])
        let bakara = text.range(of: "Bakara")
        #expect(page.span(at: bakara.location)?.chapter == 1)
        #expect(page.span(at: bakara.location)?.verse == 1)
        #expect(page.span(chapter: 1, verse: 7)?.verse == 7)
    }

    @Test func aVerseNumberSelectsItsVerse() throws {
        let book = try book([("Fâtiha", ["Bir", "İki", "Üç"])])
        let page = ReaderComposer.compose([ReaderSection(chapter: 0, verses: book.chapters[0].verses)], size: 15, highlight: nil, original: nil)
        let third = try #require(page.span(chapter: 0, verse: 3))
        let link = page.text.attribute(.link, at: third.range.location, effectiveRange: nil) as? URL
        #expect(link?.absoluteString == "nabiz-verse:0/3")
        // The words themselves aren't a link, so they can be selected.
        #expect(page.text.attribute(.link, at: third.words.location, effectiveRange: nil) == nil)
    }

    @Test func aQuotesVersesAreTinted() throws {
        let book = try book([("Bakara", ["Bir", "İki", "Üç", "Dört"])])
        let page = ReaderComposer.compose([ReaderSection(chapter: 0, verses: book.chapters[0].verses)], size: 15,
                                          highlight: ReaderHighlight(chapter: 0, verses: 2...3), original: nil)
        let tinted = page.spans.map { page.text.attribute(.backgroundColor, at: $0.words.location, effectiveRange: nil) != nil }
        #expect(tinted == [false, true, true, false])
    }

    @Test func withTheArabicAVerseStartsAtItsArabic() throws {
        let translation = try book([("Fâtiha", ["Hamd", "Rahmân"])])
        let arabic = try book([("الفاتحة", ["ٱلْحَمْدُ", "ٱلرَّحْمَٰنِ"])])
        let page = ReaderComposer.compose([ReaderSection(chapter: 0, verses: translation.chapters[0].verses)], size: 15,
                                          highlight: nil, original: arabic)
        let text = page.text.string as NSString
        #expect(page.spans.count == 2)
        for span in page.spans {
            #expect(text.substring(with: span.range).hasPrefix(arabic.chapters[0].verses[span.verse - 1].t))
            #expect(text.substring(with: span.words) == translation.chapters[0].verses[span.verse - 1].t)
        }
        #expect(text.contains(ReaderComposer.arabicNumber(2)))
    }

    @Test func aFootnoteBelongsToNoVerse() throws {
        let book = try book([("Bakara", ["Bir", "İki", "Üç", "Dört", "Beş", "Altı", "Yedi"])], footnote: (0, 2, "Bir not"))
        let page = ReaderComposer.compose([ReaderSection(chapter: 0, verses: book.chapters[0].verses)], size: 15, highlight: nil, original: nil)
        let text = page.text.string as NSString
        let note = text.range(of: "2. Bir not")
        #expect(note.location != NSNotFound)
        #expect(!page.spans.contains { NSIntersectionRange($0.range, note).length > 0 })
        // Six verses make a paragraph, so the note comes after the sixth and points on to the seventh.
        #expect(page.span(at: note.location)?.verse == 7)
    }

    @Test func theTopLineStandsForTheVerseStartingOnIt() {
        let spans = [
            ReaderVerseSpan(chapter: 0, verse: 1, range: NSRange(location: 10, length: 10), words: NSRange(location: 12, length: 8)),
            ReaderVerseSpan(chapter: 0, verse: 2, range: NSRange(location: 22, length: 40), words: NSRange(location: 24, length: 38)),
            ReaderVerseSpan(chapter: 0, verse: 3, range: NSRange(location: 64, length: 10), words: NSRange(location: 66, length: 8)),
        ]
        // A line with the end of verse 1 and the start of verse 2 stands for verse 2: going to verse 2 brings this
        // line to the top, so it reads as verse 2 again.
        #expect(ReaderPageText.top(of: NSRange(location: 15, length: 15), in: spans)?.verse == 2)
        // The middle of a long verse.
        #expect(ReaderPageText.top(of: NSRange(location: 30, length: 20), in: spans)?.verse == 2)
        // A heading above everything: the first verse.
        #expect(ReaderPageText.top(of: NSRange(location: 0, length: 8), in: spans)?.verse == 1)
        // A footnote between verses: the next one.
        #expect(ReaderPageText.top(of: NSRange(location: 62, length: 1), in: spans)?.verse == 3)
        // Past the end: the last one.
        #expect(ReaderPageText.top(of: NSRange(location: 80, length: 5), in: spans)?.verse == 3)
        #expect(ReaderPageText.top(of: NSRange(location: 0, length: 5), in: []) == nil)
    }

    @Test func aPlaceIsKeptByTheChapterNotItsPlaceInTheList() throws {
        let defaults = try defaults()
        let english = try book([("Genesis 1", ["a"]), ("Matthew 5", long(12))], bible: true, codes: ["GEN.1", "MAT.5"])
        ReaderPlace.remember(.incil, chapter: 1, verse: 9, in: english, defaults: defaults)
        // Another translation with the chapters in another order still finds Matthew 5.
        let turkish = try book([("Matta 5", long(12)), ("Yaratılış 1", ["a"])], bible: true, codes: ["MAT.5", "GEN.1"])
        let place = try #require(ReaderPlace.place(.incil, in: turkish, defaults: defaults))
        #expect(place.chapter == 0)
        #expect(place.verse == 9)
        // A chapter this book doesn't have is no place.
        let other = try book([("Markos 1", ["a"])], bible: true, codes: ["MRK.1"])
        #expect(ReaderPlace.place(.incil, in: other, defaults: defaults) == nil)
        // Each book keeps its own.
        #expect(ReaderPlace.place(.quran, in: turkish, defaults: defaults) == nil)
    }

    @Test func theOldChapterIsReadUntilAPlaceIsSaved() throws {
        let defaults = try defaults()
        defaults.set("incil:0,quran:1,tevrat:0", forKey: Prefs.readerLastChapter)
        let quran = try book([("Fâtiha", ["a", "b"]), ("Bakara", ["c", "d"])])
        let old = try #require(ReaderPlace.place(.quran, in: quran, defaults: defaults))
        #expect(old.chapter == 1)
        #expect(old.verse == 1)
        ReaderPlace.remember(.quran, chapter: 0, verse: 2, in: quran, defaults: defaults)
        let new = try #require(ReaderPlace.place(.quran, in: quran, defaults: defaults))
        #expect(new.chapter == 0)
        #expect(new.verse == 2)
        // An index the book doesn't have is ignored.
        defaults.set("tevrat:99", forKey: Prefs.readerLastChapter)
        #expect(ReaderPlace.place(.tevrat, in: quran, defaults: defaults) == nil)
    }

    @Test func todaysPlaceLastsUntilThatDayIsRead() throws {
        let defaults = try defaults()
        let quran = try book([("Fâtiha", ["a", "b"]), ("Bakara", long(30))])
        ReaderPlace.rememberToday(.quran, day: 3, chapter: 1, verse: 17, in: quran, defaults: defaults)
        let place = try #require(ReaderPlace.today(.quran, day: 3, in: quran, defaults: defaults))
        #expect(place.chapter == 1)
        #expect(place.verse == 17)
        // Once day 3 is read, the plan is on day 4 and the old place no longer applies.
        #expect(ReaderPlace.today(.quran, day: 4, in: quran, defaults: defaults) == nil)
        // It doesn't touch where you are in the book.
        #expect(ReaderPlace.place(.quran, in: quran, defaults: defaults) == nil)
    }
}
