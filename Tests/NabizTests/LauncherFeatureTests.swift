// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation
import Testing
@testable import Nabiz

/// The top hit, learning for more rows, snippet arguments, window rows and script output modes.
@MainActor
@Suite("Launcher features")
struct LauncherFeatureTests {
    init() {
        Prefs.registerDefaults()
        UserDefaults.standard.set("en", forKey: Prefs.language)
    }

    private func candidate(_ id: String, _ score: Int, match: Int? = nil) -> LauncherModel.TopHitCandidate {
        LauncherModel.TopHitCandidate(id: id, score: score, match: match ?? score)
    }

    @Test("A row is the top hit only when it clearly beats the next")
    func topHit() {
        // Well ahead of the next one.
        #expect(LauncherModel.topHit([candidate("a", 900), candidate("b", 740)]) == "a")
        // A name starting with the letters over one with a word starting with them: too close to call.
        #expect(LauncherModel.topHit([candidate("a", 888), candidate("b", 786)]) == nil)
        // Too close to call: no top hit.
        #expect(LauncherModel.topHit([candidate("a", 900), candidate("b", 850)]) == nil)
        // The only name typed in full wins even when close.
        #expect(LauncherModel.topHit([candidate("a", 1000), candidate("b", 950)]) == "a")
        // Two names typed in full: neither.
        #expect(LauncherModel.topHit([candidate("a", 1050, match: 1000), candidate("b", 1000)]) == nil)
        // Alone but weak: a loose match is not a top hit.
        #expect(LauncherModel.topHit([candidate("a", 600)]) == nil)
        #expect(LauncherModel.topHit([candidate("a", 750)]) == "a")
        #expect(LauncherModel.topHit([]) == nil)
        // Picked before for these letters: the lift makes it clear.
        #expect(LauncherModel.topHit([candidate("slack", 1093, match: 893), candidate("safari", 894)]) == "slack")
    }

    @Test("Files, notes and snippets learn what found them without joining the recents")
    func learnsWithoutRecents() {
        let model = LauncherModel()
        // "=" keeps a file search from starting; the letters are what matter here.
        model.text = "=learn-\(UUID().uuidString.prefix(6))"
        let id = "file:/tmp/\(UUID().uuidString).txt"
        var row = LauncherItem(id: id, icon: .symbol("doc"), title: "x.txt", primaryTitle: "Open", primary: {}, remember: false)
        model.remember(row)
        #expect(QueryMemory.bonus(for: model.text)[id] == nil)
        row.learns = true
        model.remember(row)
        #expect((QueryMemory.bonus(for: model.text)[id] ?? 0) > 0)
        #expect(!Recents.ids.contains(id))
    }

    @Test("Rows are built once per change, not on every read")
    func sectionsCached() {
        let model = LauncherModel()
        model.mode = .clipboard
        _ = model.sections
        let first = model.builds
        _ = model.sections
        _ = model.selected
        model.move(1)
        model.selectedID = "elsewhere"
        #expect(model.builds == first)
        // The text is what they were built from: a new one builds them again, once.
        model.text = "x"
        _ = model.sections
        _ = model.items
        #expect(model.builds == first + 1)
        model.clipFilter = .links
        _ = model.sections
        #expect(model.builds == first + 2)
        // A star or a move in favourites rebuilds them whatever the query.
        model.favoritesChanged += 1
        _ = model.sections
        #expect(model.builds == first + 3)
    }

    @Test("Sound and Bluetooth devices count as changed only when they really differ")
    func devicesWatched() {
        let speakers = SoundOutput.Device(id: 1, uid: "a", name: "Speakers")
        let base = LauncherModel.WatchedDevices(outputs: [speakers], currentOutput: 1, bluetooth: [])
        #expect(!LauncherModel.devicesChanged(from: nil, to: base))
        #expect(!LauncherModel.devicesChanged(from: base, to: base))
        var switched = base
        switched.currentOutput = 2
        #expect(LauncherModel.devicesChanged(from: base, to: switched))
        var paired = base
        paired.bluetooth = [BluetoothDevices.Device(id: "x", name: "AirPods", connected: true)]
        #expect(LauncherModel.devicesChanged(from: base, to: paired))
    }

