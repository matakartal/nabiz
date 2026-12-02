// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation
import Testing
@testable import Nabiz

/// Resuming or forking a Claude Code session starts a new transcript that repeats the earlier session's replies under
/// their old session id: those are counted once, in their own transcript. And a second account's folder name never
/// makes a limit look like a single model's.
@MainActor
@Suite("Claude Code usage: copied replies")
struct ClaudeUsageCopiesTests {
    init() {
        Prefs.registerDefaults()
        UserDefaults.standard.set("en", forKey: Prefs.language)
    }

    private let original = "c0e61780-2a3c-4d4e-a3c3-c33ad2126d1f"
    private let fork = "367757d6-455b-45cb-9530-b8bc9291a461"

    private func reply(id: String, session: String, output: Int = 50) -> String {
        let stamp = Date().formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true))
        return #"{"message":{"model":"claude-opus-5-5","id":"\#(id)","type":"message","role":"assistant","content":[],"usage":{"input_tokens":10,"cache_creation_input_tokens":0,"cache_read_input_tokens":0,"output_tokens":\#(output)}},"requestId":"req_\#(id)","type":"assistant","uuid":"u","timestamp":"\#(stamp)","cwd":"/Users/x/nabiz","sessionId":"\#(session)"}"#
    }

    private func folder() throws -> String {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("nabiz-copies-\(UUID().uuidString)").path
        try FileManager.default.createDirectory(atPath: dir + "/projects/-Users-x-nabiz", withIntermediateDirectories: true)
        return dir
    }

    @Test func aForkedSessionCountsOnlyItsOwnReplies() throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(atPath: dir) }
        let project = dir + "/projects/-Users-x-nabiz/"
        try (reply(id: "msg_1", session: original) + "\n" + reply(id: "msg_2", session: original) + "\n")
            .write(toFile: project + original + ".jsonl", atomically: true, encoding: .utf8)
        // The fork repeats both earlier replies, then answers once itself.
        try (reply(id: "msg_1", session: original) + "\n" + reply(id: "msg_2", session: original) + "\n"
            + reply(id: "msg_3", session: fork) + "\n")
            .write(toFile: project + fork + ".jsonl", atomically: true, encoding: .utf8)
        var files: [String: ClaudeUsageFile] = [:]
        _ = ClaudeUsage.update(&files, dirs: [dir])
        let records = ClaudeUsage.records(files, dirs: [dir])
        #expect(ClaudeUsage.total(records, from: .distantPast).tokens.replies == 3)
        // Each session keeps its own replies, so the fork's cost isn't put on the session it came from.
        #expect(records.filter { $0.sessionID == original }.reduce(0) { $0 + $1.total.tokens.replies } == 2)
        #expect(records.filter { $0.sessionID == fork }.reduce(0) { $0 + $1.total.tokens.replies } == 1)
    }

    @Test func subagentTranscriptsKeepTheParentsSession() throws {
        #expect(ClaudeUsage.ownSession("/p/\(original).jsonl") == original)
        #expect(ClaudeUsage.ownSession("/p/\(original)/subagents/agent-a4c78b068457228f7.jsonl") == nil)
        #expect(ClaudeUsage.ownSession("/p/s1.jsonl") == nil)
        let entry = try #require(ClaudeUsage.entry(Data(reply(id: "msg_1", session: original).utf8)))
        #expect(!ClaudeUsage.isCopy(entry, session: nil))
        #expect(!ClaudeUsage.isCopy(entry, session: original))
        #expect(ClaudeUsage.isCopy(entry, session: fork))
    }

    @Test func aSecondAccountsFolderNameIsNotAModel() {
        let overall = AILimit(id: "claude:/Users/x/.claude-opus|claude.five_hour", label: "5-hour", used: 0.2, resetsAt: nil)
        #expect(ClaudeUsage.family(of: overall) == nil)
        let opus = AILimit(id: "claude:/Users/x/.claude-work|claude.seven_day_opus", label: "Opus", used: 0.2, resetsAt: nil)
        #expect(ClaudeUsage.family(of: opus) == "opus")
        #expect(ClaudeUsage.family(of: AILimit(id: "claude.seven_day_sonnet", label: "Sonnet", used: 0, resetsAt: nil)) == "sonnet")
    }
}

/// A reply written into a second transcript of the same session (a subagent repeating its parent, a session moved
/// to another project folder) is counted once; a transcript rewritten from the start still counts its own replies.
@MainActor
@Suite("Claude Code usage: same-session copies")
struct ClaudeUsageSameSessionTests {
    private let session = "c0e61780-2a3c-4d4e-a3c3-c33ad2126d1f"

    private func reply(_ id: String) -> String {
        let stamp = Date().formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true))
        return #"{"message":{"model":"claude-opus-5-5","id":"\#(id)","type":"message","role":"assistant","content":[],"usage":{"input_tokens":10,"cache_creation_input_tokens":0,"cache_read_input_tokens":0,"output_tokens":50}},"requestId":"req_\#(id)","type":"assistant","uuid":"u","timestamp":"\#(stamp)","cwd":"/Users/x/nabiz","sessionId":"\#(session)"}"#
    }

    private func replies(_ files: [String: ClaudeUsageFile], _ dir: String) -> Int {
        ClaudeUsage.total(ClaudeUsage.records(files, dirs: [dir]), from: .distantPast).tokens.replies
    }

    @Test func aReplyInTwoTranscriptsOfOneSessionCountsOnce() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("nabiz-same-\(UUID().uuidString)").path
        defer { try? FileManager.default.removeItem(atPath: dir) }
        let first = dir + "/projects/-Users-x-nabiz/"
        let moved = dir + "/projects/-Users-x-nabiz-worktree/"
        try FileManager.default.createDirectory(atPath: first + session + "/subagents", withIntermediateDirectories: true)
        try FileManager.default.createDirectory(atPath: moved, withIntermediateDirectories: true)
        try (reply("msg_1") + "\n" + reply("msg_2") + "\n").write(toFile: first + session + ".jsonl", atomically: true, encoding: .utf8)
        var files: [String: ClaudeUsageFile] = [:]
        _ = ClaudeUsage.update(&files, dirs: [dir])
        #expect(replies(files, dir) == 2)
        // Read in a later reading: a subagent repeating its parent's reply, and the session in another folder.
        try (reply("msg_1") + "\n" + reply("msg_3") + "\n")
            .write(toFile: first + session + "/subagents/agent-a4c78b068457228f7.jsonl", atomically: true, encoding: .utf8)
        try (reply("msg_2") + "\n" + reply("msg_4") + "\n").write(toFile: moved + session + ".jsonl", atomically: true, encoding: .utf8)
        _ = ClaudeUsage.update(&files, dirs: [dir])
        #expect(replies(files, dir) == 4)
        // The first transcript rewritten shorter: its own reply still counts.
        try (reply("msg_1") + "\n").write(toFile: first + session + ".jsonl", atomically: true, encoding: .utf8)
        _ = ClaudeUsage.update(&files, dirs: [dir])
        #expect(replies(files, dir) == 3)
    }

    @Test func theHashIsStable() {
        #expect(ClaudeUsage.keyHash("msg_1:req_msg_1") == ClaudeUsage.keyHash("msg_1:req_msg_1"))
        #expect(ClaudeUsage.keyHash("") == 0xcbf2_9ce4_8422_2325)
    }
}
