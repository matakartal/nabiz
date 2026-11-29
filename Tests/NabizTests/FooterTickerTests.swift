// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation
import Testing
@testable import Nabiz

/// The panel's bottom line: what each reading says, and which lines are on.
@Suite("Footer ticker", .serialized)
struct FooterTickerTests {
    init() { UserDefaults.standard.set("en", forKey: Prefs.language) }

    @Test func systemSuggestsARestartOnlyAfterTwoWeeks() {
        let now = Date(timeIntervalSince1970: 2_000_000_000)
        let twoDays = FooterTicker.systemText(boot: now.addingTimeInterval(-2 * 86_400 - 60), load: 2.14, now: now)
        #expect(twoDays.contains("load 2.1"))
        #expect(!twoDays.contains("restart"))
        let threeWeeks = FooterTicker.systemText(boot: now.addingTimeInterval(-21 * 86_400), load: 1, now: now)
        #expect(threeWeeks.contains("a restart would help"))
        #expect(FooterTicker.systemText(boot: nil, load: 1, now: now) == "load 1.0")
    }

    @Test func batterySaysWhatsLeftOrWhenItsFull() {
        #expect(FooterTicker.batteryText(BatteryState(percent: 82, charging: false, plugged: false, minutesLeft: 190)) == "82% · 3 h 10 min left")
        #expect(FooterTicker.batteryText(BatteryState(percent: 40, charging: true, plugged: true, minutesToFull: 40)) == "40% · full in 40 min")
        #expect(FooterTicker.batteryText(BatteryState(percent: 40, charging: true, plugged: true)) == "40% · charging")
        #expect(FooterTicker.batteryText(BatteryState(percent: 100, charging: false, plugged: true)) == "100% · plugged in")
        #expect(FooterTicker.batteryText(BatteryState(percent: 55, charging: false, plugged: false)) == "55%")
    }

    @Test func datesCountISOWeeks() throws {
        let utc = try #require(TimeZone(identifier: "UTC"))
        var parts = DateComponents(year: 2026, month: 11, day: 29, hour: 12)
        parts.timeZone = utc
        let date = try #require(Calendar(identifier: .gregorian).date(from: parts))
        #expect(FooterTicker.dateText(date, timeZone: utc) == "Week 48 · day 333 of the year")
        // 1 January 2027 is a Friday: still week 53 of 2026.
        parts = DateComponents(year: 2027, month: 1, day: 1, hour: 12)
        parts.timeZone = utc
        let newYear = try #require(Calendar(identifier: .gregorian).date(from: parts))
        #expect(FooterTicker.dateText(newYear, timeZone: utc) == "Week 53 · day 1 of the year")
    }

    @Test func todayLeavesOutWhatDidntHappen() {
        #expect(FooterTicker.todayText(shots: 0, copies: 0, focus: 0) == nil)
        #expect(FooterTicker.todayText(shots: 1, copies: 0, focus: 2) == "Today 1 screenshot · 2 focus blocks")
        #expect(FooterTicker.todayText(shots: 4, copies: 38, focus: 0) == "Today 4 screenshots · 38 copies")
    }

    @Test func clockShowsAtMostThreeKnownCities() {
        let now = Date(timeIntervalSince1970: 1_767_225_600) // 1 January 2026, 00:00 UTC
        let locale = Locale(identifier: "en_GB")
        #expect(FooterTicker.clockText([], now: now, locale: locale) == nil)
        #expect(FooterTicker.clockText(["Nowhere/Atlantis"], now: now, locale: locale) == nil)
        // Each city in its own time; the hour's form (9:00 or 09:00) is the locale's.
        let two = FooterTicker.clockText(["Asia/Tokyo", "Europe/London"], now: now, locale: locale) ?? ""
        #expect(two.hasPrefix("Tokyo ") && two.contains("9:00 · London ") && two.hasSuffix("0:00"))
        let four = FooterTicker.clockText(["Asia/Tokyo", "Europe/London", "Europe/Paris", "Asia/Dubai"], now: now, locale: locale)
        #expect(four?.contains("Dubai") == false)
    }

    @Test func linesTurnOffAndNewOnesStayOn() {
        let saved = UserDefaults.standard.string(forKey: Prefs.footerOff)
        defer { UserDefaults.standard.set(saved, forKey: Prefs.footerOff) }
        UserDefaults.standard.set("", forKey: Prefs.footerOff)
        #expect(FooterLine.enabled == Set(FooterLine.allCases))
        FooterLine.set(.tip, on: false)
        FooterLine.set(.weather, on: false)
        #expect(!FooterLine.enabled.contains(.tip))
        #expect(UserDefaults.standard.string(forKey: Prefs.footerOff) == "weather,tip")
        FooterLine.set(.tip, on: true)
        #expect(FooterLine.enabled.contains(.tip))
        // An unknown name (a line from a later version) doesn't break the list.
        UserDefaults.standard.set("weather,future", forKey: Prefs.footerOff)
        #expect(FooterLine.enabled.count == FooterLine.allCases.count - 1)
    }

    @MainActor @Test func tipsForFeaturesInUseDontShow() {
        let saved = UserDefaults.standard.object(forKey: Prefs.hyperKey)
        defer { UserDefaults.standard.set(saved, forKey: Prefs.hyperKey) }
        UserDefaults.standard.set(true, forKey: Prefs.hyperKey)
        #expect(!FooterTicker.tips(day: 0).contains { $0.id == "hyper" })
        UserDefaults.standard.set(false, forKey: Prefs.hyperKey)
        #expect(FooterTicker.tips(day: 0).contains { $0.id == "hyper" })
        // A different tip leads each day.
        let tips = FooterTicker.tips(day: 0)
        #expect(FooterTicker.tips(day: 1).first?.id == tips.dropFirst().first?.id)
    }
}
