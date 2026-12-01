// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation
import Testing
@testable import Nabiz

/// The overview's cards: the order and what's hidden as saved, moving among the cards shown, and short account names.
@MainActor
@Suite("Komuta overview")
struct KomutaOverviewTests {
    @Test func firstLayoutHidesOnlyTheFourBoxes() {
        let layout = OverviewLayout(order: "", hidden: OverviewLayout.hiddenByDefault)
        #expect(layout.order == OverviewCard.columns)
        #expect(layout.hidden == [.glance])
        #expect(layout.shown == OverviewCard.columns)
    }

    @Test func savedOrderIsKeptAndNewCardsJoinAtTheEnd() {
        let layout = OverviewLayout(order: "mac,life,brief,mac,unknown", hidden: "ai,nonsense")
        #expect(layout.order == [.mac, .life, .companies, .money, .ai, .projects])
        #expect(layout.hidden == [.ai])
        #expect(layout.shown == [.mac, .life, .companies, .money, .projects])
        #expect(OverviewLayout(order: layout.orderRaw, hidden: layout.hiddenRaw) == layout)
    }

    @Test func movingStepsOverHiddenCards() {
        var layout = OverviewLayout(order: "", hidden: "companies")
        #expect(!layout.canMove(.life, by: -1))
        #expect(layout.canMove(.life, by: 1))
        layout.move(.life, by: 1)
        // Companies is hidden, so Life swaps with the Mac, the next card you can see.
        #expect(layout.shown == [.mac, .life, .money, .ai, .projects])
        layout.move(.projects, by: 1)
        #expect(layout.shown.last == .projects)
    }

    @Test func showingAndHiding() {
        var layout = OverviewLayout(order: "", hidden: "")
        layout.set(.money, shown: false)
        #expect(!layout.shown.contains(.money))
        layout.set(.money, shown: true)
        #expect(layout.shown.contains(.money))
    }

    @Test func accountsAreToldApartByAWord() {
        #expect(KomutaOverview.shortAccount("ata@finqt.com") == "ata")
        #expect(KomutaOverview.shortAccount("Work") == "Work")
    }

    @Test func theBriefsSymbolFollowsTheTimeOfDay() {
        #expect(KomutaBriefBox.symbol(hour: 7) == "sunrise")
        #expect(KomutaBriefBox.symbol(hour: 14) == "sun.max")
        #expect(KomutaBriefBox.symbol(hour: 20) == "sunset")
        #expect(KomutaBriefBox.symbol(hour: 1) == "moon.stars")
    }
}
