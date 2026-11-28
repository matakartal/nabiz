// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation
import OSLog
import Testing
@testable import Nabiz

/// The log Nabız keeps for bug reports: its own lines only, without your home folder.
@Suite("Log")
struct LogTests {
    @Test func linesShowLevelAndCategoryWithoutTheHomeFolder() {
        let line = Log.line(date: "2026-11-29 10:00:00", level: .error, category: "storage",
                            message: "notes.json at \(NSHomeDirectory())/Library couldn't be read")
        #expect(line == "2026-11-29 10:00:00 ERROR [storage] notes.json at ~/Library couldn't be read")
    }

    @Test func aCommandThatHangsIsLogged() {
        _ = Shell.run("/bin/sleep", ["4.25"], usePath: false, timeout: 0.5)
        let text = Log.recentText()
        #expect(text.contains("[shell] sleep still running after 0.5s"))
        #expect(!text.contains("4.25"))
    }

    @Test func theReportStartsWithTheVersion() {
        #expect(Log.report().hasPrefix("Nabız "))
    }
}
