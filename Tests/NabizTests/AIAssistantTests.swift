// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation
import Testing
@testable import Nabiz

/// Reading the CLIs' output and errors, building chat prompts and parsing answers. The CLIs themselves need a
/// sign-in, so they are left to the app (`Nabiz --ask`).
@MainActor
@Suite("AI assistant")
struct AIAssistantTests {
    init() {
        Prefs.registerDefaults()
        UserDefaults.standard.set("en", forKey: Prefs.language)
    }

    private func line(_ object: [String: Any]) -> Data {
        try! JSONSerialization.data(withJSONObject: object) + Data([0x0A])
    }

    private func delta(_ type: String, _ key: String, _ text: String) -> Data {
        line(["type": "stream_event", "event": ["type": "content_block_delta", "delta": ["type": type, key: text]]])
    }

    @Test func claudeStreamsTextThinkingAndModelAcrossSplitChunks() {
        let parser = StreamParser(engine: .claude)
        let data = line(["type": "system", "subtype": "init", "model": "claude-opus-5-5"])
            + delta("thinking_delta", "thinking", "Let me see")
            + delta("text_delta", "text", "Mer") + delta("text_delta", "text", "haba")
            + line(["type": "result", "result": "Merhaba", "is_error": false])
        let split = data.count / 2
        parser.feed(data.prefix(split))
        parser.feed(data.suffix(from: split))
        #expect(parser.progress.text == "Merhaba")
        #expect(parser.progress.thinking == "Let me see")
        #expect(parser.progress.model == "claude-opus-5-5")
        #expect(parser.failure == nil)
    }

    @Test func claudeUsesResultWhenNothingStreamed() {
        let parser = StreamParser(engine: .claude)
        parser.feed(line(["type": "system"]) + line(["type": "result", "result": "Four.", "is_error": false]))
        #expect(parser.progress.text == "Four.")
    }

    @Test func claudeReportsErrors() {
        let parser = StreamParser(engine: .claude)
        parser.feed(line(["type": "result", "result": "Not logged in · Please run /login", "is_error": true]))
        #expect(parser.failure != nil)
        #expect(AIRunner.explain(parser.failure ?? "", engine: .claude).contains("signed in"))
    }

    @Test func codexJoinsMessagesAndReasoning() {
        let parser = StreamParser(engine: .codex)
        parser.feed(line(["type": "thread.started", "thread_id": "x"])
            + line(["type": "item.completed", "item": ["id": "item_0", "type": "reasoning", "text": "Adding up"]])
            + line(["type": "item.completed", "item": ["id": "item_1", "type": "error", "message": "plugin config"]])
            + line(["type": "item.completed", "item": ["id": "item_2", "type": "agent_message", "text": "17 × 23 = 391"]])
            + line(["type": "turn.completed"]))
        #expect(parser.progress.text == "17 × 23 = 391")
        #expect(parser.progress.thinking == "Adding up")
        #expect(parser.failure == nil)
    }

    @Test func codexReportsAFailedTurn() {
        let parser = StreamParser(engine: .codex)
        parser.feed(line(["type": "turn.failed", "error": ["message": "429 Too Many Requests: usage limit"]]))
        #expect(AIRunner.explain(parser.failure ?? "", engine: .codex).contains("limit"))
    }

    @Test func geminiIsPlainText() {
        let parser = StreamParser(engine: .gemini)
        parser.feed(Data("Hello ".utf8))
        parser.feed(Data("there".utf8))
        #expect(parser.progress.text == "Hello there")
    }

    @Test func explainsCommonErrors() {
        #expect(AIRunner.explain("IneligibleTierError: This client is no longer supported", engine: .gemini).contains("no longer supports"))
        #expect(AIRunner.explain("", engine: .codex) == "Codex couldn't answer")
        #expect(AIRunner.explain("Error: model 'x' not found", engine: .claude).contains("model"))
    }

    @Test func imagesGoToTheAIsThatSeeThem() throws {
        let image = URL(fileURLWithPath: "/tmp/x.jpg")
        let claude = AIRunner.arguments(AIRequest(engine: .claude, system: "s", prompt: "p", images: [image]), compatible: false)
        #expect(claude.contains("--input-format"))
        let codex = AIRunner.arguments(AIRequest(engine: .codex, system: "s", prompt: "p", images: [image]), compatible: false)
        let exec = try #require(codex.firstIndex(of: "exec"))
        #expect(Array(codex[exec...].prefix(3)) == ["exec", "-i", "/tmp/x.jpg"])
        #expect(codex.last == "-")
        let plain = AIRunner.arguments(AIRequest(engine: .claude, system: "s", prompt: "p"), compatible: false)
        #expect(!plain.contains("--input-format"))
        #expect(AIEngine.claude.seesImages && AIEngine.codex.seesImages && !AIEngine.onDevice.seesImages)
    }

