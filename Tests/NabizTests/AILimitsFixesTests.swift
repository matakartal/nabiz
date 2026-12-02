// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation
import Testing
@testable import Nabiz

/// Kept limits whose window has reset since, Codex's per-model windows, and the chat's notifications in a run
/// without an app bundle.
@MainActor
@Suite("AI limits fixes")
struct AILimitsFixesTests {
    init() {
        Prefs.registerDefaults()
        UserDefaults.standard.set("en", forKey: Prefs.language)
    }

    @Test func aKeptWindowThatHasResetShowsNothingUsed() {
        let now = Date(timeIntervalSince1970: 2_000_000_000)
        var good = AIStatus(account: AIAccount(provider: .claude))
        good.limits = [
            AILimit(id: "claude.five_hour", label: "5-hour", used: 0.95, resetsAt: now.addingTimeInterval(-60), period: 5 * 3600),
            AILimit(id: "claude.seven_day", label: "Weekly", used: 0.4, resetsAt: now.addingTimeInterval(86_400), primary: true,
                    period: 7 * 86_400),
        ]
        good.limits[0].pace = PaceReading(status: .behind, projected: 1.4, expected: 0.9, runway: 300, unusedNearReset: false)
        #expect(good.limits[0].burningFast)
        var failed = AIStatus(account: good.account)
        failed.problem = "Could not connect"
        let kept = failed.keepingLimits(of: good, now: now)
        #expect(kept.stale)
        // The 5-hour window started over while offline: no old 95%, no "burning fast" from before the reset.
        #expect(kept.limits[0].used == 0)
        #expect(kept.limits[0].resetsAt == nil)
        #expect(!kept.limits[0].burningFast)
        // The weekly one is still running: kept as it was.
        #expect(kept.limits[1].used == 0.4)
        #expect(kept.limits[1].primary)
    }

    /// Codex's answer also lists caps on single models ("additional_rate_limits"): they're named after the model,
    /// never the main window, and don't count as the account being full.
    @Test func codexModelCapsAreNamedAndNeverTheMainWindow() throws {
        let now = Date(timeIntervalSince1970: 2_000_000_000)
        func window(_ used: Double, _ seconds: Int) -> [String: Any] {
            ["used_percent": used, "limit_window_seconds": seconds, "reset_after_seconds": 600]
        }
        let json: [String: Any] = [
            "plan_type": "plus",
            "rate_limit": ["primary_window": window(10, 18_000), "secondary_window": window(30, 604_800)],
            "additional_rate_limits": [
                ["limit_name": "GPT-5.3-Codex-Spark", "metered_feature": "codex_bengalfox",
                 "rate_limit": ["primary_window": window(95, 18_000), "secondary_window": window(60, 604_800)]],
            ],
        ]
        let limits = AIFetch.codexLimits(json, now: now)
        #expect(limits.map(\.id) == [
            "codex.rate_limit.primary_window", "codex.rate_limit.secondary_window",
            "codex.additional_rate_limits.0.rate_limit.primary_window", "codex.additional_rate_limits.0.rate_limit.secondary_window",
        ])
        #expect(limits.filter(\.primary).map(\.id) == ["codex.rate_limit.secondary_window"])
        #expect(limits[2].label == "GPT-5.3-Codex-Spark · 5-hour")
        #expect(limits[3].label == "GPT-5.3-Codex-Spark · Weekly")
        #expect(limits[2].scoped && !limits[0].scoped)
        #expect(limits[0].resetsAt == now.addingTimeInterval(600))

        var status = AIStatus(account: AIAccount(provider: .codex))
        status.limits = limits
        let fullness = try #require(AISwitch.fullness(status))
        #expect(abs(fullness - 0.3) < 0.0001)
    }

    @Test func codexWithoutModelCapsIsUnchanged() {
        let json: [String: Any] = ["rate_limit": [
            "secondary_window": ["used_percent": 30, "limit_window_seconds": 604_800],
            "primary_window": ["used_percent": 10, "limit_window_seconds": 18_000],
        ]]
        let limits = AIFetch.codexLimits(json)
        #expect(limits.map(\.label) == ["5-hour", "Weekly"])
        #expect(limits.map(\.primary) == [false, true])
    }

    /// `swift test` runs without an app bundle, where the notification centre stops the process.
    @Test func clearingAChatsNotificationWithoutAnAppBundleDoesNothing() {
        #expect(!AINotifications.hasNotificationCenter)
        AINotifications.clear(UUID())
    }
}
