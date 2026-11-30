// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import CryptoKit
import Foundation
import Observation

/// The books you can download for reading: only ones whose text may be shared as it is. Each file's size and
/// SHA-256 are written here, so a file changed on the way (or on the server) is never opened.
enum BookID: String, CaseIterable, Identifiable, Sendable {
    case quranTR = "quran-tr", quranEN = "quran-en", quranAR = "quran-ar", bibleTR = "bible-tr", bibleEN = "bible-en"

    var id: String { rawValue }

    /// The books you read: the Quran, the Tevrat (the whole Old Testament) and the İncil (the New Testament). The
    /// Tevrat and the İncil come out of the same Bible file.
    enum Family: String, CaseIterable, Identifiable, Sendable {
        case quran, tevrat, incil
        var id: String { rawValue }

        var title: String {
            switch self {
            case .quran: L("Kur'an-ı Kerim", "The Quran")
            case .tevrat: L("Tevrat", "The Old Testament")
            case .incil: L("İncil", "The New Testament")
            }
        }

        /// The downloaded translation it reads from, in the app's language.
        var reading: BookID {
            switch self {
            case .quran: Prefs.isTurkish ? .quranTR : .quranEN
            case .tevrat, .incil: Prefs.isTurkish ? .bibleTR : .bibleEN
            }
        }

        /// The text in its own language, shown above the translation when you ask for it.
        var original: BookID? { self == .quran ? .quranAR : nil }

        /// The Old Testament's 39 books by their codes; every other Bible book is the New Testament's.
        static let oldTestament: Set<String> = [
            "GEN", "EXO", "LEV", "NUM", "DEU", "JOS", "JDG", "RUT", "1SA", "2SA", "1KI", "2KI", "1CH", "2CH", "EZR", "NEH",
            "EST", "JOB", "PSA", "PRO", "ECC", "SOL", "ISA", "JER", "LAM", "EZE", "DAN", "HOS", "JOE", "AMO", "OBA", "JON",
            "MIC", "NAH", "HAB", "ZEP", "HAG", "ZEC", "MAL",
        ]

        /// The Bible book a code ("MAT") belongs to: the Tevrat or the İncil.
        static func bible(_ code: String) -> Family { oldTestament.contains(code) ? .tevrat : .incil }

        /// Whether a chapter of the downloaded file is part of this book.
        func contains(_ chapter: Book.Chapter) -> Bool {
            switch self {
            case .quran: true
            case .tevrat, .incil: chapter.ref.flatMap { $0.split(separator: ".").first }.map { Self.bible(String($0)) == self } ?? false
            }
        }
    }

    /// The books this file can be read as.
    var families: [Family] {
        switch self {
        case .quranTR, .quranEN, .quranAR: [.quran]
        case .bibleTR, .bibleEN: [.tevrat, .incil]
        }
    }

    var title: String {
        switch self {
        case .quranTR: L("Kur'an-ı Kerim Meali (Türkçe)", "The Quran in Turkish")
        case .quranEN: L("Kur'an-ı Kerim (İngilizce)", "The Quran in English")
        case .quranAR: L("Kur'an-ı Kerim (Arapça aslı)", "The Quran in Arabic")
        case .bibleTR: L("Tevrat ve İncil (Türkçe)", "The Bible in Turkish")
        case .bibleEN: L("Tevrat ve İncil (İngilizce)", "The Bible in English")
        }
    }

    /// Who made the text and under what terms, shown under its row in Settings.
    var credit: String {
        switch self {
        case .quranTR: L("Dr. Ali Özek ve diğerleri · QuranEnc.com, değiştirilmeden", "Dr. Ali Özek and others · QuranEnc.com, unchanged")
        case .quranEN: L("Saheeh International · QuranEnc.com, değiştirilmeden", "Saheeh International · QuranEnc.com, unchanged")
        case .quranAR: L("Arapça metin · QuranEnc.com, değiştirilmeden", "Arabic text · QuranEnc.com, unchanged")
        case .bibleTR: L("Yorumsuz Türkçe Çeviri · eBible.org, CC BY-ND 4.0", "Yorumsuz Türkçe Çeviri · eBible.org, CC BY-ND 4.0")
        case .bibleEN: L("World English Bible · eBible.org, kamu malı", "World English Bible · eBible.org, public domain")
        }
    }

    var size: Int {
        switch self {
        case .quranTR: 330_622
        case .quranEN: 357_994
        case .quranAR: 287_521
        case .bibleTR: 1_299_160
        case .bibleEN: 1_294_838
        }
    }