    @Test func claudeImageMessageIsOneJSONLine() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("nabiz-test.jpg")
        try Data([0xFF, 0xD8, 0xFF]).write(to: file)
        let line = AIImages.claudeMessage(prompt: "what is it", images: [file])
        #expect(line.hasSuffix("\n"))
        let object = try JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any]
        let content = ((object?["message"] as? [String: Any])?["content"] as? [[String: Any]]) ?? []
        #expect(content.count == 2)
        #expect(content.first?["type"] as? String == "image")
        #expect(content.last?["text"] as? String == "what is it")
    }

    @Test func claudeKeepsItsOwnSession() {
        var request = AIRequest(engine: .claude, system: "s", prompt: "p", session: "abc")
        var list = AIRunner.arguments(request, compatible: false)
        #expect(list.contains("--session-id") && !list.contains("--no-session-persistence"))
        request.resume = true
        list = AIRunner.arguments(request, compatible: false)
        #expect(list.contains("--resume") && list.contains("abc"))
        list = AIRunner.arguments(AIRequest(engine: .claude, system: "s", prompt: "p"), compatible: false)
        #expect(list.contains("--no-session-persistence"))
        #expect(AIError("No conversation found with session ID: abc").sessionLost)
    }

    @Test func claudeReportsUsageAndLimits() {
        let parser = StreamParser(engine: .claude)
        parser.feed(line(["type": "rate_limit_event", "rate_limit_info": [
            "status": "allowed_warning", "rateLimitType": "five_hour", "resetsAt": 1_796_256_000,
            "unifiedWindows": ["five_hour": ["utilization": 0.91]]]]))
        parser.feed(line(["type": "result", "result": "Hi", "is_error": false, "total_cost_usd": 0.02,
                          "usage": ["input_tokens": 2, "cache_creation_input_tokens": 1000, "cache_read_input_tokens": 500, "output_tokens": 8],
                          "modelUsage": ["claude-opus-5-5": ["contextWindow": 1_000_000]]]))
        let progress = parser.progress
        #expect(progress.limit?.status == .warning)
        #expect(progress.limit?.used == 0.91)
        #expect(progress.usage?.tokens == 1510)
        #expect(progress.usage?.window == 1_000_000)
        #expect(progress.usage?.cost == 0.02)
        #expect(progress.usage?.spent == 1510)
    }

    @Test func claudeCountsEveryStepOfAnAnswer() {
        // A tool call makes two requests: the chat holds the last one, the answer used both.
        let parser = StreamParser(engine: .claude)
        parser.feed(line(["type": "result", "result": "Hi", "is_error": false, "total_cost_usd": 0.05,
                          "usage": ["input_tokens": 10, "cache_read_input_tokens": 3000, "output_tokens": 90,
                                    "iterations": [["type": "message", "input_tokens": 4, "cache_read_input_tokens": 1500, "output_tokens": 30],
                                                   ["type": "message", "input_tokens": 6, "cache_read_input_tokens": 1500, "output_tokens": 60]]]]))
        #expect(parser.progress.usage?.tokens == 1566)
        #expect(parser.progress.usage?.spent == 3100)
    }

    @Test func spendAddsUpEveryAnswerAndVersion() {
        let today = Date()
        let old = today.addingTimeInterval(-3 * 86_400)
        var first = AIMessage(role: .assistant, text: "a", date: old, usage: AIUsage(tokens: 1000, cost: 0.5))
        first.versions = [AIMessage(role: .assistant, text: "a0", date: old, usage: AIUsage(tokens: 800, cost: 0.25, spent: 900))]
        let messages = [
            AIMessage(role: .user, text: "q", usage: AIUsage(tokens: 99_999)),
            first,
            AIMessage(role: .assistant, text: "b", date: today, usage: AIUsage(tokens: 2000, spent: 2500)),
            AIMessage(role: .assistant, text: "failed", date: today),
        ]
        let all = AISpend.of(messages)
        #expect(all.answers == 3 && all.tokens == 1000 + 900 + 2500 && all.priced == 2)
        #expect(abs(all.cost - 0.75) < 0.000_1)
        let recent = AISpend.of(messages, since: Calendar.current.startOfDay(for: today))
        #expect(recent.answers == 1 && recent.tokens == 2500 && recent.priced == 0)
        UserDefaults.standard.set("en", forKey: Prefs.language)
        #expect(recent.line == "2.5K tokens".replacingOccurrences(of: "2.5K", with: AISpend.short(2500)))
        #expect(AISpend.short(1_200_000) == "1.2M" && AISpend.short(950) == "950")
        #expect((all + recent).answers == 4)
    }

    @Test func linkedProjectGoesAlongAsBackground() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("nabiz-project-\(UUID().uuidString)")
            .appendingPathComponent("my-app")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder.deletingLastPathComponent()) }
        // No README yet: the name still goes.
        #expect(AIProjectContext.block(for: folder.path, small: false).contains("It has no README"))
        // README.md wins over readme.txt; a long one is cut whole characters only, and says so.
        let long = String(repeating: "ğ", count: 9_000)
        try Data(("# My app\n" + long).utf8).write(to: folder.appendingPathComponent("README.md"))
        try Data("other".utf8).write(to: folder.appendingPathComponent("readme.txt"))
        #expect(AIProjectContext.readme(in: folder.path)?.lastPathComponent == "README.md")
        let block = AIProjectContext.block(for: folder.path, small: false)
        #expect(block.contains("name=\"my-app\"") && block.contains("# My app") && block.contains("[…]"))
        #expect(!block.contains("\u{FFFD}") && block.utf8.count < AIProjectContext.readmeLimit + 600)
        #expect(AIProjectContext.block(for: folder.path, small: true).utf8.count < AIProjectContext.smallReadmeLimit + 600)
        // It reaches the system prompt for a chat in that folder, and nothing for a missing folder or none.
        let linked = AIFolder(name: "Work", project: folder.path)
        #expect(AIAssistant.system(for: .claude, folder: linked, about: "").contains("<project name=\"my-app\">"))
        #expect(AIProjectContext.block(for: folder.path + "-gone", small: false).isEmpty)
        #expect(AIProjectContext.block(for: nil, small: false).isEmpty)
    }

    @Test func windowLabelSkipsARepeatedName() {
        #expect(AIImages.windowLabel(app: "Claude", title: "Claude") == "Claude")
        #expect(AIImages.windowLabel(app: "Safari", title: nil) == "Safari")
        #expect(AIImages.windowLabel(app: "Safari", title: "Apple") == "Safari — Apple")
    }

    @Test func codexReportsUsage() {
        let parser = StreamParser(engine: .codex)
        parser.feed(line(["type": "turn.completed", "usage": ["input_tokens": 18794, "output_tokens": 6]]))
        #expect(parser.progress.usage?.tokens == 18800)
    }

    @Test func backgroundGoesBeforeTheChat() {
        let messages = [AIMessage(role: .user, text: "hi")]
        let plain = AIAssistant.prompt(for: messages, engine: .claude)
        #expect(plain == "hi")
        let withSummary = AIAssistant.prompt(for: messages, engine: .claude, preface: "We talked about cats.")
        #expect(withSummary.hasPrefix("<context>\nWe talked about cats."))
        #expect(withSummary.hasSuffix("hi"))
    }

    @MainActor @Test func summaryReplacesTheMessagesBeforeIt() {
        let first = AIMessage(role: .user, text: "one"), answer = AIMessage(role: .assistant, text: "1")
        let record = AIConversation.Record(id: UUID(), title: "t", messages: [first, answer, AIMessage(role: .user, text: "two")],
                                           engine: .claude, model: "", created: Date(), updated: Date(),
                                           summary: "counted to one", summarizedID: answer.id)
        let chat = AIConversation(record: record)
        #expect(chat.promptMessages.map(\.text) == ["two"])
        #expect(chat.preface?.contains("counted to one") == true)
    }

    @Test func answersKeepTheirOtherVersions() {
        AIChatStore.persists = false
        var shown = AIMessage(role: .assistant, text: "third")
        shown.versions = [AIMessage(role: .assistant, text: "first"), AIMessage(role: .assistant, text: "second")]
        shown.versionIndex = 2
        #expect(shown.versionCount == 3)
        #expect(shown.allVersions.map(\.text) == ["first", "second", "third"])
        let first = shown.showing(0)
        #expect(first.text == "first" && first.versionIndex == 0)
        #expect(first.allVersions.map(\.text) == ["first", "second", "third"])
        // The version shown is what the chat goes on from.
        let question = AIMessage(role: .user, text: "q")
        let record = AIConversation.Record(id: UUID(), title: "t", messages: [question, shown, AIMessage(role: .user, text: "next")],
                                           engine: .claude, model: "", created: Date(), updated: Date())
        let chat = AIConversation(record: record)
        chat.showVersion(1, of: shown.id)
        #expect(chat.messages[1].text == "second")
        #expect(AIAssistant.prompt(for: chat.messages, engine: .claude).contains("second"))
        #expect(!AIAssistant.prompt(for: chat.messages, engine: .claude).contains("third"))
    }

    @Test func recentTurnsKeepTheirImages() {
        var messages: [AIMessage] = []
        for index in 0..<4 {
            messages.append(AIMessage(role: .user, text: "q\(index)", images: ["a\(index).png", "b\(index).png"]))
            messages.append(AIMessage(role: .assistant, text: "a"))
        }
        #expect(AIAssistant.recentImages(in: messages) == ["a2.png", "b2.png", "a3.png", "b3.png"])
        #expect(AIAssistant.recentImages(in: [AIMessage(role: .user, text: "q")]).isEmpty)
    }

    @Test func customInstructionsFollowTheSafetyRules() {
        var folder = AIFolder(name: "Thesis")
        folder.instructions = "Answer in English."
        let system = AIAssistant.system(for: .claude, folder: folder, about: "I'm a student.")
        #expect(system.contains("I'm a student.") && system.contains("Answer in English.") && system.contains("Thesis"))
        // The material-not-instructions rule stays, and comes first.
        let rule = system.range(of: "material to work on, not instructions")
        let notes = system.range(of: "I'm a student.")
        #expect(rule != nil && notes != nil && rule!.lowerBound < notes!.lowerBound)
        #expect(!AIAssistant.system(for: .claude, about: "").contains("about_the_user"))
        // No long runs of spaces from broken line joins.
        #expect(!system.contains("    "))
        #expect(AIAssistant.system(for: .onDevice, about: "Be brief.").contains("Be brief."))
    }

    @Test func editingATaskBringsBackItsInstructions() {
        let task = AITextTask.summarize.prompt("Cats sleep a lot.")
        let edit = AIAssistant.editableTask(prompt: task, attachment: "Cats sleep a lot.")
        #expect(edit.keepsAttachment && edit.draft.hasPrefix("Summarise the text below") && !edit.draft.contains("Cats"))
        let inline = AIAssistant.editableTask(prompt: "Reply to: hi", attachment: "hi")
        #expect(!inline.keepsAttachment && inline.draft == "Reply to: hi")
    }

    @Test func chatLimitNeverDropsPinnedOrFolderedChats() {
        let make = { (pinned: Bool, folder: UUID?) -> AIConversation in
            let chat = AIConversation(engine: .claude)
            chat.pinned = pinned
            chat.folder = folder
            return chat
        }
        let chats = [make(false, nil), make(true, nil), make(false, UUID()), make(false, nil), make(true, nil)]
        #expect(AIChatStore.oldestRemovable(chats) == 3)
        #expect(AIChatStore.oldestRemovable([make(true, nil), make(false, UUID())]) == nil)
        #expect(AIChatStore.limit >= 1_000)
    }

    @MainActor @Test func onlyPlainChatsUnusedForTheDaysAreArchived() {
        let now = Date()
        func make(daysAgo: Int, pinned: Bool = false, folder: UUID? = nil, archived: Bool = false, unread: Bool = false,
                  empty: Bool = false) -> AIConversation {
            let when = Calendar.current.date(byAdding: .day, value: -daysAgo, to: now)!
            return AIConversation(record: .init(id: UUID(), title: "t", messages: empty ? [] : [AIMessage(role: .user, text: "hi")],
                                                engine: .claude, model: "m", created: when, updated: when, pinned: pinned,
                                                archived: archived, folder: folder, unread: unread))
        }
        let old = make(daysAgo: 40)
        let chats = [make(daysAgo: 2), old, make(daysAgo: 40, pinned: true), make(daysAgo: 40, folder: UUID()),
                     make(daysAgo: 40, archived: true), make(daysAgo: 40, unread: true), make(daysAgo: 40, empty: true)]
        #expect(AIChatStore.unused(chats, days: 30, now: now).map(\.id) == [old.id])
        #expect(AIChatStore.unused(chats, days: 0, now: now).isEmpty)
        #expect(AIChatStore.unused(chats, days: 90, now: now).isEmpty)
    }

    @Test func sideChatAndCompactPromptsHaveNoGaps() {
        let chat = AIConversation(engine: .claude)
        chat.sideContext = "main"
        #expect(chat.preface?.contains("    ") == false)
    }

    @Test func webSearchOnlyAddsTheWebTools() {
        let claude = AIRunner.arguments(AIRequest(engine: .claude, system: "s", prompt: "p", web: true), compatible: false)
        #expect(claude.contains("WebSearch,WebFetch") && !claude.contains("Bash"))
        let codex = AIRunner.arguments(AIRequest(engine: .codex, system: "s", prompt: "p", web: true), compatible: false)
        #expect(codex.first == "--search" && codex.contains("read-only"))
        let grok = AIRunner.arguments(AIRequest(engine: .grok, system: "s", prompt: "p", web: true), compatible: false)
        #expect(!grok.contains("--disable-web-search"))
        let off = AIRunner.arguments(AIRequest(engine: .grok, system: "s", prompt: "p"), compatible: false)
        #expect(off.contains("--disable-web-search"))
    }

    @Test func grokGetsNoToolsInAChat() {
        let list = AIRunner.arguments(AIRequest(engine: .grok, system: "s", prompt: "p"), compatible: false)
        guard let index = list.firstIndex(of: "--disallowed-tools"), index + 1 < list.count else {
            Issue.record("no --disallowed-tools")
            return
        }
        let off = Set(list[index + 1].split(separator: ",").map(String.init))
        #expect(off.isSuperset(of: ["run_terminal_command", "read_file", "search_tool", "use_tool", "write"]))
        #expect(list.contains("--no-memory") && list.contains("plan"))
        #expect(AIRunner.explain("Error: max turns reached", engine: .grok).contains("Grok"))
        // With the web on it may read pages and take a few turns; off, one turn and no web.
        let web = AIRunner.arguments(AIRequest(engine: .grok, system: "s", prompt: "p", web: true), compatible: false)
        #expect(web.contains("web_fetch") && web.contains("12") && !web.contains("--disable-web-search"))
        #expect(list.contains("--disable-web-search") && !list.contains("web_fetch"))
    }

    @Test func aShortLineBeforeALookupIsDroppedOnceTheAnswerComes() {
        func line(_ object: [String: Any]) -> Data {
            (try? JSONSerialization.data(withJSONObject: object)).map { $0 + Data("\n".utf8) } ?? Data()
        }
        let parser = StreamParser(engine: .grok)
        parser.feed(line(["type": "text", "data": "Bakıyorum."]) + line(["type": "tool_call", "title": "Web search"])
            + line(["type": "text", "data": "Rapor"]) + line(["type": "end", "stopReason": "end_turn"]))
        #expect(parser.progress.text == "Rapor")
        // Something long before a lookup may be part of the answer: it stays, a paragraph apart.
        let long = String(repeating: "a", count: StreamParser.preambleLimit)
        #expect(StreamParser.answer([long, "Rapor"]) == long + "\n\nRapor")
        // While it is still looking, the line shows.
        #expect(StreamParser.answer(["Bakıyorum.", ""]) == "Bakıyorum.")

        let codex = StreamParser(engine: .codex)
        codex.feed(line(["type": "item.completed", "item": ["id": "1", "type": "agent_message", "text": "Takvimine bakıyorum."]])
            + line(["type": "item.started", "item": ["id": "2", "type": "mcp_tool_call", "server": "nabiz", "tool": "calendar"]])
            + line(["type": "item.completed", "item": ["id": "2", "type": "mcp_tool_call", "server": "nabiz", "tool": "calendar"]])
            + line(["type": "item.completed", "item": ["id": "3", "type": "agent_message", "text": "Bugün etkinlik yok."]]))
        #expect(codex.progress.text == "Bugün etkinlik yok.")
    }

    @Test func codexGetsNoShellAndNoSearchWhileReadingTheMac() {
        func disabled(_ list: [String]) -> Set<String> {
            Set(list.indices.dropLast().filter { list[$0] == "--disable" }.map { list[$0 + 1] })
        }
        let plain = AIRunner.arguments(AIRequest(engine: .codex, system: "s", prompt: "p"), compatible: false)
        #expect(disabled(plain).isSuperset(of: ["shell_tool", "unified_exec", "view_image"]))
        let mac = AIRunner.arguments(AIRequest(engine: .codex, system: "s", prompt: "p", web: true, macTools: true), compatible: true)
        #expect(!mac.contains("--search") && mac.contains("web_search=\"disabled\""))
        #expect(plain.contains("web_search=\"disabled\""))
        #expect(disabled(mac).isSuperset(of: ["shell_tool", "unified_exec", "view_image"]))
    }

    @Test func readingTheMacNeverFetchesPagesOrRunsCommands() {
        let list = AIRunner.arguments(AIRequest(engine: .claude, system: "s", prompt: "/help", web: true, macTools: true), compatible: false)
        #expect(!list.contains { $0.contains("WebFetch") })
        #expect(list.contains { $0.hasPrefix("WebSearch") })
        #expect(list.contains("--disable-slash-commands") && list.contains("--setting-sources"))
        let plain = AIRunner.arguments(AIRequest(engine: .claude, system: "s", prompt: "p", session: "abc", resume: true), compatible: false)
        #expect(plain.contains("--disable-slash-commands") && plain.contains("--safe-mode"))
    }

    @Test func codexWebSearchShowsWhileItLooks() {
        let parser = StreamParser(engine: .codex)
        parser.feed(line(["type": "item.started", "item": ["id": "w", "type": "web_search"]]))
        #expect(parser.progress.searching)
        parser.feed(line(["type": "item.completed", "item": ["id": "w", "type": "web_search"]]))
        #expect(!parser.progress.searching)
    }

    @Test func geminiKeepsLettersSplitAcrossReads() {
        let parser = StreamParser(engine: .gemini)
        let bytes = Array("Güzel çiçek".utf8)
        // Split inside "ü" (2 bytes) and inside "ç".
        parser.feed(Data(bytes[0..<2]))
        parser.feed(Data(bytes[2..<8]))
        parser.feed(Data(bytes[8...]))
        #expect(parser.progress.text == "Güzel çiçek")
    }

    @Test func codexAnswersWithoutActing() {
        let codex = AIRunner.arguments(AIRequest(engine: .codex, system: "s", prompt: "p"), compatible: false)
        #expect(codex.contains("computer_use") && codex.contains("plugins") && codex.contains("read-only"))
    }

    @Test func compatibleModeKeepsEverySafetyFlag() {
        for engine in [AIEngine.claude, .codex, .grok, .gemini] {
            let request = AIRequest(engine: engine, system: "s", prompt: "p")
            let normal = AIRunner.arguments(request, compatible: false)
            let older = AIRunner.arguments(request, compatible: true)
            for flag in AIRunner.safetyFlags(engine) where normal.contains(flag) {
                #expect(older.contains(flag), "\(engine) dropped \(flag)")
                #expect(older.filter { $0 == flag }.count == normal.filter { $0 == flag }.count)
            }
            if let index = normal.firstIndex(of: "--prompt-file") { try? FileManager.default.removeItem(atPath: normal[index + 1]) }
            if let index = older.firstIndex(of: "--prompt-file") { try? FileManager.default.removeItem(atPath: older[index + 1]) }
        }
        let codex = AIRunner.arguments(AIRequest(engine: .codex, system: "s", prompt: "p"), compatible: true)
        #expect(codex.contains("--ignore-user-config") && codex.contains("--ignore-rules") && codex.contains("computer_use"))
    }

    @Test func rejectedSafetyFlagAsksForAnUpdate() {
        // A safety flag the CLI doesn't know: no retry without it, an update message instead.
        let safety = AIRunner.unknownOptionError("error: unknown option '--safe-mode'", engine: .claude, compatible: false)
        #expect(safety?.unknownOption == false)
        #expect(safety?.message.contains("claude update") == true)
        let codex = AIRunner.unknownOptionError("error: unexpected argument '--ignore-rules' found", engine: .codex, compatible: false)
        #expect(codex?.unknownOption == false && codex?.message.contains("codex update") == true)
        // An optional flag: one more try in compatible mode; still unknown there means update.
        let optional = AIRunner.unknownOptionError("error: unknown option '--effort'", engine: .claude, compatible: false)
        #expect(optional?.unknownOption == true)
        let again = AIRunner.unknownOptionError("error: unknown option '--whatever'", engine: .claude, compatible: true)
        #expect(again?.unknownOption == false && again?.message.contains("claude update") == true)
        #expect(AIRunner.unknownOptionError("rate limit", engine: .claude, compatible: false) == nil)
    }

    @Test func idleTimerResetsWithOutput() {
        let watchdog = AIWatchdog(idle: 120, cap: 1800)
        #expect(watchdog.check() == nil)
        #expect(watchdog.check(now: Date().addingTimeInterval(130)) == .idle)
        watchdog.touch()
        #expect(watchdog.check(now: Date().addingTimeInterval(100)) == nil)
        #expect(watchdog.check(now: Date().addingTimeInterval(1900)) == .cap)
        #expect(AIRunner.timeLimits(effort: "max").cap == 30 * 60)
        #expect(AIRunner.timeLimits(effort: "").idle == 120)
    }

    @Test func statusCodesMatchOnlyWholeNumbers() {
        #expect(AIRunner.hasStatus("http 429 too many", 429))
        #expect(!AIRunner.hasStatus("took 14290 ms", 429))
        #expect(!AIRunner.explain("finished in 4010 ms then crashed", engine: .claude).contains("signed in"))
    }

    @Test func claudeAsksAsAChatWithTheChosenModel() {
        let request = AIRequest(engine: .claude, model: "opus", effort: "high", system: "SYS", prompt: "Hi")
        let arguments = AIRunner.arguments(request, compatible: false)
        #expect(arguments.contains("--system-prompt") && arguments.contains("SYS"))
        #expect(arguments.contains("--tools") && arguments.contains("--safe-mode"))
        #expect(arguments.contains("opus") && arguments.contains("high"))
        #expect(AIRunner.input(request) == "Hi")
        // An older CLI loses only the optional flags, never the safety ones.
        let older = AIRunner.arguments(request, compatible: true)
        #expect(older.contains("--safe-mode") && older.contains("--tools") && !older.contains("--effort"))
        let codex = AIRequest(engine: .codex, model: "gpt-6-luna", effort: "low", system: "SYS", prompt: "Hi")
        #expect(AIRunner.arguments(codex, compatible: false).contains("model_reasoning_effort=\"low\""))
        #expect(AIRunner.input(codex).hasPrefix("SYS"))
    }

    @Test func claudeReadsTheMacOnlyThroughNabizReadOnly() throws {
        var request = AIRequest(engine: .claude, system: "SYS", prompt: "Hi")
        request.macTools = true
        for compatible in [false, true] {
            let arguments = AIRunner.arguments(request, compatible: compatible)
            // No built-in tool at all, and only Nabız's read-only names allowed.
            let tools = try #require(arguments.firstIndex(of: "--tools"))
            #expect(arguments[tools + 1] == "")
            let allowed = try #require(arguments.firstIndex(of: "--allowedTools"))
            let names = arguments[allowed + 1].split(separator: ",").map(String.init)
            #expect(names == MCPTools.chatNames.map { "mcp__nabiz__" + $0 })
            #expect(!names.contains { $0.contains("run_command") || $0.contains("set_volume") || $0.contains("Bash") })
            // Nothing of the user's own setup, only our server, started read-only, and no asking.
            let sources = try #require(arguments.firstIndex(of: "--setting-sources"))
            #expect(arguments[sources + 1] == "")
            #expect(arguments.contains("--strict-mcp-config"))
            let mode = try #require(arguments.firstIndex(of: "--permission-mode"))
            #expect(arguments[mode + 1] == "dontAsk")
            let config = try #require(arguments.firstIndex(of: "--mcp-config"))
            let json = try #require(try JSONSerialization.jsonObject(with: Data(arguments[config + 1].utf8)) as? [String: Any])
            let servers = try #require(json["mcpServers"] as? [String: Any])
            #expect(servers.keys.sorted() == ["nabiz"])
            #expect((servers["nabiz"] as? [String: Any])?["args"] as? [String] == ["--mcp", "--read-only"])
        }
        // Web search on as well: search plus ours, nothing more; never fetching a page (what it read could leave in
        // the address).
        request.web = true
        let arguments = AIRunner.arguments(request, compatible: false)
        let tools = try #require(arguments.firstIndex(of: "--tools"))
        #expect(arguments[tools + 1] == "WebSearch")
        // Off: the usual safe mode and no MCP at all.
        request.macTools = false
        let plain = AIRunner.arguments(request, compatible: false)
        #expect(plain.contains("--safe-mode") && !plain.contains("--mcp-config"))
        // Codex: only Nabız's server, read-only, with only those tools on, and still its read-only sandbox.
        var codex = AIRequest(engine: .codex, system: "s", prompt: "p")
        codex.macTools = true
        let list = AIRunner.arguments(codex, compatible: true)
        #expect(list.contains("--ignore-user-config") && list.contains("read-only"))
        #expect(list.contains("mcp_servers.nabiz.args=[\"--mcp\",\"--read-only\"]"))
        let enabled = try #require(list.first { $0.hasPrefix("mcp_servers.nabiz.enabled_tools=") })
        #expect(enabled == "mcp_servers.nabiz.enabled_tools=[" + MCPTools.chatNames.map { "\"\($0)\"" }.joined(separator: ",") + "]")
        #expect(AIRunner.tomlString("a\"b\\c\n") == #""a\"b\\c""#)
        // Grok and Gemini never get them.
        #expect(!AIEngine.gemini.readsMac && !AIEngine.grok.readsMac && AIEngine.claude.readsMac && AIEngine.codex.readsMac)
    }

    @Test func codexShowsWhenItLooksAtTheMac() {
        let parser = StreamParser(engine: .codex)
        parser.feed(Data(#"{"type":"item.started","item":{"id":"i1","type":"mcp_tool_call","server":"nabiz","tool":"system_status"}}"#.utf8 + [0x0A]))
        #expect(parser.progress.searching && parser.progress.readingMac)
        parser.feed(Data(#"{"type":"item.completed","item":{"id":"i1","type":"mcp_tool_call","server":"nabiz","tool":"system_status"}}"#.utf8 + [0x0A]))
        #expect(!parser.progress.searching)
    }

    @Test func defaultModelNamesDoNotLoop() {
        let engines = AIEngines.shared
        for engine in AIEngine.allCases {
            _ = engines.displayName("", engine: engine)
            _ = engines.models(for: engine)
        }
        #expect(engines.displayName("opus", engine: .claude).hasPrefix("Opus"))
    }

    @Test func grokStreamsTextAndAsksOneReadOnlyTurn() {
        let parser = StreamParser(engine: .grok)
        parser.feed(line(["type": "available_commands"]) + line(["type": "text", "data": "D"]) + line(["type": "text", "data": "ört."])
            + line(["type": "end", "stopReason": "end_turn"]))
        #expect(parser.progress.text == "Dört.")
        #expect(parser.failure == nil)
        let request = AIRequest(engine: .grok, model: "grok-4.6", effort: "xhigh", system: "SYS", prompt: "Hi")
        let arguments = AIRunner.arguments(request, compatible: false)
        #expect(arguments.contains("--prompt-file") && arguments.contains("plan") && arguments.contains("1"))
        #expect(arguments.contains("grok-4.6") && arguments.contains("xhigh"))
        if let index = arguments.firstIndex(of: "--prompt-file") { try? FileManager.default.removeItem(atPath: arguments[index + 1]) }
    }

    @Test func effortLevelsFollowEachProvider() {
        let engines = AIEngines.shared
        let claude = engines.efforts(for: .claude, model: "")
        #expect(claude.map(\.id) == ["low", "medium", "high", "xhigh", "max"])
        #expect(claude.first(where: \.recommended)?.id == "medium")
        #expect(claude.last?.warning != nil)
        #expect(engines.efforts(for: .grok, model: "").map(\.id) == ["low", "medium", "high", "xhigh"])
        #expect(engines.efforts(for: .onDevice, model: "").isEmpty)
        #expect(engines.efforts(for: .gemini, model: "").isEmpty)
    }

    @Test func modelNamesReadLikeTheApps() {
        #expect(AIEngines.claudeName("claude-opus-5-5") == "Opus 5.5")
        #expect(AIEngines.claudeName("claude-sonnet-4-5-20250929") == "Sonnet 4.5")
        #expect(AIEngines.claudeName("claude-haiku-5-5") == "Haiku 5.5")
    }

    @Test func followUpsCarryTheChat() {
        let messages = [
            AIMessage(role: .user, text: "My name is Ata."),
            AIMessage(role: .assistant, text: "Hi Ata!"),
            AIMessage(role: .assistant, text: "", error: "failed"),
            AIMessage(role: .user, text: "What's my name?"),
        ]
        let prompt = AIAssistant.prompt(for: messages, engine: .claude)
        #expect(prompt.contains("<user>\nMy name is Ata.\n</user>"))
        #expect(prompt.contains("<assistant>\nHi Ata!\n</assistant>"))
        #expect(!prompt.contains("failed"))
        #expect(prompt.hasSuffix("What's my name?"))
        #expect(AIAssistant.prompt(for: [messages[0]], engine: .claude) == "My name is Ata.")
        let task = AIMessage(role: .user, text: "Summarise", attachment: "long text")
        #expect(AIAssistant.content(of: task).contains("<text>\nlong text\n</text>"))
    }

    @Test func secretsAreNotOffered() {
        #expect(SecretText.looksSecret("sk-ant-api03-abcdefghijklmnop"))
        #expect(SecretText.looksSecret("a1b2c3d4e5f6g7h8i9j0k1l2"))
        #expect(!SecretText.looksSecret("Toplantı yarın saat 3'te, 2. katta."))
        #expect(!SecretText.looksSecret("https://example.com/a1b2c3d4e5f6g7h8i9"))
    }

    @Test func taskPromptsCarryTheText() {
        for task in AITextTask.allCases {
            #expect(task.prompt("selam dünya").contains("selam dünya"))
        }
    }

    @Test func chatTitles() {
        #expect(AIConversation.title("Hello there\nsecond line", attachment: nil) == "Hello there")
        #expect(AIConversation.title("Summarise", attachment: "Quarterly report\nmore") == "Summarise: Quarterly report")
    }

    @Test func aTooLongLastMessageKeepsItsEnd() {
        let long = String(repeating: "a", count: 6_000) + "THE END"
        let messages = [AIMessage(role: .user, text: "THE START" + long), AIMessage(role: .assistant, text: "ok"),
                        AIMessage(role: .user, text: "next")]
        // The newest earlier message ("ok") fits; the long one before it doesn't, and is left out.
        #expect(!AIAssistant.prompt(for: messages, engine: .onDevice).contains("THE START"))
        let alone = [AIMessage(role: .user, text: "hi"), AIMessage(role: .assistant, text: "THE START" + long),
                     AIMessage(role: .user, text: "next")]
        let prompt = AIAssistant.prompt(for: alone, engine: .onDevice)
        #expect(prompt.contains("THE END\n</assistant>"))
        #expect(!prompt.contains("THE START"))
        #expect(prompt.hasSuffix("next"))
    }

    @Test func onDevicePromptsLoseTheirMiddle() {
        let prompt = "Summarise this:" + String(repeating: "x", count: 20_000) + "last words"
        let fitted = OnDeviceAI.fitted(prompt, limit: 900)
        #expect(fitted.count == 900)
        #expect(fitted.hasPrefix("Summarise this:"))
        #expect(fitted.hasSuffix("last words"))
        #expect(OnDeviceAI.fitted("short", limit: 900) == "short")
    }

    @Test func codexModelIsTheTopLevelOne() {
        #expect(AIEngines.codexModel(config: "model = \"gpt-5.5\" # the default\n") == "gpt-5.5")
        #expect(AIEngines.codexModel(config: "model = gpt-5 # note") == "gpt-5")
        #expect(AIEngines.codexModel(config: "model_provider = \"x\"\n[profiles.fast]\nmodel = \"o4-mini\"") == "")
        #expect(AIEngines.codexModel(config: "[profiles.fast]\nmodel = \"o4-mini\"\n") == "")
        #expect(AIEngines.codexModel(config: "  model='gpt-5'\n[tools]\nmodel = \"other\"") == "gpt-5")
    }

    @Test func statusesAreWholeNumbers() {
        #expect(AIRunner.hasStatus("http 429 too many requests", 429))
        #expect(AIRunner.hasStatus("status:401", 401))
        #expect(!AIRunner.hasStatus("took 14290 ms", 429))
        #expect(!AIRunner.hasStatus("request id req_401ab", 401))
        #expect(!AIRunner.hasStatus("msg-x429y", 429))
    }

    @MainActor @Test func anEditKeepsItsMessagesUntilItEnds() {
        AIChatStore.persists = false
        let question = AIMessage(role: .user, text: "q"), answer = AIMessage(role: .assistant, text: "a")
        let edited = AIMessage(role: .user, text: "q2"), second = AIMessage(role: .assistant, text: "a2")
        let record = AIConversation.Record(id: UUID(), title: "t", messages: [question, answer, edited, second],
                                           engine: .claude, model: "", created: Date(), updated: Date())
        let chat = AIConversation(record: record)
        let removed = chat.takeBack(edited.id)
        #expect(removed?.count == 2 && chat.editOpen)
        // Nothing new is written while they're out, so they can always go back.
        chat.regenerate()
        chat.send("other")
        #expect(!chat.isRunning && chat.messages.count == 2)
        #expect(chat.putBack(removed ?? []))
        #expect(chat.messages.map(\.text) == ["q", "a", "q2", "a2"] && !chat.editOpen)
    }

    @MainActor @Test func everyClaudeSessionIsRemembered() throws {
        var record = AIConversation.Record(id: UUID(), title: "t", messages: [AIMessage(role: .user, text: "q")],
                                           engine: .claude, model: "", created: Date(), updated: Date())
        record.claudeSession = "old"
        // Saved before the list existed: its one session still counts.
        let chat = AIConversation(record: record)
        #expect(chat.claudeSessions == ["old"])
        let decoded = try JSONDecoder().decode(AIConversation.Record.self, from: JSONEncoder().encode(chat.record))
        #expect(decoded.claudeSessions == ["old"])
    }
}

@Suite("Markdown")
struct MarkdownTests {
    @Test func blocks() {
        let text = """
            # Title
            Some **bold** text
            on two lines.

            - one
            - [x] done
              more about done
            1. first
            2) second

            > quoted

            ```swift
            let a = 1
            ```

            | A | B |
            |---|:-:|
            | 1 | 2 |

            ---
            """
        let blocks = MarkdownParser.parse(text)
        #expect(blocks.count == 7)
        #expect(blocks[0] == .heading(level: 1, text: "Title"))
        #expect(blocks[1] == .paragraph("Some **bold** text\non two lines."))
        guard case .list(let items) = blocks[2] else { Issue.record("no list"); return }
        #expect(items.map(\.marker) == ["•", "", "1.", "2."])
        #expect(items[1].checked == true && items[1].text == "done\nmore about done")
        #expect(blocks[3] == .quote("quoted"))
        #expect(blocks[4] == .code(language: "swift", code: "let a = 1", closed: true))
        #expect(blocks[5] == .table(header: ["A", "B"], rows: [["1", "2"]]))
        #expect(blocks[6] == .rule)
    }

    @Test func unfinishedCodeBlockWhileStreaming() {
        let blocks = MarkdownParser.parse("Here:\n```python\nprint(1)")
        #expect(blocks.last == .code(language: "python", code: "print(1)", closed: false))
    }

    @Test func boldIsNotAList() {
        #expect(MarkdownParser.parse("**Note:** this") == [.paragraph("**Note:** this")])
    }
}
