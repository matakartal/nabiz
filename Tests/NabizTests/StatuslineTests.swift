// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation
import Testing
@testable import Nabiz

/// The line `Nabiz --statusline` prints for Claude Code, from a fixed cache and stdin.
@Suite("Status line", .serialized)
struct StatuslineTests {
    private let now = Date(timeIntervalSince1970: 1_795_900_000)
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Istanbul") ?? .current
        return calendar
    }

    private func cache(showsLeft: Bool = false, readAgo: TimeInterval = 60, day: Date? = nil) -> StatuslineCache {
        let personal = StatuslineCache.Account(
            folders: [NSHomeDirectory() + "/.claude"], isDefault: true,
            fiveHour: .init(used: 0.22, resetsAt: now.addingTimeInterval(3600)),
            weekly: .init(used: 0.41, resetsAt: now.addingTimeInterval(86_400)), readAt: now.addingTimeInterval(-readAgo))
        let work = StatuslineCache.Account(
            folders: ["/Users/x/.claude-work", "/Users/x/.claude-work-2"], isDefault: false,
            fiveHour: .init(used: 0.9, resetsAt: now.addingTimeInterval(-60)),
            weekly: .init(used: 0.5, resetsAt: nil), readAt: now)
        return StatuslineCache(accounts: [personal, work], day: day ?? calendar.startOfDay(for: now), todayCost: 12.3,
                               language: "en", showsLeft: showsLeft)
    }

    private func line(_ cache: StatuslineCache?, input: String = "", configDir: String? = nil) -> String {
        UserDefaults.standard.set("en", forKey: Prefs.language)
        return Statusline.line(cache, input: Data(input.utf8), configDir: configDir, now: now, calendar: calendar)
    }

    @Test func showsTheDefaultAccountsLimitsAndTodaysCost() {
        #expect(line(cache()) == "5h 22% · week 41% · today $12.30")
        #expect(line(cache(showsLeft: true)) == "5h 78% left · week 59% left · today $12.30")
    }

    @Test func addsTheSessionsCostFromStdin() {
        let input = #"{"session_id":"a","cwd":"/tmp","model":{"id":"claude-opus-5-5"},"cost":{"total_cost_usd":1.234}}"#
        #expect(line(cache(), input: input) == "5h 22% · week 41% · today $12.30 · session $1.23")
        // Broken or empty input is simply left out.
        #expect(line(cache(), input: "{not json") == "5h 22% · week 41% · today $12.30")
        #expect(Statusline.sessionCost(Data(#"{"cost":{"total_cost_usd":0}}"#.utf8)) == nil)
    }

    @Test func followsTheSessionsAccountFolder() {
        // The work account's 5-hour window has reset since it was read: only the weekly one is shown.
        #expect(line(cache(), configDir: "/Users/x/.claude-work-2/") == "week 50% · today $12.30")
        #expect(line(cache(), configDir: "~/.claude") == "5h 22% · week 41% · today $12.30")
        // A folder Nabız doesn't know gets no one else's limits.
        #expect(line(cache(), configDir: "/Users/x/.claude-other") == "today $12.30")
    }

    @Test func leavesOutWhatIsOutOfDate() {
        #expect(line(cache(readAgo: 2 * 3600)) == "today $12.30")
        let yesterday = calendar.startOfDay(for: now).addingTimeInterval(-86_400)
        #expect(line(cache(day: yesterday)) == "5h 22% · week 41%")
        #expect(line(nil) == "Nabız: waiting for the app…")
        #expect(line(nil, input: #"{"cost":{"total_cost_usd":2}}"#) == "session $2.00")
    }

    @Test func picksTheFiveHourAndOverallWeeklyWindows() {
        let limits = [
            AILimit(id: "claude.five_hour", label: "5-hour", used: 0.2, resetsAt: nil, period: 5 * 3600),
            AILimit(id: "claude.weekly.fable", label: "Fable", used: 0.9, resetsAt: nil, period: 7 * 86_400),
            AILimit(id: "claude.weekly.all", label: "Weekly", used: 0.4, resetsAt: nil, primary: true, period: 7 * 86_400),
        ]
        let windows = Statusline.windows(limits)
        #expect(windows.fiveHour?.used == 0.2)
        #expect(windows.weekly?.used == 0.4)
        // Without a main window marked, a model's own weekly cap isn't taken for the overall one.
        #expect(Statusline.windows(Array(limits.prefix(2))).weekly == nil)
    }

    @Test func theCacheRoundTrips() throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        let original = cache()
        #expect(try decoder.decode(StatuslineCache.self, from: encoder.encode(original)) == original)
    }
}
