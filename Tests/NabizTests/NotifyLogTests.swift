// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation
import Testing
@testable import Nabiz

@Suite("Notification log")
@MainActor
struct NotifyLogTests {
    /// The same alert comes at most once per its time, and again once the condition is over and back.
    @Test func coolsDownAndForgets() {
        let defaults = UserDefaults(suiteName: "test.notifyLog.\(UUID().uuidString)")!
        let start = Date(timeIntervalSince1970: 1_000_000)
        #expect(NotifyLog.allow("memory", every: 3600, now: start, defaults: defaults))
        #expect(!NotifyLog.allow("memory", every: 3600, now: start.addingTimeInterval(600), defaults: defaults))
        #expect(NotifyLog.allow("memory", every: 3600, now: start.addingTimeInterval(3601), defaults: defaults))
        #expect(NotifyLog.allow("disk", every: 86_400, now: start, defaults: defaults))
        NotifyLog.forget("disk", defaults: defaults)
        #expect(NotifyLog.allow("disk", every: 86_400, now: start.addingTimeInterval(60), defaults: defaults))
    }

    /// "Almost used" stays quiet in a window "burning fast" already warned of.
    @Test func burnCountsForTheWindow() {
        let defaults = UserDefaults(suiteName: "test.aiAlertLog.\(UUID().uuidString)")!
        let reset = Date(timeIntervalSince1970: 2_000_000)
        #expect(!AIAlertLog.wasSent("burn", limit: "claude.five_hour", resetsAt: reset, defaults: defaults))
        #expect(AIAlertLog.shouldSend("burn", limit: "claude.five_hour", resetsAt: reset, defaults: defaults))
        #expect(AIAlertLog.wasSent("burn", limit: "claude.five_hour", resetsAt: reset.addingTimeInterval(120), defaults: defaults))
        #expect(!AIAlertLog.wasSent("burn", limit: "claude.five_hour", resetsAt: reset.addingTimeInterval(5 * 3600), defaults: defaults))
    }

    /// A reset is news only after the limit had nearly run out.
    @Test func resetOnlyAfterNearlyEmpty() {
        let old = Date(timeIntervalSince1970: 3_000_000), next = old.addingTimeInterval(5 * 3600)
        #expect(!AIResetRule.didReset(before: (0.6, old), now: (0, next)))
        #expect(AIResetRule.didReset(before: (0.95, old), now: (0, next)))
    }
}
