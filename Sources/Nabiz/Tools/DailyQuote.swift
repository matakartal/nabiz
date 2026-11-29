// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation

/// Where a quote comes from: well-known people, or one of the scriptures you tick in Settings.
enum QuoteSource: String, CaseIterable, Identifiable, Sendable {
    case world, buddhism, christianity, hinduism, islam, judaism, sikhism, taoism

    var id: String { rawValue }

    var title: String {
        switch self {
        case .world: L("Dünyadan ünlüler", "Famous people")
        case .buddhism: L("Budizm", "Buddhism")
        case .christianity: L("Hristiyanlık", "Christianity")
        case .hinduism: L("Hinduizm", "Hinduism")
        case .islam: L("İslam", "Islam")
        case .judaism: L("Yahudilik", "Judaism")
        case .sikhism: L("Sihizm", "Sikhism")
        case .taoism: L("Taoizm", "Taoism")
        }
    }

    /// The books it draws from, shown under its switch.
    var books: String {
        switch self {
        case .world: L("Filozoflar, bilim insanları, yazarlar", "Philosophers, scientists, writers")
        case .buddhism: "Dhammapada"
        case .christianity: L("İncil", "The New Testament")
        case .hinduism: L("Bhagavad Gita, Rig Veda", "Bhagavad Gita, Rig Veda")
        case .islam: L("Kur'an, hadis", "The Quran, hadith")
        case .judaism: L("Tevrat, Pirke Avot, Talmud", "The Hebrew Bible, Pirkei Avot, Talmud")
        case .sikhism: "Guru Granth Sahib"
        case .taoism: "Tao Te Ching"
        }
    }

    /// Scripture opens in a reading window; a saying just unfolds in its row.
    var isScripture: Bool { self != .world }

    /// The religions, by name in the current language, so none comes "first".
    static var religions: [QuoteSource] {
        allCases.filter(\.isScripture).sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }
}

struct Quote: Identifiable, Equatable, Sendable {
    let source: QuoteSource
    let whoTR: String
    let whoEN: String
    let textTR: String
    let textEN: String
    /// A page that shows it in context (the whole chapter); nil when there is no good one.
    let link: URL?
    /// Where it sits in a downloadable book, so the reading window can show the verses around it.
    var ref: BookRef? = nil

    var id: String { "\(source.rawValue)|\(whoEN)|\(textEN)" }
    var who: String { L(whoTR, whoEN) }
    var text: String { L(textTR, textEN) }
    /// What Copy puts on the clipboard.
    var copyText: String { "\(text)\n— \(who)" }
}

/// Picks the quote of the day: one a day, the same all day, the chosen sources taking turns day by day, and within a
/// source every quote once before any comes back. Nothing is fetched; it all ships with Nabız.
enum DailyQuote {
    static let all: [Quote] = parse(QuoteLibrary.raw)
    private static let bySource: [QuoteSource: [Quote]] = Dictionary(grouping: all, by: \.source)
        .mapValues { shuffled($0, seed: $0.first?.source.rawValue ?? "") }

    static func parse(_ raw: String) -> [Quote] {
        raw.split(separator: "\n").compactMap { line in
            let fields = line.split(separator: "|", omittingEmptySubsequences: false)
                .map { $0.trimmingCharacters(in: .whitespaces) }
            guard fields.count >= 5, let source = QuoteSource(rawValue: fields[0]),
                  !fields[1].isEmpty, !fields[2].isEmpty, !fields[3].isEmpty, !fields[4].isEmpty else { return nil }
            let link = fields.count > 5 && fields[5].hasPrefix("https://") ? URL(string: fields[5]) : nil
            return Quote(source: source, whoTR: fields[1], whoEN: fields[2], textTR: fields[3], textEN: fields[4], link: link,
                         ref: fields.count > 6 ? BookRef(fields[6]) : nil)
        }
    }

    static func count(_ source: QuoteSource) -> Int { bySource[source]?.count ?? 0 }

    /// Days since a fixed start in the Mac's own calendar, so the quote changes at local midnight.
    static func dayNumber(_ date: Date, calendar: Calendar = .current) -> Int {
        let start = calendar.startOfDay(for: Date(timeIntervalSinceReferenceDate: 0))
        return calendar.dateComponents([.day], from: start, to: calendar.startOfDay(for: date)).day ?? 0
    }

    /// The quote for `day`: one a day, no other until tomorrow.
    static func pick(day: Int, sources: [QuoteSource]) -> Quote? {
        let sources = QuoteSource.allCases.filter { sources.contains($0) && count($0) > 0 }
        guard !sources.isEmpty else { return nil }
        let source = sources[mod(day, sources.count)]
        guard let list = bySource[source], !list.isEmpty else { return nil }
        // The source's own n-th day: walking its shuffled list in order shows each quote once per round.
        return list[mod(floorDiv(day, sources.count), list.count)]
    }

    /// Today's quote from the sources stored in Settings.
    static func today(_ stored: String, now: Date = Date()) -> Quote? {
        pick(day: dayNumber(now), sources: sources(stored))
    }

    /// The sources stored in Settings ("world,islam"); unknown names are dropped.
    static func sources(_ stored: String) -> [QuoteSource] {
        stored.split(separator: ",").compactMap { QuoteSource(rawValue: String($0)) }
    }

    // MARK: - A shuffle that is the same on every Mac and every launch

    static func shuffled(_ list: [Quote], seed: String) -> [Quote] {
        var state = seed.utf8.reduce(UInt64(14_695_981_039_346_656_037)) { ($0 ^ UInt64($1)) &* 1_099_511_628_211 }
        var result = list
        guard result.count > 1 else { return result }
        for index in stride(from: result.count - 1, to: 0, by: -1) {
            state = splitMix(state)
            result.swapAt(index, Int(state % UInt64(index + 1)))
        }
        return result
    }

    private static func splitMix(_ value: UInt64) -> UInt64 {
        var z = value &+ 0x9E37_79B9_7F4A_7C15
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    private static func mod(_ value: Int, _ by: Int) -> Int { ((value % by) + by) % by }
    private static func floorDiv(_ value: Int, _ by: Int) -> Int { Int((Double(value) / Double(by)).rounded(.down)) }
}