    var sha256: String {
        switch self {
        case .quranTR: "ba0e47626dccbc96dd87ccdae38e3396b9dc2813179b7e93de7786ae16138117"
        case .quranEN: "5cc4a86944e9b9b36832478ec433fc0811748b30232df00cfca7eb2ca8c158cc"
        case .quranAR: "807e2d9b49ad3ee2a992e79687f53a6fe2cadee4e374c3e2bf8749b7f58d58d4"
        case .bibleTR: "150268c210543093dd3a1229b5e17e19e0e9b11e0be446476a9cc5a30a68030c"
        case .bibleEN: "0c57767dfe1cd3d10dc09cbb2ded70d654a368dd76a7aad1c56d97e2b473bd03"
        }
    }

    var fileName: String { "\(rawValue).nabizbook" }

    /// Nabız's own GitHub releases; nothing about you is sent, only the file is asked for.
    var url: URL? { URL(string: "https://github.com/matakartal/nabiz/releases/download/books-1/\(fileName)") }
}

struct Book: Decodable, Sendable {
    struct Verse: Decodable, Sendable, Hashable {
        let n: Int
        let t: String
        /// The translator's footnote, kept as published.
        let f: String?
    }

    struct Chapter: Decodable, Sendable {
        let n: Int
        let name: String
        /// "MAT.5" in the Bible, so a quote's reference finds its chapter.
        let ref: String?
        let verses: [Verse]

        /// The chapter's own number: a sura's, or a Bible chapter's within its book ("MAT.5" → 5; `n` counts on
        /// through the whole Bible).
        var number: Int { ref.flatMap { $0.split(separator: ".").last.flatMap { Int($0) } } ?? n }

        /// What names the chapter in every translation: "MAT.5" in the Bible, the sura's number in the Quran.
        var key: String { ref ?? String(n) }
    }

    let id: String
    let format: Int
    let language: String
    let title: String
    let credit: String
    let chapters: [Chapter]

    /// Unpacks a downloaded file (raw deflate around JSON); nil for anything that isn't one.
    static func decode(_ packed: Data) -> Book? {
        guard let json = try? (packed as NSData).decompressed(using: .zlib) as Data,
              let book = try? JSONDecoder().decode(Book.self, from: json), book.format == 1, !book.chapters.isEmpty else { return nil }
        return book
    }

    /// The chapter a reference points into: "quran:2:286" is the second sura, "bible:MAT.5:9" Matthew 5.
    func chapterIndex(_ ref: BookRef) -> Int? {
        switch ref.family {
        case .quran: chapters.firstIndex { $0.n == ref.chapter }
        case .tevrat, .incil: chapters.firstIndex { $0.ref == "\(ref.book).\(ref.chapter)" }
        }
    }

    /// Only the chapters of one book: the Tevrat or the İncil out of the whole Bible.
    func only(_ family: BookID.Family) -> Book {
        Book(id: "\(id)#\(family.rawValue)", format: format, language: language, title: family.title, credit: credit,
             chapters: chapters.filter { family.contains($0) })
    }
}

/// A verse found by searching a book's text.
struct VerseHit: Hashable, Sendable {
    let chapter: Int
    let verse: Int
    let text: String
}

extension Book {
    /// Verses holding every word typed (without accents or case), in book order, at most `limit`.
    func search(_ query: String, limit: Int = 60) -> [VerseHit] {
        let words = Fuzzy.fold(query).split(separator: " ").map(String.init).filter { $0.count >= 2 }
        guard !words.isEmpty else { return [] }
        var hits: [VerseHit] = []
        for (index, chapter) in chapters.enumerated() {
            for verse in chapter.verses {
                let text = Fuzzy.fold(verse.t)
                if words.allSatisfy({ text.contains($0) }) {
                    hits.append(VerseHit(chapter: index, verse: verse.n, text: verse.t))
                    if hits.count >= limit { return hits }
                }
            }
        }
        return hits
    }
}

/// Where you were in each book: the chapter by its own name (a sura's number, "MAT.5") and the verse at the top of
/// the window, so it holds in either translation. Today's reading keeps its own place, for the day of the plan it
/// was read on.
enum ReaderPlace {
    struct Spot: Codable, Equatable, Sendable {
        var chapter: String
        var verse: Int
    }

    struct Day: Codable, Equatable, Sendable {
        /// The plan's day (`ReadingPlan.done`) the place belongs to; once that day is read, it is out of date.
        var day: Int
        var spot: Spot
    }

