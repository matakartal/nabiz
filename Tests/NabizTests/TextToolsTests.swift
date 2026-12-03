// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation
import Testing
@testable import Nabiz

@Suite struct TextToolsTests {
    // MARK: JSON

    @Test func findsWhereJSONBreaks() {
        #expect(TextTools.jsonProblem(#"{"a": 1}"#) == nil)
        #expect(TextTools.jsonProblem("{\n  \"a\": 1,\n  \"b\": ,\n}")?.line == 3)
        #expect(TextTools.looksLikeJSON(" [1, 2] "))
        #expect(!TextTools.looksLikeJSON("{ not closed"))
    }

    @Test func formatsFlattensAndTypesJSON() throws {
        let object = try #require(TextTools.jsonObject(#"{"user":{"name":"Ada","tags":["a","b"],"admin":true,"age":36,"x y":null}}"#))
        #expect(TextTools.minifiedJSON(object) == #"{"user":{"admin":true,"age":36,"name":"Ada","tags":["a","b"],"x y":null}}"#)
        #expect(TextTools.jsonShape(object) == (keys: 6, depth: 3))
        let flat = TextTools.flattenJSON(object)
        #expect(flat.contains(#"user.tags[1] = "b""#))
        #expect(flat.contains(#"user["x y"] = null"#))
        let ts = TextTools.typescript(object)
        #expect(ts.contains("admin: boolean;"))
        #expect(ts.contains("age: number;"))
        #expect(ts.contains("tags: string[];"))
        #expect(ts.contains(#""x y": null;"#))
    }

    @Test func readsJSONPaths() throws {
        let object = try #require(TextTools.jsonObject(#"{"user":{"tags":["a","b"],"first name":"Ada"}}"#))
        #expect(TextTools.jsonValue(at: "$.user.tags[1]", in: object) as? String == "b")
        #expect(TextTools.jsonValue(at: "user.tags.0", in: object) as? String == "a")
        #expect(TextTools.jsonValue(at: "user.tags[-1]", in: object) as? String == "b")
        #expect(TextTools.jsonValue(at: #".user["first name"]"#, in: object) as? String == "Ada")
        #expect(TextTools.jsonValue(at: "$.user.missing", in: object) == nil)
    }

    // MARK: Regex

    @Test func parsesRegexQueries() {
        #expect(TextTools.regexQuery(#"/\d+/g order 12 and 34"#) == .init(pattern: #"\d+"#, flags: "g", replacement: nil, subject: "order 12 and 34"))
        #expect(TextTools.regexQuery("s/a\\/b/c/") == .init(pattern: "a/b", flags: "", replacement: "c", subject: nil))
        #expect(TextTools.regexQuery(#"\w+@\w+"#) == .init(pattern: #"\w+@\w+"#, flags: "", replacement: nil, subject: nil))
    }

    @Test func matchesAndReplaces() {
        let text = "id=12\nid=345"
        guard case .matches(let found, let total, nil) = TextTools.runRegex(.init(pattern: #"id=(\d+)"#, flags: "", replacement: nil, subject: nil), on: text) else {
            Issue.record("expected matches"); return
        }
        #expect(total == 2)
        #expect(found[1] == .init(text: "id=345", groups: ["345"], line: 2))
        let all = TextTools.runRegex(.init(pattern: #"(\d+)"#, flags: "g", replacement: "<\\1>", subject: nil), on: text)
        #expect(all == .matches([.init(text: "12", groups: ["12"], line: 1), .init(text: "345", groups: ["345"], line: 2)], total: 2, replaced: "id=<12>\nid=<345>"))
        // Without g only the first one changes, like sed.
        if case .matches(_, _, let once) = TextTools.runRegex(.init(pattern: #"\d+"#, flags: "", replacement: "N", subject: nil), on: text) {
            #expect(once == "id=N\nid=345")
        }
        #expect(TextTools.runRegex(.init(pattern: "(", flags: "", replacement: nil, subject: nil), on: text) == .invalid)
    }

    @Test func stopsARunawayPattern() {
        let subject = String(repeating: "a", count: 40) + "!"
        #expect(TextTools.runRegex(.init(pattern: "(a+)+$", flags: "", replacement: nil, subject: nil), on: subject, deadline: 0.05) == .tooSlow)
    }

    // MARK: Links

    @Test func takesLinksApart() throws {
        let parts = try #require(TextTools.urlParts("https://shop.example.com/p/42?color=red&utm_source=x#reviews"))
        #expect(parts.host == "shop.example.com")
        #expect(parts.path == "/p/42")
        #expect(parts.query.map(\.name) == ["color", "utm_source"])
        #expect(parts.fragment == "reviews")
        #expect(TextTools.urlParts("not a link") == nil)
        #expect(TextTools.urlParts("ftp://example.com") == nil)
    }

    @Test func cleansTrackingFromLinks() {
        #expect(TextTools.cleanURL("https://example.com/a?id=7&utm_source=x&utm_medium=y&fbclid=abc") == "https://example.com/a?id=7")
        #expect(TextTools.cleanURL("https://youtu.be/dQw4w9WgXcQ?si=abc") == "https://youtu.be/dQw4w9WgXcQ")
        #expect(TextTools.cleanURL("https://x.com/a/status/1?s=20&t=xyz") == "https://x.com/a/status/1")
        // "si" means something elsewhere, and a clean link has nothing to take out.
        #expect(TextTools.cleanURL("https://example.com/?si=1") == nil)
        #expect(TextTools.cleanURL("https://example.com/") == nil)
    }

    // MARK: Compare

    @Test func comparesLineByLine() throws {
        let lines = try #require(TextTools.diff("a\nb\nc", "a\nB\nc\nd"))
        #expect(lines.map(\.kind) == [.same, .removed, .added, .same, .added])
        let unified = TextTools.unified(lines)
        #expect(unified.hasPrefix("--- old\n+++ new\n@@ -1,3 +1,4 @@"))
        #expect(unified.contains("-b\n+B\n c\n+d"))
        let same = try #require(TextTools.diff("same", "same"))
        #expect(TextTools.unified(same) == "")
        #expect(TextTools.diff(String(repeating: "x\n", count: 10), "", maxLines: 5) == nil)
    }

    @Test func findsWhereOneLineTextsPart() {
        #expect(TextTools.firstDifference("abc123", "abc124") == 6)
        #expect(TextTools.firstDifference("abc", "abcd") == 4)
        #expect(TextTools.firstDifference("abc", "abc") == nil)
    }

    @Test func pointsAtTheBrokenSpot() {
        let shown = LauncherModel.around(.init(line: 2, column: 3), in: "{\n  x\n}")
        #expect(shown == "{\n  x\n  ^\n}")
    }
}
