// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation
import Observation

/// The highlighter's colours.
enum MarkerColor: String, CaseIterable, Codable, Sendable {
    case yellow, green, blue, pink

    var title: String {
        switch self {
        case .yellow: L("Sarı", "Yellow")
        case .green: L("Yeşil", "Green")
        case .blue: L("Mavi", "Blue")
        case .pink: L("Pembe", "Pink")
        }
    }

    /// The one used last, for ⌘Y.
    static var last: MarkerColor {
        get { MarkerColor(rawValue: Prefs.string(Prefs.readerMarker)) ?? .yellow }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: Prefs.readerMarker) }
    }
}

/// A verse in a loaded book: the chapter's index and the verse's number.
struct ReaderVerse: Hashable, Comparable, Sendable {
    let chapter: Int
    let verse: Int
    static func < (a: ReaderVerse, b: ReaderVerse) -> Bool { (a.chapter, a.verse) < (b.chapter, b.verse) }
}

/// A verse you keep to come back to, by the chapter's own name so it holds in either translation.
struct ReadingBookmark: Codable, Identifiable, Equatable, Sendable {
    var id = UUID()
    var family: String
    var chapter: String
    var verse: Int
    var created = Date()

    func placed(in book: Book) -> ReaderVerse? {
        book.chapters.firstIndex { $0.key == chapter }.map { ReaderVerse(chapter: $0, verse: verse) }
    }

    func label(in book: Book) -> String {
        guard let place = placed(in: book) else { return "\(chapter) \(verse)" }
        return ReadingMark.label(from: (place.chapter, verse), to: (place.chapter, verse), in: book)
    }
}

/// Something you marked while reading: words or verses painted yellow or underlined, and a note of yours. It is kept
/// by the chapter's own name and the verse ("2", "MAT.5" and 255), so it holds in either translation; where in the
/// words it starts and ends counts in the text it was made in, and in another translation the whole verses are marked.
struct ReadingMark: Codable, Identifiable, Equatable, Sendable {
    enum Style: String, Codable, Sendable { case highlight, underline }

    struct Point: Codable, Equatable, Hashable, Sendable {
        /// `Book.Chapter.key`.
        var chapter: String
        var verse: Int
        /// Where in the verse's words (UTF-16, as the page shows them); nil is the verse's start (or end).
        var offset: Int?
    }

    var id = UUID()
    var family: String
    var start: Point
    var end: Point
    /// The text the offsets count in (`BookID.rawValue`).
    var text: String?
    /// The words marked, to list them and to give them to the AI.
    var quote: String
    var style: Style?
    /// The highlighter's colour; nil is yellow.
    var color: MarkerColor?
    var note = ""
    var created = Date()
    var modified = Date()

    var hasNote: Bool { !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var book: BookID.Family? { BookID.Family(rawValue: family) }
}

/// A mark placed in a loaded book: chapters as indexes, offsets only where the book is the text they count in.
struct PlacedMark: Equatable, Sendable {
    let id: UUID
    let start: (chapter: Int, verse: Int, offset: Int?)
    let end: (chapter: Int, verse: Int, offset: Int?)
    let style: ReadingMark.Style?
    var color: MarkerColor = .yellow
    let note: String

    static func == (a: PlacedMark, b: PlacedMark) -> Bool {
        a.id == b.id && a.start == b.start && a.end == b.end && a.style == b.style && a.color == b.color && a.note == b.note
    }

    /// Whether a verse is inside the mark.
    func contains(chapter: Int, verse: Int) -> Bool {
        (chapter, verse) >= (start.chapter, start.verse) && (chapter, verse) <= (end.chapter, end.verse)
    }
}

extension ReadingMark {
    /// Where the mark is in `book` (read from `reading`), or nil if the book hasn't those chapters.
    func placed(in book: Book, reading: BookID) -> PlacedMark? {
        guard let from = book.chapters.firstIndex(where: { $0.key == start.chapter }),
              let to = book.chapters.firstIndex(where: { $0.key == end.chapter }) else { return nil }
        let exact = text == reading.rawValue
        return PlacedMark(id: id, start: (from, start.verse, exact ? start.offset : nil), end: (to, end.verse, exact ? end.offset : nil),
                          style: style, color: color ?? .yellow, note: note)
    }

    /// "Bakara 255", "Bakara 255–257", "Matta 5:3–9", "Bakara 286 – Âl-i İmrân 3".
    func label(in book: Book) -> String {
        guard let from = book.chapters.firstIndex(where: { $0.key == start.chapter }),
              let to = book.chapters.firstIndex(where: { $0.key == end.chapter }) else { return quote }
        return ReadingMark.label(from: (from, start.verse), to: (to, end.verse), in: book)
    }