    @Test("Windows: front apps first, minimised last, and found again by title and place")
    func windows() {
        func window(_ pid: pid_t, _ title: String, index: Int = 0, number: Int = 0, minimized: Bool = false) -> WindowSwitcher.Window {
            WindowSwitcher.Window(pid: pid, appName: "App \(pid)", appPath: nil, title: title, index: index, number: number, minimized: minimized)
        }
        let list = [window(1, "a"), window(2, "b", minimized: true), window(2, "c"), window(3, "d")]
        #expect(WindowSwitcher.ordered(list, appOrder: [3, 2]).map(\.title) == ["d", "c", "a", "b"])
        // Two "Untitled": the second one stays the second one; fewer now: the first.
        #expect(WindowSwitcher.pick(titles: ["Untitled", "Notes", "Untitled"], title: "Untitled", index: 1) == 2)
        #expect(WindowSwitcher.pick(titles: ["Untitled", "Notes"], title: "Untitled", index: 1) == 0)
        #expect(WindowSwitcher.pick(titles: ["Notes"], title: "Untitled", index: 0) == nil)
        #expect(window(1, "x", number: 7).id != window(1, "x", index: 1, number: 8).id)
        // A tab renaming its window keeps the row (and the selection on it).
        #expect(window(1, "Inbox (3)", number: 7).id == window(1, "Inbox (4)", number: 7).id)
        #expect(LauncherModel.asksForWindows("pencere"))
        #expect(LauncherModel.asksForWindows("Windows"))
        #expect(!LauncherModel.asksForWindows("win"))
        #expect(!LauncherModel.asksForWindows("left half"))
    }

