// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Testing
@testable import Nabiz

/// Komuta's tools page, and habits opening on the Health page.
@MainActor
@Suite("Komuta tools")
struct KomutaToolsTests {
    @Test func everyToolIsInExactlyOneGroup() {
        let listed = KomutaTools.Group.allCases.flatMap(\.tools)
        #expect(listed.count == Set(listed).count)
        #expect(Set(listed) == Set(ToolKind.allCases))
    }

    @Test func toolsPageOpensByName() {
        #expect(KomutaPage(name: "tools") == .tools)
        #expect(KomutaPage.tools.group == nil)
    }

    @Test func habitsOpenOnTheHealthPage() {
        #expect(KomutaPage(name: "habits") == .wellbeing)
        #expect(!KomutaPage.fixed.contains(.habits))
        let state = KomutaState()
        state.go(.habits)
        #expect(state.page == .wellbeing)
    }
}