    static func label(from: (chapter: Int, verse: Int), to: (chapter: Int, verse: Int), in book: Book) -> String {
        guard book.chapters.indices.contains(from.chapter), book.chapters.indices.contains(to.chapter) else { return "" }
        let first = book.chapters[from.chapter], last = book.chapters[to.chapter]
        let separator = first.ref == nil ? " " : ":"
        if from.chapter == to.chapter {
            return from.verse == to.verse ? "\(first.name)\(separator)\(from.verse)" : "\(first.name)\(separator)\(from.verse)–\(to.verse)"
        }
        return "\(first.name)\(separator)\(from.verse) – \(last.name)\(last.ref == nil ? " " : ":")\(to.verse)"
    }
}

/// What is selected on the page, read from the text view: the first and last verse touched and where in their words.
struct ReaderSelection: Equatable {
    let range: NSRange
    let start: (chapter: Int, verse: Int, offset: Int?)
    let end: (chapter: Int, verse: Int, offset: Int?)
    /// The words selected, without the verse numbers.
    let quote: String
    /// Every verse touched, in order.
    let verses: [(chapter: Int, verse: Int)]

    static func == (a: ReaderSelection, b: ReaderSelection) -> Bool {
        NSEqualRanges(a.range, b.range) && a.quote == b.quote
    }

    /// Reads a selection off a page; nil when it touches no verse.
    static func make(_ range: NSRange, in page: ReaderPageText) -> ReaderSelection? {
        guard range.length > 0 else { return nil }
        let text = page.text.string as NSString
        // A verse counts when its words or its Arabic are touched.
        let touched = page.spans.filter {
            NSIntersectionRange($0.words, range).length > 0 || $0.arabic.map { NSIntersectionRange($0, range).length > 0 } == true
        }
        guard let first = touched.first, let last = touched.last else { return nil }
        // Where in the words only when the selection starts or ends inside them; from the Arabic, the whole verse.
        let startOffset = NSLocationInRange(range.location, first.words) && range.location > first.words.location
            ? range.location - first.words.location : nil
        let end = NSMaxRange(range)
        let endOffset = end > last.words.location && end < NSMaxRange(last.words) ? end - last.words.location : nil
        let quote = touched.map { span -> String in
            let words = NSIntersectionRange(span.words, range)
            if words.length > 0 { return text.substring(with: words) }
            return span.arabic.map { text.substring(with: NSIntersectionRange($0, range)) } ?? ""
        }
        .joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        return ReaderSelection(range: range, start: (first.chapter, first.verse, startOffset), end: (last.chapter, last.verse, endOffset),
                               quote: quote, verses: touched.map { ($0.chapter, $0.verse) })
    }

    /// A mark over this selection.
    func mark(_ family: BookID.Family, in book: Book, style: ReadingMark.Style?, color: MarkerColor? = nil, note: String = "") -> ReadingMark? {
        guard book.chapters.indices.contains(start.chapter), book.chapters.indices.contains(end.chapter) else { return nil }
        return ReadingMark(family: family.rawValue,
                           start: .init(chapter: book.chapters[start.chapter].key, verse: start.verse, offset: start.offset),
                           end: .init(chapter: book.chapters[end.chapter].key, verse: end.verse, offset: end.offset),
                           text: family.reading.rawValue, quote: quote, style: style, color: color, note: note)
    }
}

/// Every mark and note, kept in Application Support as JSON and written shortly after each change.
@MainActor
@Observable
final class ReadingMarkStore {
    static let shared = ReadingMarkStore()

    private(set) var marks: [ReadingMark] = []
    private(set) var bookmarks: [ReadingBookmark] = []
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private let bookmarksFile: URL
    @ObservationIgnored private var bookmarksBlocked = false
    /// Set when the file couldn't be read nor moved aside: saving then would replace it, so nothing is saved.
    @ObservationIgnored private var fileBlocked = false
    @ObservationIgnored private let file: URL

    static var defaultFile: URL {
        // Snapshots point this at a sample file so they never touch real marks.
        if let path = ProcessInfo.processInfo.environment["NABIZ_READING_MARKS_FILE"] { return URL(fileURLWithPath: path) }
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Nabiz")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent("reading-marks.json")
    }