    @Test("Snippet arguments: named ones asked once, unnamed each time, defaults for empty values")
    func snippetArguments() {
        let snippet = Snippet(keyword: "hi", name: "Hi",
                              text: "Hi {argument Name}, {argument} and {argument}. Bye {argument Name} from {argument name=\"City\" default=\"Ankara\"}{cursor}!")
        #expect(snippet.arguments == [Snippet.Argument(name: "Name"), Snippet.Argument(), Snippet.Argument(),
                                      Snippet.Argument(name: "City", defaultValue: "Ankara")])
        let filled = snippet.expand(values: ["Ata", "tea", "cake", ""])
        #expect(filled.text == "Hi Ata, tea and cake. Bye Ata from Ankara!")
        #expect(filled.cursorBack == 1)
        // Missing values are empty; text typed in is never read as a placeholder.
        #expect(snippet.expand(values: ["{date}"]).text == "Hi {date},  and . Bye {date} from Ankara!")
        #expect(Snippet(keyword: "s", name: "s", text: "> {selection}").expand(selection: "quoted").text == "> quoted")
        #expect(Snippet(keyword: "s", name: "s", text: "{selection}|{nope}").expand().text == "|{nope}")
        #expect(Snippet(keyword: "p", name: "p", text: "plain").arguments.isEmpty)
    }

    @Test("A snippet asks for its values one at a time, its default making one optional")
    func snippetArgumentSteps() {
        let snippet = Snippet(keyword: "x", name: "x", text: "{argument To} {argument name=\"From\" default=\"me\"}")
        var argument = LauncherArgument(target: .snippet(snippet))
        #expect(argument.count == 2)
        #expect(argument.placeholder == "To")
        #expect(!argument.currentIsOptional)
        #expect(!argument.isLast)
        argument.values = ["you"]
        #expect(argument.isLast)
        #expect(argument.currentIsOptional)
        #expect(argument.placeholder == "From (or me)")
    }

    @Test("Typed expansion skips snippets that would need a value asked for")
    func expanderSkipsArguments() {
        let asks = Snippet(keyword: "ask", name: "Ask", text: "Dear {argument Name}")
        let fallback = Snippet(keyword: "def", name: "Def", text: "Dear {argument name=\"Name\" default=\"friend\"}")
        #expect(SnippetExpander.match(";ask", prefix: ";", in: [asks]) == nil)
        #expect(SnippetExpander.match(";def", prefix: ";", in: [fallback])?.0.name == "Def")
        #expect(fallback.expanded == "Dear friend")
    }

    @Test("A named argument repeated keeps its default everywhere it appears")
    func repeatedArgumentSharesItsDefault() {
        let snippet = Snippet(keyword: "c", name: "c", text: "{argument name=\"City\" default=\"Ankara\"} and {argument name=\"City\"}")
        #expect(snippet.arguments == [Snippet.Argument(name: "City", defaultValue: "Ankara")])
        #expect(snippet.expanded == "Ankara and Ankara")
        #expect(snippet.expand(values: ["İzmir"]).text == "İzmir and İzmir")
        let later = Snippet(keyword: "l", name: "l", text: "{argument City} {argument name=\"City\" default=\"Rize\"}")
        #expect(later.expanded == "Rize Rize")
    }

    @Test("Only a plain Delete takes one letter back; word, line and forward deletes start over")
    func expanderDeleteKeys() {
        #expect(SnippetExpander.effect(of: 51, flags: []) == .backspace)
        #expect(SnippetExpander.effect(of: 51, flags: .shift) == .backspace)
        #expect(SnippetExpander.effect(of: 51, flags: .option) == .reset)
        #expect(SnippetExpander.effect(of: 51, flags: .function) == .reset)
        #expect(SnippetExpander.effect(of: 51, flags: .command) == .reset)
        #expect(SnippetExpander.effect(of: 117, flags: .function) == .reset)
        #expect(SnippetExpander.effect(of: 123, flags: [.function, .numericPad]) == .reset)
        #expect(SnippetExpander.effect(of: 0, flags: .shift) == .type)
    }

    @Test("Expansion only fires when the keyword really sits before the cursor")
    func expanderChecksTheField() {
        #expect(SnippetExpander.textBeforeCursor("Hello ;sig", location: 10, length: 0, endsWith: ";sig"))
        #expect(SnippetExpander.textBeforeCursor("x ;sig more", location: 6, length: 0, endsWith: ";sig"))
        #expect(!SnippetExpander.textBeforeCursor("Hello ;si", location: 9, length: 0, endsWith: ";sig"))
        #expect(!SnippetExpander.textBeforeCursor("Hello ;sig", location: 10, length: 2, endsWith: ";sig"))
        #expect(!SnippetExpander.textBeforeCursor("Hi", location: 9, length: 0, endsWith: "Hi"))
        // Emoji count two UTF-16 units, as Accessibility measures them.
        #expect(SnippetExpander.textBeforeCursor("👋 ;tr", location: 6, length: 0, endsWith: ";tr"))
    }

    @Test("A text preview is the first lines, without a line cut off by the byte limit")
    func previewLines() {
        let many = (1...200).map { "line \($0)" }.joined(separator: "\n")
        let shown = Thumbnails.firstLines(of: Data(many.utf8), cut: false)
        #expect(shown.split(separator: "\n").count == 80)
        // Bytes cut at the limit: the last, maybe broken, line goes.
        let long = Data((String(repeating: "a", count: Thumbnails.textLimit - 2) + "\nb€").utf8.prefix(Thumbnails.textLimit))
        #expect(Thumbnails.firstLines(of: long, cut: true) == String(repeating: "a", count: Thumbnails.textLimit - 2))
    }

    @Test("A script's mode header is read, and compact shows its last line")
    func scriptMode() {
        let full = Extensions.parse("#!/bin/zsh\n# @raycast.mode fullOutput\n# @raycast.title Logs", path: "/tmp/a.sh", fallback: "a")
        #expect(full.mode == .fullOutput)
        #expect(Extensions.parse("# @nabiz.mode silent", path: "/tmp/b.sh", fallback: "b").mode == .silent)
        #expect(Extensions.parse("# @raycast.mode compact", path: "/tmp/c.sh", fallback: "c").mode == .compact)
        // Unknown or missing: the usual copy-and-show.
        #expect(Extensions.parse("# @raycast.mode loud", path: "/tmp/d.sh", fallback: "d").mode == nil)
        #expect(Extensions.parse("echo hi", path: "/tmp/e.sh", fallback: "e").mode == nil)
        #expect(Extensions.lastLine("building…\nok: 3 files\n\n  \n") == "ok: 3 files")
        #expect(Extensions.lastLine(" \n") == nil)
        #expect(Extensions.lastLine(String(repeating: "x", count: 200))?.count == 60)
    }

    @Test("Typing or reopening leaves a script's output")
    func scriptOutputClears() {
        let model = LauncherModel()
        model.scriptOutput = ScriptOutput(title: "t", text: "out", status: 0)
        model.text = "=1"
        #expect(model.scriptOutput == nil)
    }

    @Test("Rows picked before move up; the rest keep their order")
    func learnedFirst() {
        let list = ["a", "b", "c", "d"]
        #expect(LauncherModel.learnedFirst(list, id: { $0 }, bonus: [:]) == list)
        #expect(LauncherModel.learnedFirst(list, id: { $0 }, bonus: ["c": 150]) == ["c", "a", "b", "d"])
        #expect(LauncherModel.learnedFirst(list, id: { $0 }, bonus: ["d": 150, "b": 300]) == ["b", "d", "a", "c"])
    }
}
