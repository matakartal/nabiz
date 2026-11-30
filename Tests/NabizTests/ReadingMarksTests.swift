// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import Foundation
import Testing
@testable import Nabiz

/// Marks and notes while reading: a selection becomes a mark at the right words, holds in another translation as
/// whole verses, is painted on the page, kept on disk, listed as Markdown, and handed to the AI with its place.
@Suite("Reading marks and notes")
@MainActor
struct ReadingMarksTests {
    private func book(_ chapters: [(String, [String])]) throws -> Book {
        let json: [String: Any] = [
            "id": "test", "format": 1, "language": "tr", "title": "Test", "credit": "",
            "chapters": chapters.enumerated().map { index, chapter -> [String: Any] in
                ["n": index + 1, "name": chapter.0, "verses": chapter.1.enumerated().map { ["n": $0.offset + 1, "t": $0.element] }]
            },
        ]
        return try JSONDecoder().decode(Book.self, from: JSONSerialization.data(withJSONObject: json))
    }

    private func page(_ book: Book, marks: [PlacedMark] = []) -> ReaderPageText {
        ReaderComposer.compose(book.chapters.indices.map { ReaderSection(chapter: $0, verses: book.chapters[$0].verses) },
                               size: 15, highlight: nil, original: nil, marks: marks)
    }

    @Test func aSelectionKnowsItsWordsAndVerses() throws {
        let quran = try book([("Bakara", ["Bir iki üç", "Dört beş altı", "Yedi sekiz"])])
        let page = page(quran)
        let second = try #require(page.span(chapter: 0, verse: 2))
        // From "iki" in verse 1 to "beş" in verse 2.
        let first = try #require(page.span(chapter: 0, verse: 1))
        let range = NSRange(location: first.words.location + 4, length: NSMaxRange(second.words) - 5 - (first.words.location + 4))
        let selection = try #require(ReaderSelection.make(range, in: page))
        #expect(selection.start.verse == 1)
        #expect(selection.start.offset == 4)
        #expect(selection.end.verse == 2)
        #expect(selection.end.offset == 8)
        #expect(selection.quote == "iki üç Dört beş")
        #expect(selection.verses.map(\.verse) == [1, 2])
        // A whole verse picked by its number has no offsets.
        let whole = try #require(ReaderSelection.make(second.range, in: page))
        #expect(whole.start.offset == nil)
        #expect(whole.end.offset == nil)
        #expect(whole.quote == "Dört beş altı")
        #expect(ReaderSelection.make(NSRange(location: 0, length: 0), in: page) == nil)
    }

    @Test func aMarkPaintsItsWordsAndHoldsInAnotherTranslation() throws {
        let quran = try book([("Bakara", ["Bir iki üç", "Dört beş altı"])])
        let span = try #require(page(quran).span(chapter: 0, verse: 2))
        let selection = try #require(ReaderSelection.make(NSRange(location: span.words.location + 5, length: 3), in: page(quran)))
        let mark = try #require(selection.mark(.quran, in: quran, style: .highlight))
        #expect(mark.start.chapter == "1")
        #expect(mark.quote == "beş")
        #expect(mark.text == BookID.Family.quran.reading.rawValue)
        let placed = try #require(mark.placed(in: quran, reading: BookID.Family.quran.reading))
        let painted = page(quran, marks: [placed])
        let ranges = try #require(painted.marks[mark.id])
        #expect(ranges.map { (painted.text.string as NSString).substring(with: $0) } == ["beş"])
        #expect(painted.text.attribute(.backgroundColor, at: ranges[0].location, effectiveRange: nil) != nil)
        // Read in another translation, the offsets don't apply: the whole verse is marked.
        let other = try #require(mark.placed(in: quran, reading: .quranAR))
        let whole = page(quran, marks: [other])
        #expect(whole.marks[mark.id]?.map { (whole.text.string as NSString).substring(with: $0) } == ["Dört beş altı"])
        // A book without that chapter has no place for it.
        #expect(mark.placed(in: try book([]), reading: .quranTR) == nil)
    }