    static var defaultBookmarksFile: URL {
        if let path = ProcessInfo.processInfo.environment["NABIZ_READING_BOOKMARKS_FILE"] { return URL(fileURLWithPath: path) }
        return defaultFile.deletingLastPathComponent().appendingPathComponent("reading-bookmarks.json")
    }

    init(file: URL = ReadingMarkStore.defaultFile, bookmarksFile: URL? = nil) {
        self.file = file
        self.bookmarksFile = bookmarksFile ?? (file == Self.defaultFile ? Self.defaultBookmarksFile : file.appendingPathExtension("bookmarks"))
        if let data = try? Data(contentsOf: self.bookmarksFile),
           let saved = try? JSONDecoder().decode([ReadingBookmark].self, from: data) {
            bookmarks = saved
        } else if FileManager.default.fileExists(atPath: self.bookmarksFile.path) {
            if let copy = SafeFile.setAside(self.bookmarksFile) {
                SafeFile.tellKeptAside(L("Yer imleri", "Bookmarks"), at: copy)
            } else {
                bookmarksBlocked = true
            }
        }
        if let data = try? Data(contentsOf: file), let saved = try? JSONDecoder().decode([ReadingMark].self, from: data) {
            marks = saved
        } else if FileManager.default.fileExists(atPath: file.path) {
            // There, but unreadable (damaged, or from a newer version): keep it, and start from an empty list.
            if let copy = SafeFile.setAside(file) {
                SafeFile.tellKeptAside(L("Okuma notları", "Reading notes"), at: copy)
            } else {
                fileBlocked = true
            }
        }
    }

    func marks(_ family: BookID.Family) -> [ReadingMark] { marks.filter { $0.family == family.rawValue } }

    // MARK: Bookmarks

    func bookmarks(_ family: BookID.Family) -> [ReadingBookmark] { bookmarks.filter { $0.family == family.rawValue } }

    func bookmark(_ family: BookID.Family, chapter: String, verse: Int) -> ReadingBookmark? {
        bookmarks.first { $0.family == family.rawValue && $0.chapter == chapter && $0.verse == verse }
    }

    /// Adds a bookmark at a verse, or takes it off when there is one; says whether the verse is bookmarked now.
    @discardableResult
    func toggleBookmark(_ family: BookID.Family, chapter: String, verse: Int) -> Bool {
        if let existing = bookmark(family, chapter: chapter, verse: verse) {
            bookmarks.removeAll { $0.id == existing.id }
            scheduleSave()
            return false
        }
        bookmarks.append(ReadingBookmark(family: family.rawValue, chapter: chapter, verse: verse))
        scheduleSave()
        return true
    }

    func deleteBookmark(_ id: UUID) {
        bookmarks.removeAll { $0.id == id }
        scheduleSave()
    }

    /// Bookmarks from a backup: new ones are added.
    func mergeBookmarks(_ incoming: [ReadingBookmark]) {
        for bookmark in incoming where !bookmarks.contains(where: { $0.id == bookmark.id || ($0.family == bookmark.family && $0.chapter == bookmark.chapter && $0.verse == bookmark.verse) }) {
            bookmarks.append(bookmark)
        }
        saveNow()
    }

    /// Bookmarks in the book's order.
    static func ordered(_ bookmarks: [ReadingBookmark], in book: Book) -> [ReadingBookmark] {
        var order: [String: Int] = [:]
        for (index, chapter) in book.chapters.enumerated() { order[chapter.key] = index }
        return bookmarks.sorted { (order[$0.chapter] ?? Int.max, $0.verse) < (order[$1.chapter] ?? Int.max, $1.verse) }
    }
    func mark(_ id: UUID) -> ReadingMark? { marks.first { $0.id == id } }

    func add(_ mark: ReadingMark) {
        marks.append(mark)
        scheduleSave()
    }

    /// Changes a mark's note; an empty note on a mark with no colour removes it.
    func setNote(_ id: UUID, _ note: String) {
        guard let index = marks.firstIndex(where: { $0.id == id }) else { return }
        marks[index].note = note
        marks[index].modified = Date()
        if !marks[index].hasNote && marks[index].style == nil { marks.remove(at: index) }
        scheduleSave()
    }

    /// Takes the colour off these marks; the ones with a note stay as notes.
    func clearStyle(_ ids: Set<UUID>) {
        for index in marks.indices.reversed() where ids.contains(marks[index].id) {
            if marks[index].hasNote {
                marks[index].style = nil
                marks[index].modified = Date()
            } else {
                marks.remove(at: index)
            }
        }
        scheduleSave()
    }

