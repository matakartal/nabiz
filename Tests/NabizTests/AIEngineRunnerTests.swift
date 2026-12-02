// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif
import Testing
@testable import Nabiz

/// How the AI runner reads the CLIs and Apple's model: retries that got through, errors in plain words, the shell's
/// PATH and the Turkish "Ask …" line.
@MainActor
@Suite("AI engine runner")
struct AIEngineRunnerTests {
    init() {
        Prefs.registerDefaults()
        UserDefaults.standard.set("en", forKey: Prefs.language)
    }

    private func line(_ object: [String: Any]) -> Data {
        ((try? JSONSerialization.data(withJSONObject: object)) ?? Data()) + Data([0x0A])
    }

    @Test func codexReconnectThatGetsThroughIsNoFailure() {
        let parser = StreamParser(engine: .codex)
        parser.feed(line(["type": "error", "message": "Reconnecting... 1/5 (stream disconnected before completion)"]))
        parser.feed(line(["type": "item.completed", "item": ["id": "item_0", "type": "agent_message", "text": "Hello"]]))
        parser.feed(line(["type": "turn.completed", "usage": ["input_tokens": 10, "output_tokens": 2]]))
        #expect(parser.failure == nil)
        #expect(parser.progress.text == "Hello")
    }

    @Test func codexTurnThatFailsStillFails() {
        let parser = StreamParser(engine: .codex)
        parser.feed(line(["type": "error", "message": "Reconnecting... 5/5"]))
        parser.feed(line(["type": "turn.failed", "error": ["message": "stream disconnected before completion"]]))
        #expect(parser.failure == "stream disconnected before completion")
    }

    @Test func explainsLimitsWithTheirResetTime() {
        #expect(AIRunner.explain("You've hit your limit · resets 5pm (Europe/Istanbul)", engine: .claude)
                == "Claude limit reached; resets 5pm")
        #expect(AIRunner.explain("Weekly limit reached ∙ resets Oct 9, 10am", engine: .claude) == "Claude limit reached; resets Oct 9, 10am")
        #expect(AIRunner.explain("Error: usage limit exceeded", engine: .codex) == "Codex limit reached, try again later")
        // Grok's turns, not the plan.
        #expect(AIRunner.explain("max turns limit reached", engine: .grok).contains("look something up"))
    }

    @Test func explainsNoConnection() {
        #expect(AIRunner.explain("API Error: Unable to connect to API (ConnectionRefused)", engine: .claude).contains("Couldn't reach Claude"))
        #expect(AIRunner.explain("stream disconnected before completion: error sending request for url (https://chatgpt.com/backend-api/codex/responses)",
                                 engine: .codex).contains("internet connection"))
        #expect(AIRunner.explain("TypeError: fetch failed", engine: .gemini).contains("Couldn't reach Gemini"))
    }

    @Test func explainsBusyAndTooLongAndGeminiSignIn() {
        #expect(AIRunner.explain(#"API Error: 529 {"type":"error","error":{"type":"overloaded_error","message":"Overloaded"}}"#, engine: .claude)
                == "Claude is busy right now; try again in a moment")
        #expect(AIRunner.explain("Prompt is too long", engine: .claude).contains("too long for Claude"))
        #expect(AIRunner.explain("Please set an Auth method in your /Users/me/.gemini/settings.json or specify one of the following environment variables before running: GEMINI_API_KEY", engine: .gemini).contains("isn't signed in"))
    }

    @Test func lostClaudeSessionIsStillRecognised() {
        let error = AIError(AIRunner.explain("No conversation found with session ID: 1234", engine: .claude))
        #expect(error.sessionLost)
    }

    @Test func onDeviceErrorsInPlainWords() {
        #if canImport(FoundationModels)
        if #available(macOS 27.0, *) {
            let tooLong = LanguageModelError.contextSizeExceeded(.init(contextSize: 8192, tokenCount: 9000, debugDescription: ""))
            #expect(OnDeviceAI.isTooLong(tooLong))
            #expect(OnDeviceAI.message(for: tooLong)?.contains("too long") == true)
            #expect(OnDeviceAI.message(for: LanguageModelError.guardrailViolation(.init(debugDescription: "")))?.contains("wouldn't answer") == true)
            #expect(OnDeviceAI.message(for: LanguageModelError.rateLimited(.init(resetDate: nil, debugDescription: "")))?.contains("busy") == true)
        }
        if #available(macOS 26.0, *) {
            let old = LanguageModelSession.GenerationError.exceededContextWindowSize(.init(debugDescription: ""))
            #expect(OnDeviceAI.isTooLong(old))
            #expect(OnDeviceAI.message(for: old)?.contains("too long") == true)
        }
        #endif
        #expect(!OnDeviceAI.isTooLong(CancellationError()))
        #expect(OnDeviceAI.message(for: CancellationError()) == nil)
    }

    @Test func shellPathSkipsWhatTheProfilePrints() {
        let marker = AIEngines.pathMarker
        #expect(AIEngines.shellPath(from: "Welcome back\nNow using node v22\n\(marker)/a/bin:/usr/bin\(marker)\n") == "/a/bin:/usr/bin")
        #expect(AIEngines.shellPath(from: "Welcome back\n\(marker)/a/bin") == nil)
        #expect(AIEngines.shellPath(from: "") == nil)
    }

    @Test func askLineUsesTheRightTurkishEnding() {
        #expect(AIEngine.claude.shortNameDative == "Claude'a")
        #expect(AIEngine.codex.shortNameDative == "Codex'e")
        #expect(AIEngine.gemini.shortNameDative == "Gemini'ye")
        #expect(AIEngine.onDevice.shortNameDative == "Apple'a")
    }
}
