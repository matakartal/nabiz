// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation
import Testing
@testable import Nabiz

/// Small launcher rules that are easy to break: "?" inside a value, folds per list, command words, Turkish İ/ı.
@MainActor
@Suite("Launcher edge cases")
struct LauncherEdgeCaseTests {
    init() {
        Prefs.registerDefaults()
        UserDefaults.standard.set("en", forKey: Prefs.language)
    }

    @Test("\"?\" asks AI from the search, but is plain text inside a value being filled in")
    func questionMarkInsideArgument() {
        let defaults = UserDefaults.standard
        let saved = defaults.object(forKey: Prefs.aiAsk)
        defer { defaults.set(saved, forKey: Prefs.aiAsk) }
        defaults.set(true, forKey: Prefs.aiAsk)

        let model = LauncherModel()
        model.argument = LauncherArgument(target: .quicklink(Quicklink(keyword: "gh", name: "GitHub", url: "https://github.com/search?q={query}")))
        model.text = "?why"
        #expect(model.mode == .all)
        #expect(model.text == "?why")

        let plain = LauncherModel()
        plain.text = "?why"
        #expect(plain.mode == .ai)
        #expect(plain.text == "why")
    }

    @Test("A folded section stays folded only in its own list, and a value being filled in never folds")
    func foldsPerMode() {
        let model = LauncherModel()
        let saved = model.collapsed
        defer { model.collapsed = saved }
        model.collapsed = []
        model.mode = .all
        model.toggleSection("clips")
        model.toggleSection("ai")
        #expect(model.isFolded("clips"))
        #expect(model.isFolded("ai"))
        model.mode = .clipboard
        #expect(!model.isFolded("clips"))
        model.mode = .ai
        #expect(!model.isFolded("ai"))
        model.mode = .all
        model.toggleSection("argument")
        #expect(!model.isFolded("argument"))
    }

    @Test("Command rows answer to the same extra words in the search and after \">\"")
    func commandKeywords() {
        func row(_ id: String) -> LauncherItem {
            LauncherItem(id: id, icon: .symbol("circle"), title: id, primaryTitle: "Run", primary: {})
        }
        #expect(LauncherModel.commandKeywords(row("audio:built-in")).contains("speaker"))
        #expect(LauncherModel.commandKeywords(row("script:/tmp/x.sh")).contains("betik"))
        #expect(LauncherModel.commandKeywords(row("win:leftHalf")) == (WindowAction(rawValue: "leftHalf")?.keywords ?? ""))
        #expect(Fuzzy.keyword("speaker", LauncherModel.commandKeywords(row("audio:built-in"))) != nil)
    }

    @Test("Turkish İ and ı match i in keywords")
    func turkishKeywords() {
        #expect(Fuzzy.fold("İŞ") == Fuzzy.fold("iş"))
        #expect(Fuzzy.fold("IŞIK") == Fuzzy.fold("ışık"))
        let links = [Quicklink(keyword: "iş", name: "Jobs", url: "https://jobs.example/?q={query}")]
        #expect(LauncherModel.quicklink(forSpaceAfter: "İŞ ", in: links, translating: false)?.name == "Jobs")
        #expect(LauncherModel.quicklink(forSpaceAfter: "IS ", in: links, translating: false)?.name == "Jobs")
    }
}