    func delete(_ id: UUID) {
        marks.removeAll { $0.id == id }
        scheduleSave()
    }

    /// Marks from a backup: new ones are added; for one on both sides, the newer edit stays.
    func merge(_ incoming: [ReadingMark]) {
        for mark in incoming {
            if let index = marks.firstIndex(where: { $0.id == mark.id }) {
                if mark.modified > marks[index].modified { marks[index] = mark }
            } else {
                marks.append(mark)
            }
        }
        saveNow()
    }

    func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
    }

    func saveNow() {
        saveTask?.cancel()
        if !fileBlocked {
            do {
                try JSONEncoder().encode(marks).write(to: file, options: [.atomic, .completeFileProtection])
            } catch {
                Log.storage.error("reading marks couldn't be saved: \(error.localizedDescription, privacy: .public)")
            }
        }
        if !bookmarksBlocked {
            do {
                try JSONEncoder().encode(bookmarks).write(to: bookmarksFile, options: [.atomic, .completeFileProtection])
            } catch {
                Log.storage.error("reading bookmarks couldn't be saved: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    /// Every mark of a book as Markdown, in the book's order: the place, the words, the note.
    static func markdown(_ marks: [ReadingMark], family: BookID.Family, book: Book, bookmarks: [ReadingBookmark] = []) -> String {
        var lines = ["# \(family.title) — " + L("notlarım", "my notes"), ""]
        if !bookmarks.isEmpty {
            lines += ["## " + L("Yer imleri", "Bookmarks"), ""]
            lines += ordered(bookmarks, in: book).map { "- \($0.label(in: book))" }
            lines += ["", "## " + L("İşaretler ve notlar", "Marks and notes"), ""]
        }
        for mark in ordered(marks, in: book) {
            lines.append("**\(mark.label(in: book))**")
            if !mark.quote.isEmpty { lines.append("> " + mark.quote.replacingOccurrences(of: "\n", with: " ")) }
            if mark.hasNote { lines.append(mark.note.trimmingCharacters(in: .whitespacesAndNewlines)) }
            lines.append("")
        }
        return lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines) + "\n"
    }

    /// Marks in the book's order; ones whose chapter isn't in this book last.
    static func ordered(_ marks: [ReadingMark], in book: Book) -> [ReadingMark] {
        var order: [String: Int] = [:]
        for (index, chapter) in book.chapters.enumerated() { order[chapter.key] = index }
        return marks.sorted {
            let a = (order[$0.start.chapter] ?? Int.max, $0.start.verse, $0.start.offset ?? 0)
            let b = (order[$1.start.chapter] ?? Int.max, $1.start.verse, $1.start.offset ?? 0)
            return a < b
        }
    }
}

/// "2:255", "Bakara 255", "bakara:255", "Matta 5:9", "mat 5 9": a place typed into the search, found in a book.
enum ReaderGoTo {
    static func find(_ query: String, in book: Book) -> ReaderVerse? {
        let folded = Fuzzy.fold(query).trimmingCharacters(in: .whitespaces)
        let numbers = folded.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
        // The name's words, split the way chapter names are ("al-i imran" → al, i, imran).
        let name = folded.split(whereSeparator: { !$0.isLetter }).joined(separator: " ")
        guard let verse = numbers.last, !numbers.isEmpty else { return nil }
        let isBible = book.chapters.first?.ref != nil
        let index: Int?
        if name.isEmpty {
            // Only numbers: a sura and a verse ("2:255"); in the Bible a name is needed.
            guard !isBible, numbers.count == 2 else { return nil }
            index = book.chapters.firstIndex { $0.n == numbers[0] }
        } else {
            let words = name.split(separator: " ").map(String.init)
            let matching = book.chapters.indices.filter { index in
                let chapterWords = Fuzzy.fold(book.chapters[index].name).split(whereSeparator: { !$0.isLetter && !$0.isNumber })
                return words.allSatisfy { word in chapterWords.contains { $0.hasPrefix(word) } }
            }
            if isBible {
                // "Matta 5:9": the book's chapter 5, verse 9; "Matta 5" alone is no verse.
                guard numbers.count >= 2 else { return nil }
                index = matching.first { book.chapters[$0].number == numbers[numbers.count - 2] }
            } else {
                guard numbers.count == 1 || numbers.count == 2 else { return nil }
                index = matching.first
            }
        }
        guard let index, book.chapters[index].verses.contains(where: { $0.n == verse }) else { return nil }
        return ReaderVerse(chapter: index, verse: verse)
    }
}