    private struct Saved: Codable {
        var books: [String: Spot] = [:]
        var today: [String: Day] = [:]
    }

    /// The chapter (its index in the book) and verse you were at, if the book still has that chapter.
    static func place(_ family: BookID.Family, in book: Book, defaults: UserDefaults = .standard) -> (chapter: Int, verse: Int)? {
        if let spot = saved(defaults).books[family.rawValue] { return locate(spot, in: book) }
        // Before, only the chapter was kept, by its index.
        guard let index = legacy(defaults)[family.rawValue], book.chapters.indices.contains(index) else { return nil }
        return (index, book.chapters[index].verses.first?.n ?? 1)
    }

    static func remember(_ family: BookID.Family, chapter: Int, verse: Int, in book: Book, defaults: UserDefaults = .standard) {
        guard book.chapters.indices.contains(chapter) else { return }
        var all = saved(defaults)
        all.books[family.rawValue] = Spot(chapter: book.chapters[chapter].key, verse: verse)
        save(all, defaults)
    }

    /// Where you were in today's reading, while it is still the same day of the plan.
    static func today(_ family: BookID.Family, day: Int, in book: Book, defaults: UserDefaults = .standard) -> (chapter: Int, verse: Int)? {
        guard let saved = saved(defaults).today[family.rawValue], saved.day == day else { return nil }
        return locate(saved.spot, in: book)
    }

    static func rememberToday(_ family: BookID.Family, day: Int, chapter: Int, verse: Int, in book: Book, defaults: UserDefaults = .standard) {
        guard book.chapters.indices.contains(chapter) else { return }
        var all = saved(defaults)
        all.today[family.rawValue] = Day(day: day, spot: Spot(chapter: book.chapters[chapter].key, verse: verse))
        save(all, defaults)
    }

    /// The chapter's index in this book, and the verse.
    static func locate(_ spot: Spot, in book: Book) -> (chapter: Int, verse: Int)? {
        guard let index = book.chapters.firstIndex(where: { $0.key == spot.chapter }) else { return nil }
        return (index, spot.verse)
    }

    private static func saved(_ defaults: UserDefaults) -> Saved {
        defaults.data(forKey: Prefs.readerPlace).flatMap { try? JSONDecoder().decode(Saved.self, from: $0) } ?? Saved()
    }

    private static func save(_ saved: Saved, _ defaults: UserDefaults) {
        // A snapshot opens pages to draw them; that isn't you reading.
        guard !ProcessInfo.processInfo.arguments.contains("--snapshot"),
              let data = try? JSONEncoder().encode(saved) else { return }
        defaults.set(data, forKey: Prefs.readerPlace)
    }

    /// "quran:1,incil:4": the chapter indexes kept before verses were.
    private static func legacy(_ defaults: UserDefaults) -> [String: Int] {
        var result: [String: Int] = [:]
        for pair in (defaults.string(forKey: Prefs.readerLastChapter) ?? "").split(separator: ",") {
            let parts = pair.split(separator: ":")
            if parts.count == 2, let index = Int(parts[1]) { result[String(parts[0])] = index }
        }
        return result
    }
}

/// Where a quote sits in a downloadable book.
struct BookRef: Equatable, Sendable {
    let family: BookID.Family
    /// The Bible's book code ("MAT"); empty for the Quran.
    let book: String
    let chapter: Int
    let verses: ClosedRange<Int>

    /// "quran:2:286", "quran:103:1-3", "bible:MAT.5:9"; nil for anything else.
    init?(_ text: String) {
        let parts = text.split(separator: ":").map(String.init)
        guard parts.count == 3, ["quran", "bible"].contains(parts[0]) else { return nil }
        let place = parts[1].split(separator: ".").map(String.init)
        let range = parts[2].split(separator: "-").compactMap { Int($0) }
        guard let first = range.first, let last = range.last, first <= last, first > 0 else { return nil }
        if parts[0] == "quran" {
            guard place.count == 1, let chapter = Int(place[0]) else { return nil }
            family = .quran
            book = ""
            self.chapter = chapter
        } else {
            guard place.count == 2, let chapter = Int(place[1]), !place[0].isEmpty else { return nil }
            family = BookID.Family.bible(place[0])
            book = place[0]
            self.chapter = chapter
        }
        verses = first...last
    }
}

/// Downloads, checks, keeps and opens the books. Nothing is fetched unless you press Download.
@MainActor
@Observable
final class BookStore {
    static let shared = BookStore()

    enum State: Equatable {
        case none, downloading, installed, failed(String)
    }

