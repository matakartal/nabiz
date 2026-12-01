// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation
import Testing
@testable import Nabiz

/// Health's screen time: minutes kept as bits, runs with short pauses bridged, the stretch carrying past midnight,
/// and the night read from the last evening minute and the first morning one.
@Suite("Screen time")
struct ScreenTimeTests {
    private func day(_ ranges: [Range<Int>]) -> Data {
        var bits = ScreenTimeMath.emptyDay
        for range in ranges { for minute in range { ScreenTimeMath.set(&bits, minute) } }
        return bits
    }

    @Test func minutesAreCounted() {
        let bits = day([60..<90, 600..<601])
        #expect(ScreenTimeMath.count(bits) == 31)
        #expect(ScreenTimeMath.isSet(bits, 60) && !ScreenTimeMath.isSet(bits, 90))
    }

    @Test func shortPausesDontEndASession() {
        // 9:00–10:00, a 3-minute pause, 10:03–10:30, then a 20-minute break.
        let bits = day([540..<600, 603..<630, 650..<660])
        #expect(ScreenTimeMath.sessions(bits) == [540..<630, 650..<660])
        #expect(ScreenTimeMath.longestStretch(bits) == 90)
    }

    @Test func theStretchCarriesPastMidnight() {
        let yesterday = day([1400..<1440])
        let today = day([0..<30])
        #expect(ScreenTimeMath.stretch(endingAt: 29, today: today, yesterday: yesterday) == 70)
        // A break in between ends it.
        let rested = day([20..<30])
        #expect(ScreenTimeMath.stretch(endingAt: 29, today: rested, yesterday: yesterday) == 10)
    }

    @Test func theNightIsTheLongestPauseAcrossMidnight() {
        // Last at the Mac 23:40, back at 07:30.
        let evening = day([1200..<1420])
        let morning = day([450..<600])
        let night = ScreenTimeMath.night(evening: evening, morning: morning)
        #expect(night == ScreenTimeMath.Night(bed: 1420, wake: 450))
        #expect(night?.minutes == 470)
        #expect(ScreenTimeMath.clock(night?.bed ?? 0) == "23:40")
        // Past midnight: last at 01:10.
        let late = ScreenTimeMath.night(evening: day([1200..<1440]), morning: day([0..<70, 480..<500]))
        #expect(late?.bed == 1440 + 70 && late?.wake == 480)
        // Not used in the evening: nothing to read.
        #expect(ScreenTimeMath.night(evening: ScreenTimeMath.emptyDay, morning: morning) == nil)
    }

    @Test func durationsRead() {
        #expect(ScreenTimeMath.duration(45).contains("45"))
        #expect(ScreenTimeMath.duration(312).contains("5") && ScreenTimeMath.duration(312).contains("12"))
    }
}
