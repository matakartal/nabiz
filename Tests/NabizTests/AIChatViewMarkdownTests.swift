// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation
import SwiftUI
import Testing
@testable import Nabiz

/// How the chat draws an AI's answer: the Markdown the models actually write.
@Suite("AI chat view: Markdown")
struct AIChatViewMarkdownTests {
    @Test func headingKeepsItsOwnHashes() {
        #expect(MarkdownParser.parse("## C# tips") == [.heading(level: 2, text: "C# tips")])
        #expect(MarkdownParser.parse("### #1 rule") == [.heading(level: 3, text: "#1 rule")])
        #expect(MarkdownParser.parse("## Title ##") == [.heading(level: 2, text: "Title")])
    }

    @Test func codeInAListItemLosesTheListIndent() {
        let text = "1. Install:\n   ```bash\n   npm install\n     --save\n   ```\n2. Run it"
        let blocks = MarkdownParser.parse(text)
        #expect(blocks.count == 3)
        #expect(blocks[1] == .code(language: "bash", code: "npm install\n  --save", closed: true))
        guard case .list(let after) = blocks[2] else { Issue.record("no list after the code"); return }
        #expect(after.map(\.marker) == ["2."])
    }

    @Test func aLongerFenceHoldsAShorterOne() {
        let text = "````markdown\n```swift\nlet a = 1\n```\n````\nAfter"
        let blocks = MarkdownParser.parse(text)
        #expect(blocks == [.code(language: "markdown", code: "```swift\nlet a = 1\n```", closed: true), .paragraph("After")])
        // A line that starts with the fence but says more doesn't end the block.
        #expect(MarkdownParser.parse("```\n```swift\n") == [.code(language: "", code: "```swift\n", closed: false)])
    }

    @Test func nestedListDepthFollowsTheItemsAbove() {
        let text = "- a\n    - b\n        - c\n    - d\n- e"
        guard case .list(let items) = MarkdownParser.parse(text).first else { Issue.record("no list"); return }
        #expect(items.map(\.text) == ["a", "b", "c", "d", "e"])
        #expect(items.map(\.level) == [0, 1, 2, 1, 0])
        // Under a numbered item the nested ones sit three spaces in.
        guard case .list(let numbered) = MarkdownParser.parse("1. one\n   - inner\n2. two").first else { Issue.record("no list"); return }
        #expect(numbered.map(\.level) == [0, 1, 0])
    }

    @Test func escapedPipeStaysInItsCell() {
        let text = "| Op | Meaning |\n|---|---|\n| `a \\| b` | or |"
        #expect(MarkdownParser.parse(text) == [.table(header: ["Op", "Meaning"], rows: [["`a | b`", "or"]])])
    }

    @MainActor @Test func inlineTextIsTheSameFromTheCache() {
        let text = "Some **bold** and `code` and [a link](https://example.com) in Türkçe"
        let tint = Theme.accent
        let first = MarkdownInline.render(text, size: 14, tint: tint)
        let again = MarkdownInline.render(text, size: 14, tint: tint)
        #expect(first == again)
        #expect(String(first.characters) == "Some bold and code and a link in Türkçe")
        #expect(first.runs.contains { $0.link?.absoluteString == "https://example.com" })
        // Another size is drawn on its own, not taken from the cache.
        #expect(MarkdownInline.render(text, size: 20, tint: tint) != first)
    }
}
