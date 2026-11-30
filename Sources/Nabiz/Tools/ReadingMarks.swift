// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation
import Observation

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
    let note: String

    static func == (a: PlacedMark, b: PlacedMark) -> Bool {
        a.id == b.id && a.start == b.start && a.end == b.end && a.style == b.style && a.note == b.note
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
                          style: style, note: note)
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
    func mark(_ family: BookID.Family, in book: Book, style: ReadingMark.Style?, note: String = "") -> ReadingMark? {
        guard book.chapters.indices.contains(start.chapter), book.chapters.indices.contains(end.chapter) else { return nil }
        return ReadingMark(family: family.rawValue,
                           start: .init(chapter: book.chapters[start.chapter].key, verse: start.verse, offset: start.offset),
                           end: .init(chapter: book.chapters[end.chapter].key, verse: end.verse, offset: end.offset),
                           text: family.reading.rawValue, quote: quote, style: style, note: note)
    }
}

/// Every mark and note, kept in Application Support as JSON and written shortly after each change.
@MainActor
@Observable
final class ReadingMarkStore {
    static let shared = ReadingMarkStore()

    private(set) var marks: [ReadingMark] = []
    @ObservationIgnored private var saveTask: Task<Void, Never>?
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

    init(file: URL = ReadingMarkStore.defaultFile) {
        self.file = file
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
        guard !fileBlocked else { return }
        do {
            try JSONEncoder().encode(marks).write(to: file, options: [.atomic, .completeFileProtection])
        } catch {
            Log.storage.error("reading marks couldn't be saved: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Every mark of a book as Markdown, in the book's order: the place, the words, the note.
    static func markdown(_ marks: [ReadingMark], family: BookID.Family, book: Book) -> String {
        var lines = ["# \(family.title) — " + L("notlarım", "my notes"), ""]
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
