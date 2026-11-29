// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation
import Testing
@testable import Nabiz

/// How the launcher explains itself: what kind each command is, a few words on what it does, and the examples it shows.
@MainActor
@Suite("Launcher guide")
struct LauncherGuideTests {
    init() {
        Prefs.registerDefaults()
        UserDefaults.standard.set("en", forKey: Prefs.language)
    }

    @Test("Each command lands in the group it belongs to")
    func groups() {
        #expect(CommandGroup.of("cmd:clipboard") == .nabiz)
        #expect(CommandGroup.of("cmd:ai-chat") == .ai)
        #expect(CommandGroup.of("aicmd:1234") == .ai)
        #expect(CommandGroup.of("cmd:timer-5") == .time)
        #expect(CommandGroup.of("cmd:focus-on") == .time)
        #expect(CommandGroup.of("cmd:keepAwake-0") == .time)
        #expect(CommandGroup.of("cmd:capture-area") == .capture)
        #expect(CommandGroup.of("cmd:rec-start") == .capture)
        #expect(CommandGroup.of("cmd:volume-up") == .sound)
        #expect(CommandGroup.of("audio:abc") == .sound)
        #expect(CommandGroup.of("win:leftHalf") == .windows)
        #expect(CommandGroup.of("layoutset:Work") == .windows)
        #expect(CommandGroup.of("sys:lock") == .system)
        #expect(CommandGroup.of("kbd:switch") == .system)
        #expect(CommandGroup.of("cmd:port-123") == .dev)
        #expect(CommandGroup.of("script:/a.sh") == .scripts)
        #expect(CommandGroup.of("tool:ip") == .tools)
        // "cmd:rec-…" is a recording; "cmd:recents" would not be.
        #expect(CommandGroup.of("cmd:history") == .nabiz)
    }

    @Test("\">\" alone lists commands under their kind, groups in order, each keeping its own order")
    func grouped() {
        let ids = ["win:leftHalf", "cmd:timer-5", "cmd:clipboard", "cmd:timer-10", "sys:lock", "cmd:note"]
        let items = ids.map { LauncherItem(id: $0, icon: .symbol("circle"), title: $0, primaryTitle: "Run", primary: {}) }
        let sections = LauncherModel.grouped(items)
        #expect(sections.map(\.title) == ["Nabız", "Time and focus", "Windows", "System"])
        #expect(sections[0].items.map(\.id) == ["cmd:clipboard", "cmd:note"])
        #expect(sections[1].items.map(\.id) == ["cmd:timer-5", "cmd:timer-10"])
    }

    @Test("Commands whose names don't say it get a few words; stop rows and plain ones don't")
    func help() {
        #expect(CommandHelp.text(for: "cmd:shelf") != nil)
        #expect(CommandHelp.text(for: "cmd:timer-25") != nil)
        #expect(CommandHelp.text(for: "cmd:timer-off") == nil)
        #expect(CommandHelp.text(for: "cmd:focus-off") == nil)
        #expect(CommandHelp.text(for: "win:center") == "the window in front")
        #expect(CommandHelp.text(for: "sys:shutDown") == "asks first")
        #expect(CommandHelp.text(for: "sys:lock") == nil)
    }

    @Test("A system command says it is the Mac's, not an app's")
    func systemTitles() {
        #expect(SystemCommand.shutDown.title == "Shut down the Mac")
        #expect(SystemCommand.restart.title == "Restart the Mac")
    }

    @Test("Every maths example works when typed")
    func mathsExamples() {
        for example in LauncherExamples.maths where !example.text.contains("USD") {
            #expect(Calculator.evaluate(example.text) != nil, "\(example.text)")
        }
    }

    @Test("The how-to rows cover every sign the footer shows, each once")
    func signs() {
        #expect(LauncherExamples.signs.map(\.sign) == ["=", ">", "/", ":", "?"])
    }

    @Test("An image in the clipboard list names the app it came from")
    func imageTitle() {
        let image = ClipItem(kind: .image, date: Date(), app: "Safari")
        #expect(image.preview == "Image · Safari")
        #expect(ClipItem(kind: .image, date: Date()).preview == "Image")
    }
}
