// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation
import Testing
@testable import Nabiz

/// Claude Code usage: reading replies out of the transcripts (each counted once, content skipped), pricing them at
/// API list prices, reading only what a transcript gained, and adding it up for the panel and MCP.
@MainActor
@Suite("Claude Code usage")
struct ClaudeUsageTests {
    init() {
        Prefs.registerDefaults()
        UserDefaults.standard.set("en", forKey: Prefs.language)
    }

    private func reply(id: String = "msg_1", request: String = "req_1", model: String = "claude-opus-5-5",
                       at date: Date = Date(), input: Int = 10, output: Int = 50, write5m: Int = 100, write1h: Int = 200,
                       read: Int = 1000, speed: String = "standard", content: String = #"[{"type":"text","text":"hi"}]"#,
                       cwd: String = "/Users/x/Developer/nabiz", session: String = "s1") -> String {
        let stamp = date.formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true))
        return #"{"parentUuid":"p","isSidechain":false,"message":{"model":"\#(model)","id":"\#(id)","type":"message","role":"assistant","content":\#(content),"stop_reason":null,"usage":{"input_tokens":\#(input),"cache_creation_input_tokens":\#(write5m + write1h),"cache_read_input_tokens":\#(read),"output_tokens":\#(output),"cache_creation":{"ephemeral_1h_input_tokens":\#(write1h),"ephemeral_5m_input_tokens":\#(write5m)},"speed":"\#(speed)"}},"requestId":"\#(request)","type":"assistant","uuid":"u","timestamp":"\#(stamp)","cwd":"\#(cwd)","sessionId":"\#(session)"}"#
    }

    private let prompt = #"{"parentUuid":"p","isSidechain":false,"message":{"role":"user","content":[{"type":"tool_result","content":"\"usage\":{ \"type\":\"assistant\""}]},"type":"user","timestamp":"2026-11-28T20:51:04.986Z"}"#

    // MARK: Parsing

    @Test func readsAReply() throws {
        let entry = try #require(ClaudeUsage.entry(Data(reply().utf8)))
        #expect(entry.key == "msg_1:req_1")
        #expect(entry.model == "claude-opus-5-5")
        #expect(entry.tokens == ClaudeTokens(input: 10, output: 50, cacheWrite5m: 100, cacheWrite1h: 200, cacheRead: 1000, replies: 1))
        #expect(entry.sessionID == "s1")
        #expect(entry.cwd == "/Users/x/Developer/nabiz")
    }

    @Test func skipsWhatIsNotAReply() {
        #expect(ClaudeUsage.entry(Data(prompt.utf8)) == nil)
        #expect(ClaudeUsage.entry(Data(reply(model: "<synthetic>").utf8)) == nil)
        #expect(ClaudeUsage.entry(Data(reply(input: 0, output: 0, write5m: 0, write1h: 0, read: 0).utf8)) == nil)
        #expect(ClaudeUsage.entry(Data("{\"type\":\"assistant\"".utf8)) == nil)
    }

    @Test func marksLongPromptsAndFastMode() throws {
        let long = try #require(ClaudeUsage.entry(Data(reply(model: "claude-haiku-5-5", read: 150_000).utf8)))
        #expect(long.model == "claude-haiku-5-5#long")
        let short = try #require(ClaudeUsage.entry(Data(reply(model: "claude-haiku-5-5", read: 1000).utf8)))
        #expect(short.model == "claude-haiku-5-5")
        let fast = try #require(ClaudeUsage.entry(Data(reply(speed: "fast").utf8)))
        #expect(fast.model == "claude-opus-5-5#fast")
    }

    @Test func leavesTheContentOutBeforeParsing() throws {
        // Brackets and escaped quotes inside the text must not end the content early.
        let tricky = #"[{"type":"text","text":"a \"]}\" [ { \\"},{"type":"tool_use","id":"toulu_1","input":{"model":"x","usage":{}}}]"#
        let line = reply(content: tricky)
        let data = Data(line.utf8)
        let cut = try #require(data.withUnsafeBytes { ClaudeUsage.usageLine($0.baseAddress!, data.count) })
        #expect(String(decoding: cut, as: UTF8.self).contains(#""content":[]"#))
        #expect(ClaudeUsage.entry(cut) == ClaudeUsage.entry(data))
        let other = Data(prompt.utf8)
        #expect(other.withUnsafeBytes { ClaudeUsage.usageLine($0.baseAddress!, other.count) } == nil)
        let record = Data(#"{"type":"api-request","sessionId":"s","body":{"usage":{"input_tokens":1}}}"#.utf8)
        #expect(record.withUnsafeBytes { ClaudeUsage.usageLine($0.baseAddress!, record.count) } == nil)
    }

    @Test func findsTheReplyKeyWithoutParsing() {
        let data = Data(reply(id: "msg_abc", request: "req_xyz").utf8)
        #expect(data.withUnsafeBytes { ClaudeUsage.quickKey($0.baseAddress!, data.count) } == "msg_abc:req_xyz")
    }

    // MARK: Prices

    @Test func pricesFollowTheModel() throws {
        let million = ClaudeTokens(input: 1_000_000)
        #expect(ClaudePricing.cost(million, model: "claude-opus-5-5") == 4)
        #expect(ClaudePricing.cost(million, model: "claude-opus-5") == 5)
        #expect(ClaudePricing.cost(million, model: "claude-fable-5-2") == 8)
        #expect(ClaudePricing.cost(million, model: "claude-sonnet-4-6") == 3)
        #expect(ClaudePricing.cost(million, model: "claude-sonnet-4-5-20250929#long") == 6)
        #expect(ClaudePricing.cost(million, model: "claude-opus-5-5#fast") == 8)
        #expect(ClaudePricing.cost(million, model: "claude-3-5-haiku-20241022") == 0.8)
        #expect(ClaudePricing.cost(million, model: "claude-opus-9") == nil)
        let opus = try #require(ClaudePricing.rates("claude-opus-5-5"))
        #expect(opus.cacheRead == 0.20 && opus.cacheWrite5m == 5 && opus.cacheWrite1h == 8 && opus.output == 20)
        let mixed = ClaudeTokens(input: 1_000_000, output: 1_000_000, cacheWrite5m: 1_000_000, cacheWrite1h: 1_000_000, cacheRead: 1_000_000)
        #expect(ClaudePricing.cost(mixed, model: "claude-opus-5-5") == 4 + 20 + 5 + 8 + 0.2)
    }

    // MARK: Reading transcripts

    private func folder() throws -> String {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("nabiz-usage-\(UUID().uuidString)").path
        try FileManager.default.createDirectory(atPath: dir + "/projects/-Users-x-nabiz/s1/subagents", withIntermediateDirectories: true)
        return dir
    }

    private func append(_ path: String, _ text: String) throws {
        if !FileManager.default.fileExists(atPath: path) { FileManager.default.createFile(atPath: path, contents: nil) }
        let handle = try #require(FileHandle(forWritingAtPath: path))
        try handle.seekToEnd()
        try handle.write(contentsOf: Data(text.utf8))
        try handle.close()
    }

    @Test func countsEachReplyOnceAndReadsOnlyWhatWasAdded() throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(atPath: dir) }
        let path = dir + "/projects/-Users-x-nabiz/s1.jsonl"
        // A reply written in two lines (one per part), a prompt, and a line still being written.
        try append(path, reply() + "\n" + reply() + "\n" + prompt + "\n" + reply(id: "msg_2", request: "req_2"))
        var files: [String: ClaudeUsageFile] = [:]
        #expect(ClaudeUsage.update(&files, dirs: [dir]))
        #expect(files[path]?.slots.values.flatMap(\.values).reduce(0) { $0 + $1.replies } == 1)

        // The half-written line is finished, and its copy follows: one more reply.
        try append(path, "\n" + reply(id: "msg_2", request: "req_2") + "\n")
        #expect(ClaudeUsage.update(&files, dirs: [dir]))
        let records = ClaudeUsage.records(files, dirs: [dir])
        #expect(ClaudeUsage.total(records, from: .distantPast).tokens.replies == 2)
        #expect(records.allSatisfy { $0.project == "nabiz" && $0.sessionID == "s1" && $0.folder == dir })

        // Nothing new: nothing changes.
        #expect(!ClaudeUsage.update(&files, dirs: [dir]))
    }

    @Test func subagentsCountTowardTheirSession() throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(atPath: dir) }
        try append(dir + "/projects/-Users-x-nabiz/s1.jsonl", reply() + "\n")
        try append(dir + "/projects/-Users-x-nabiz/s1/subagents/agent-a1.jsonl", reply(id: "msg_9", request: "req_9", model: "claude-haiku-5-5") + "\n")
        var files: [String: ClaudeUsageFile] = [:]
        _ = ClaudeUsage.update(&files, dirs: [dir])
        let store = ClaudeUsage.records(files, dirs: [dir])
        #expect(ClaudeUsage.grouped(store, from: .distantPast) { $0.sessionID }.first?.total.tokens.replies == 2)
        #expect(Set(store.map(\.model)) == ["claude-opus-5-5", "claude-haiku-5-5"])
    }

    @Test func aRewrittenTranscriptIsReadAgainAndOldOnesGo() throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(atPath: dir) }
        let path = dir + "/projects/-Users-x-nabiz/s1.jsonl"
        try append(path, reply() + "\n" + reply(id: "msg_2", request: "req_2") + "\n")
        var files: [String: ClaudeUsageFile] = [:]
        _ = ClaudeUsage.update(&files, dirs: [dir])
        // Shorter than what was read: start over.
        try Data((reply(id: "msg_3", request: "req_3") + "\n").utf8).write(to: URL(fileURLWithPath: path))
        _ = ClaudeUsage.update(&files, dirs: [dir])
        #expect(ClaudeUsage.total(ClaudeUsage.records(files, dirs: [dir]), from: .distantPast).tokens.replies == 1)
        // Untouched for longer than the window: dropped.
        let old = Date().addingTimeInterval(-Double(ClaudeUsage.days + 1) * 86_400)
        try FileManager.default.setAttributes([.modificationDate: old], ofItemAtPath: path)
        #expect(ClaudeUsage.update(&files, dirs: [dir]))
        #expect(files.isEmpty)
    }

    @Test func aQuickFirstLookLeavesOlderTranscriptsForLater() throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(atPath: dir) }
        let new = dir + "/projects/-Users-x-nabiz/s1.jsonl"
        let older = dir + "/projects/-Users-x-nabiz/s2.jsonl"
        try append(new, reply() + "\n")
        try append(older, reply(id: "msg_2", request: "req_2", at: Date().addingTimeInterval(-5 * 86_400), session: "s2") + "\n")
        try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-5 * 86_400)], ofItemAtPath: older)
        var files: [String: ClaudeUsageFile] = [:]
        _ = ClaudeUsage.update(&files, dirs: [dir], changedSince: Date().addingTimeInterval(-86_400))
        #expect(files.keys.sorted() == [new])
        _ = ClaudeUsage.update(&files, dirs: [dir])
        #expect(files.keys.sorted() == [new, older])
    }

    @Test func oldRepliesInALiveTranscriptAreLeftOut() throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(atPath: dir) }
        let path = dir + "/projects/-Users-x-nabiz/s1.jsonl"
        try append(path, reply(at: Date().addingTimeInterval(-40 * 86_400)) + "\n" + reply(id: "msg_2", request: "req_2") + "\n")
        var files: [String: ClaudeUsageFile] = [:]
        _ = ClaudeUsage.update(&files, dirs: [dir])
        #expect(ClaudeUsage.total(ClaudeUsage.records(files, dirs: [dir]), from: .distantPast).tokens.replies == 1)
    }

    // MARK: Adding up and words

    private func record(_ start: Date, cost: Double, model: String = "claude-opus-5-5", project: String = "nabiz",
                        session: String = "s1") -> ClaudeUsageRecord {
        ClaudeUsageRecord(start: start, model: model, total: ClaudeUsageTotal(tokens: ClaudeTokens(input: Int(cost * 1000), replies: 1), cost: cost),
                          sessionID: session, project: project, folder: "/Users/x/.claude")
    }

    @Test func addsUpByDayAndGroup() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Istanbul") ?? .current
        let now = Date(timeIntervalSince1970: 1_795_900_000)
        let today = calendar.startOfDay(for: now)
        let records = [record(today.addingTimeInterval(60), cost: 2), record(today.addingTimeInterval(-60), cost: 3, project: "finqt", session: "s2"),
                       record(today.addingTimeInterval(120), cost: 5, project: "finqt", session: "s3")]
        let days = ClaudeUsage.byDay(records, count: 2, now: now, calendar: calendar)
        #expect(days.map(\.total.cost) == [3, 7])
        #expect(ClaudeUsage.grouped(records, from: .distantPast) { $0.project }.map(\.name) == ["finqt", "nabiz"])
        let report = ClaudeUsageReport.object(records, days: 2, project: "fin", now: now, calendar: calendar)
        #expect((report["today"] as? [String: Any])?["replies"] as? Int == 1)
        #expect((report["total"] as? [String: Any])?["replies"] as? Int == 2)
        #expect((report["by_project"] as? [[String: Any]])?.map { $0["project"] as? String } == ["finqt"])
        #expect((report["by_day"] as? [[String: Any]])?.count == 2)
    }

    @Test func splitsEachDayByModelForTheChart() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Istanbul") ?? .current
        let now = Date(timeIntervalSince1970: 1_795_900_000)
        let today = calendar.startOfDay(for: now)
        let records = [record(today.addingTimeInterval(60), cost: 2), record(today.addingTimeInterval(120), cost: 5, model: "claude-sonnet-4-5"),
                       record(today.addingTimeInterval(180), cost: 1), record(today.addingTimeInterval(-60), cost: 3),
                       // Older than the chart: left out.
                       record(today.addingTimeInterval(-10 * 86_400), cost: 9)]
        let days = ClaudeUsage.daily(records, count: 3, now: now, calendar: calendar)
        #expect(days.map(\.day) == [-2, -1, 0].compactMap { calendar.date(byAdding: .day, value: $0, to: today) })
        #expect(days.map(\.total.cost) == [0, 3, 8])
        #expect(days[2].models.map(\.name) == ["Sonnet 4.5", "Opus 5.5"])
        #expect(days[2].models.map(\.total.cost) == [5, 3])
        #expect(days[0].models.isEmpty)
        #expect(ClaudeUsage.daily(records, count: 0, now: now, calendar: calendar).isEmpty)
    }

    @Test func namesProjectsAndModels() {
        #expect(ClaudeUsage.project("/Users/x/Developer/nabiz/.claude/worktrees/fix-it") == "nabiz")
        #expect(ClaudeUsage.project("/Users/x/Developer/nabiz") == "nabiz")
        #expect(ClaudeUsage.project(NSHomeDirectory()) == "~")
        #expect(ClaudeUsage.project(nil) == "No folder")
        #expect(ClaudeUsage.modelName("claude-opus-5-5") == "Opus 5.5")
        #expect(ClaudeUsage.modelName("claude-fable-5-2#fast") == "Fable 5.2 fast")
        #expect(ClaudeUsage.modelName("claude-3-5-haiku-20241022") == "Haiku 3.5")
        #expect(ClaudeUsage.modelName("claude-sonnet-4-5-20250929#long") == "Sonnet 4.5")
    }

    @Test func aModelsOwnLimitCountsOnlyThatModel() {
        let weekly = AILimit(id: "claude.weekly.weekly_all", label: "Weekly", used: 0.5, resetsAt: nil)
        let fable = AILimit(id: "claude.weekly.weekly_model.claude-fable-5", label: "Fable", used: 0.1, resetsAt: nil)
        let opus = AILimit(id: "claude.seven_day_opus", label: "Weekly", used: 0.1, resetsAt: nil)
        #expect(ClaudeUsage.family(of: weekly) == nil)
        #expect(ClaudeUsage.family(of: fable) == "fable")
        #expect(ClaudeUsage.family(of: opus) == "opus")
    }

    @Test func numbersReadPlainly() {
        #expect(ClaudeUsage.tokensText(18_400_000) == "18.4M tokens")
        #expect(ClaudeUsage.tokensText(920_400) == "920K tokens")
        #expect(ClaudeUsage.tokensText(2_100_000_000) == "2.1B tokens")
        #expect(ClaudeUsage.dollars(42.1) == "$42.10")
        #expect(ClaudeUsage.dollars(1234.6) == "$1,235")
        #expect(ClaudeUsage.dollars(0.001) == "<$0.01")
        UserDefaults.standard.set("tr", forKey: Prefs.language)
        #expect(ClaudeUsage.tokensText(18_400_000) == "18,4 M token")
        #expect(ClaudeUsage.dollars(42.1) == "42,10 $")
        UserDefaults.standard.set("en", forKey: Prefs.language)
    }

    @Test func closedHeaderAddsTodaysCostUnlessSomeoneWaits() {
        var busy = ClaudeSession(pid: 1, configDir: "/Users/x/.claude", cwd: "/Users/x/a")
        busy.status = .busy
        var waiting = busy
        waiting.status = .waiting
        let today = ClaudeUsageTotal(tokens: ClaudeTokens(input: 10), cost: 42.1)
        #expect(ClaudeSessionSection.summary([busy], today: today).text == "1 working · $42.10 today")
        #expect(ClaudeSessionSection.summary([], today: today).text == "$42.10 today")
        let wait = ClaudeSessionSection.summary([waiting], today: today)
        #expect(wait.text == "1 waiting" && wait.attention)
    }
}
