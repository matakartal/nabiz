// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Testing
@testable import Nabiz

/// Komuta's tools page and the tools pinned in its sidebar.
@MainActor
@Suite("Komuta tools")
struct KomutaToolsTests {
    @Test func everyToolIsInExactlyOneGroup() {
        let listed = KomutaTools.Group.allCases.flatMap(\.tools)
        #expect(listed.count == Set(listed).count)
        #expect(Set(listed) == Set(ToolKind.allCases))
    }

    @Test func pinnedKeepsOrderAndSkipsUnknownNames() {
        #expect(KomutaTools.pinned("timer,gone,,pomodoro") == [.timer, .pomodoro])
        #expect(KomutaTools.pinned("") == [])
        #expect(!KomutaTools.pinned(KomutaTools.defaultPinned).isEmpty)
    }

    @Test func toolsPageOpensByName() {
        #expect(KomutaPage(name: "tools") == .tools)
        #expect(KomutaPage.tools.group == .tools)
        #expect(KomutaGroup.tools.inSidebar)
    }
}