    private(set) var states: [BookID: State] = [:]
    /// Goes up each time a book finishes loading, so views reading `cached` draw again.
    private(set) var revision = 0
    @ObservationIgnored private var cache: [BookID: Book] = [:]
    /// The Tevrat and the İncil cut out of the Bible once.
    @ObservationIgnored private var views: [String: Book] = [:]
    @ObservationIgnored private var loading: [BookID: Task<Book?, Never>] = [:]

    static var folder: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("Nabiz/Books", isDirectory: true)
    }

    init() {
        for id in BookID.allCases {
            states[id] = Self.file(id).map { FileManager.default.fileExists(atPath: $0.path) } == true ? .installed : State.none
        }
    }

    static func file(_ id: BookID) -> URL? { folder?.appendingPathComponent(id.fileName) }

    func state(_ id: BookID) -> State { states[id] ?? .none }

    /// The book if it is already loaded; views ask for it while drawing and call `load` once to fill it.
    func cached(_ id: BookID) -> Book? {
        _ = revision
        return cache[id]
    }

    /// One book to read (the Quran, the Tevrat or the İncil) out of its loaded file, in the app's language.
    func cached(_ family: BookID.Family) -> Book? {
        _ = revision
        if let book = views[family.id + family.reading.rawValue] { return book }
        guard let file = cache[family.reading] else { return nil }
        let book = family == .quran ? file : file.only(family)
        views[family.id + family.reading.rawValue] = book
        return book
    }

    /// Loads the file a book is read from, then gives the book.
    func load(_ family: BookID.Family) async -> Book? {
        _ = await load(family.reading)
        return cached(family)
    }
    func isInstalled(_ id: BookID) -> Bool { state(id) == .installed }

    func download(_ id: BookID) {
        guard state(id) != .downloading, let url = id.url, let target = Self.file(id) else { return }
        states[id] = .downloading
        Task {
            let result = await Self.fetch(url, to: target, size: id.size, sha256: id.sha256)
            if let problem = result {
                Log.storage.error("book \(id.rawValue, privacy: .public) wasn't installed: \(problem, privacy: .public)")
                states[id] = .failed(problem)
            } else {
                states[id] = .installed
            }
        }
    }

    func remove(_ id: BookID) {
        if let file = Self.file(id) { try? FileManager.default.trashItem(at: file, resultingItemURL: nil) }
        cache[id] = nil
        views = views.filter { !$0.key.hasSuffix(id.rawValue) }
        states[id] = State.none
    }

    /// The book, read and unpacked off the main thread once, then kept while Nabız runs.
    func load(_ id: BookID) async -> Book? {
        if let book = cache[id] { return book }
        guard isInstalled(id), let file = Self.file(id) else { return nil }
        let task = loading[id] ?? Task.detached(priority: .userInitiated) { () -> Book? in
            guard let data = try? Data(contentsOf: file), BookCheck.matches(data, size: id.size, sha256: id.sha256) else { return nil }
            return Book.decode(data)
        }
        loading[id] = task
        let book = await task.value
        loading[id] = nil
        if let book {
            let isNew = cache[id] == nil
            cache[id] = book
            if isNew { revision += 1 }
        } else { states[id] = .failed(L("Dosya bozuk; yeniden indir.", "The file is damaged; download it again.")) }
        return book
    }

    /// Downloads to a temporary file, checks size and fingerprint, then moves it into place. Returns a problem, or nil.
    nonisolated private static func fetch(_ url: URL, to target: URL, size: Int, sha256: String) async -> String? {
        do {
            var request = URLRequest(url: url, timeoutInterval: 60)
            request.setValue("Nabiz", forHTTPHeaderField: "User-Agent")
            let (temp, response) = try await URLSession.shared.download(for: request)
            defer { try? FileManager.default.removeItem(at: temp) }
            guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                return L("Sunucu dosyayı vermedi.", "The server didn't send the file.")
            }
            let data = try Data(contentsOf: temp)
            guard BookCheck.matches(data, size: size, sha256: sha256) else {
                return L("Dosya beklenen dosya değil; açılmadı.", "The file isn't the expected one, so it wasn't opened.")
            }
            try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: target, options: .atomic)
            return nil
        } catch {
            return L("İndirilemedi. İnternet bağlantını kontrol et.", "Couldn't download it. Check your internet connection.")
        }
    }
}

enum BookCheck {
    static func matches(_ data: Data, size: Int, sha256: String) -> Bool {
        data.count == size && SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() == sha256
    }
}