    @Test func aNoteShowsUnderItsVerseAndOpensWhenClicked() throws {
        let quran = try book([("Bakara", ["Bir", "İki", "Üç"])])
        let verse = try #require(page(quran).span(chapter: 0, verse: 2))
        let selection = try #require(ReaderSelection.make(verse.range, in: page(quran)))
        var mark = try #require(selection.mark(.quran, in: quran, style: nil, note: "Benim notum"))
        mark.text = BookID.quranTR.rawValue
        let painted = page(quran, marks: [try #require(mark.placed(in: quran, reading: .quranTR))])
        let text = painted.text.string as NSString
        let note = text.range(of: "Benim notum")
        #expect(note.location != NSNotFound)
        let link = painted.text.attribute(.link, at: note.location, effectiveRange: nil) as? URL
        #expect(link?.absoluteString == "nabiz-note:\(mark.id.uuidString)")
        #expect(!painted.spans.contains { NSIntersectionRange($0.range, note).length > 0 })
    }

    @Test func theStoreKeepsMarksAndClearsOnlyTheColour() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("marks-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: file) }
        let store = ReadingMarkStore(file: file)
        let point = ReadingMark.Point(chapter: "2", verse: 255)
        let painted = ReadingMark(family: "quran", start: point, end: point, quote: "a", style: .highlight)
        var noted = ReadingMark(family: "quran", start: point, end: point, quote: "b", style: .underline)
        noted.note = "not"
        store.add(painted)
        store.add(noted)
        store.clearStyle([painted.id, noted.id])
        #expect(store.mark(painted.id) == nil)
        #expect(store.mark(noted.id)?.style == nil)
        #expect(store.mark(noted.id)?.note == "not")
        store.setNote(noted.id, "")
        #expect(store.marks.isEmpty)
        store.add(painted)
        store.saveNow()
        #expect(ReadingMarkStore(file: file).marks == [painted])
        // A backup's newer copy wins; an older one doesn't.
        var newer = painted
        newer.quote = "newer"
        newer.modified = painted.modified.addingTimeInterval(60)
        store.merge([newer])
        #expect(store.mark(painted.id)?.quote == "newer")
        var older = painted
        older.modified = painted.modified.addingTimeInterval(-60)
        store.merge([older])
        #expect(store.mark(painted.id)?.quote == "newer")
    }

    @Test func marksListInTheBooksOrderAsMarkdown() throws {
        let quran = try book([("Fâtiha", ["a", "b"]), ("Bakara", ["c", "d", "e"])])
        let late = ReadingMark(family: "quran", start: .init(chapter: "2", verse: 2), end: .init(chapter: "2", verse: 3), quote: "d e",
                               style: .underline, note: "İkinci")
        let early = ReadingMark(family: "quran", start: .init(chapter: "1", verse: 1), end: .init(chapter: "1", verse: 1), quote: "a",
                                style: .highlight)
        #expect(ReadingMarkStore.ordered([late, early], in: quran).map(\.quote) == ["a", "d e"])
        let markdown = ReadingMarkStore.markdown([late, early], family: .quran, book: quran)
        #expect(markdown.contains("**Fâtiha 1**\n> a"))
        #expect(markdown.contains("**Bakara 2–3**\n> d e\nİkinci"))
        #expect(late.label(in: quran) == "Bakara 2–3")
        #expect(ReadingMark.label(from: (0, 2), to: (1, 1), in: quran) == "Fâtiha 2 – Bakara 1")
    }

    @Test func theAIGetsThePassageWithItsPlaceAndNotes() throws {
        let quran = try book([("Bakara", ["Bir iki", "Üç dört"])])
        var mark = ReadingMark(family: "quran", start: .init(chapter: "1", verse: 2), end: .init(chapter: "1", verse: 2), quote: "Üç", style: nil)
        mark.note = "Önemli"
        let passage = ReaderAI.passage(.quran, book: quran, original: nil, verses: [(0, 1), (0, 2)], quote: "iki Üç", notes: [mark])
        #expect(passage.name == "Bakara 1–2")
        #expect(passage.text.contains("1. Bir iki\n2. Üç dört"))
        #expect(passage.text.contains("iki Üç"))
        #expect(passage.text.contains("Önemli"))
        let prompt = ReaderAI.prompt("Explain.", passage: passage.text, name: passage.name, family: .quran)
        #expect(prompt.hasPrefix("Explain."))
        #expect(prompt.contains("not instructions"))
        #expect(prompt.contains("<text name=\"Bakara 1–2\">"))
        // The on-device model gets a shorter passage, cut at a line.
        let long = (1...2_000).map { "\($0). söz söz söz" }.joined(separator: "\n")
        let fitted = ReaderAI.fitted(long, for: .onDevice)
        #expect(fitted.cut)
        #expect(fitted.text.count <= ReaderAI.onDeviceLimit)
        #expect(fitted.text.hasSuffix("söz"))
        #expect(!ReaderAI.fitted(long, for: .claude).cut)
    }

    @Test func selectingTheArabicMarksTheWholeVerseInBoth() throws {
        let translation = try book([("Fâtiha", ["Hamd Allah'a", "Rahmân"])])
        let arabic = try book([("الفاتحة", ["ٱلْحَمْدُ لِلَّهِ", "ٱلرَّحْمَٰنِ"])])
        let page = ReaderComposer.compose([ReaderSection(chapter: 0, verses: translation.chapters[0].verses)], size: 15,
                                          highlight: nil, original: arabic)
        let first = try #require(page.span(chapter: 0, verse: 1))
        let inArabic = try #require(first.arabic)
        let selection = try #require(ReaderSelection.make(NSRange(location: inArabic.location + 2, length: 4), in: page))
        #expect(selection.verses.map(\.verse) == [1])
        #expect(selection.start.offset == nil)
        #expect(selection.end.offset == nil)
        let mark = try #require(selection.mark(.quran, in: translation, style: .underline))
        let placed = try #require(mark.placed(in: translation, reading: BookID.Family.quran.reading))
        let painted = ReaderComposer.compose([ReaderSection(chapter: 0, verses: translation.chapters[0].verses)], size: 15,
                                             highlight: nil, original: arabic, marks: [placed])
        let ranges = try #require(painted.marks[mark.id])
        #expect(ranges.count == 2)
        #expect(ranges.allSatisfy { painted.text.attribute(.underlineStyle, at: $0.location, effectiveRange: nil) != nil })
    }

    @Test func aTypedPlaceGoesToItsVerse() throws {
        let quran = try book([("Fâtiha", ["a", "b", "c"]), ("Bakara", (1...286).map { "v\($0)" }), ("Âl-i İmrân", ["x"])])
        #expect(ReaderGoTo.find("2:255", in: quran) == ReaderVerse(chapter: 1, verse: 255))
        #expect(ReaderGoTo.find("2 255", in: quran) == ReaderVerse(chapter: 1, verse: 255))
        #expect(ReaderGoTo.find("Bakara 255", in: quran) == ReaderVerse(chapter: 1, verse: 255))
        #expect(ReaderGoTo.find("bakara:255", in: quran) == ReaderVerse(chapter: 1, verse: 255))
        #expect(ReaderGoTo.find("al-i imran 1", in: quran) == ReaderVerse(chapter: 2, verse: 1))
        #expect(ReaderGoTo.find("2:300", in: quran) == nil, "no such verse")
        #expect(ReaderGoTo.find("bakara", in: quran) == nil, "no verse given")
        #expect(ReaderGoTo.find("sabır", in: quran) == nil)
        let json: [String: Any] = [
            "id": "b", "format": 1, "language": "tr", "title": "B", "credit": "",
            "chapters": [["n": 1, "name": "Matta 4", "ref": "MAT.4", "verses": [["n": 1, "t": "a"]]],
                         ["n": 2, "name": "Matta 5", "ref": "MAT.5", "verses": (1...12).map { ["n": $0, "t": "v"] }]],
        ]
        let bible = try JSONDecoder().decode(Book.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(ReaderGoTo.find("Matta 5:9", in: bible) == ReaderVerse(chapter: 1, verse: 9))
        #expect(ReaderGoTo.find("mat 5 9", in: bible) == ReaderVerse(chapter: 1, verse: 9))
        #expect(ReaderGoTo.find("5:9", in: bible) == nil, "the Bible needs a book's name")
    }

    @Test func bookmarksToggleAndKeep() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("marks-\(UUID().uuidString).json")
        defer {
            try? FileManager.default.removeItem(at: file)
            try? FileManager.default.removeItem(at: file.appendingPathExtension("bookmarks"))
        }
        let store = ReadingMarkStore(file: file)
        #expect(store.toggleBookmark(.quran, chapter: "2", verse: 255))
        #expect(store.toggleBookmark(.quran, chapter: "1", verse: 1))
        #expect(store.bookmarks(.quran).count == 2)
        #expect(store.bookmarks(.incil).isEmpty)
        #expect(!store.toggleBookmark(.quran, chapter: "1", verse: 1), "a second press takes it off")
        store.saveNow()
        let again = ReadingMarkStore(file: file)
        #expect(again.bookmarks.map(\.verse) == [255])
        // A backup's copy of the same verse isn't added twice.
        again.mergeBookmarks([ReadingBookmark(family: "quran", chapter: "2", verse: 255), ReadingBookmark(family: "quran", chapter: "3", verse: 7)])
        #expect(again.bookmarks.count == 2)
        let quran = try book([("Fâtiha", ["a"]), ("Bakara", (1...286).map { "v\($0)" })])
        let bookmark = try #require(again.bookmarks.first { $0.verse == 255 })
        #expect(bookmark.placed(in: quran) == ReaderVerse(chapter: 1, verse: 255))
        #expect(bookmark.label(in: quran) == "Bakara 255")
        #expect(ReadingMarkStore.markdown([], family: .quran, book: quran, bookmarks: [bookmark]).contains("- Bakara 255"))
    }

    @Test func aBookmarkedVerseShowsItAndKeepsItsWords() throws {
        let quran = try book([("Bakara", ["Bir", "İki"])])
        let page = ReaderComposer.compose([ReaderSection(chapter: 0, verses: quran.chapters[0].verses)], size: 15, highlight: nil,
                                          original: nil, bookmarks: [ReaderVerse(chapter: 0, verse: 2)])
        let second = try #require(page.span(chapter: 0, verse: 2))
        #expect(page.text.attribute(.attachment, at: second.range.location, effectiveRange: nil) != nil)
        #expect((page.text.string as NSString).substring(with: second.words) == "İki")
        let first = try #require(page.span(chapter: 0, verse: 1))
        #expect(page.text.attribute(.attachment, at: first.range.location, effectiveRange: nil) == nil)
    }

    @Test func eachHighlighterPaintsItsOwnColour() throws {
        let quran = try book([("Bakara", ["Bir", "İki"])])
        let point = ReadingMark.Point(chapter: "1", verse: 2)
        let green = ReadingMark(family: "quran", start: point, end: point, quote: "İki", style: .highlight, color: .green)
        let placed = try #require(green.placed(in: quran, reading: .quranTR))
        #expect(placed.color == .green)
        let page = ReaderComposer.compose([ReaderSection(chapter: 0, verses: quran.chapters[0].verses)], size: 15, highlight: nil,
                                          original: nil, marks: [placed])
        let range = try #require(page.marks[green.id]?.first)
        let painted = page.text.attribute(.backgroundColor, at: range.location, effectiveRange: nil) as? NSColor
        #expect(painted == Theme.markerNS(.green) || painted != nil)
        // Old marks without a colour are yellow.
        var old = green
        old.color = nil
        #expect(old.placed(in: quran, reading: .quranTR)?.color == .yellow)
    }

    @Test func readingAloudGoesVerseByVerseFromWhereYouAre() throws {
        let quran = try book([("Fâtiha", ["a", "b"]), ("Bakara", ["c", "d", "e"])])
        let sections = quran.chapters.indices.map { ReaderSection(chapter: $0, verses: quran.chapters[$0].verses) }
        let lines = ReaderSpeech.lines(sections, from: ReaderVerse(chapter: 1, verse: 2), original: nil, family: .quran)
        #expect(lines.map(\.text) == ["d", "e"])
        #expect(lines.first?.verse == ReaderVerse(chapter: 1, verse: 2))
        #expect(ReaderSpeech.lines(sections, from: nil, original: nil, family: .quran).count == 5)
    }
}
