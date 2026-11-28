// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation
import Testing
@testable import Nabiz

/// What the AI limits keep, pick and announce when readings fail, accounts compete or windows reset.
@Suite("AI limits")
struct AILimitsTests {
    @Test func grokRenewsOnlyAtXAI() {
        #expect(AIFetch.grokTokenURL("https://auth.x.ai")?.absoluteString == "https://auth.x.ai/oauth2/token")
        #expect(AIFetch.grokTokenURL("https://auth.x.ai/")?.absoluteString == "https://auth.x.ai/oauth2/token")
        for bad in ["http://auth.x.ai", "https://evil.example", "https://x.ai.evil.example", "https://evilx.ai", "auth.x.ai", ""] {
            #expect(AIFetch.grokTokenURL(bad) == nil, "\(bad)")
        }
    }

    private func status(_ account: AIAccount, used: [Double], problem: String? = nil) -> AIStatus {
        var status = AIStatus(account: account)
        status.limits = used.enumerated().map { AILimit(id: "l\($0.offset)", label: "L", used: $0.element, resetsAt: nil, primary: $0.offset == 0) }
        status.problem = problem
        return status
    }

    @Test func aFailedReadingKeepsTheLastGoodLimits() {
        let account = AIAccount(provider: .claude)
        var good = status(account, used: [0.4])
        good.plan = "Max"
        good.readAt = Date(timeIntervalSince1970: 1_000)
        let failed = status(account, used: [], problem: "Could not connect")
        let kept = failed.keepingLimits(of: good)
        #expect(kept.limits.map(\.used) == [0.4])
        #expect(kept.stale)
        #expect(kept.plan == "Max")
        #expect(kept.readAt == good.readAt)
        #expect(kept.problem == "Could not connect")
        // Nothing to keep, or a good reading: unchanged.
        #expect(!failed.keepingLimits(of: nil).stale)
        #expect(!good.keepingLimits(of: good).stale)
    }

    @Test func theMenuBarFollowsTheTightestAccountUnlessOneIsPicked() {
        let personal = AIAccount(provider: .claude)
        let work = AIAccount(provider: .codex)
        let statuses = [status(personal, used: [0.3]), status(work, used: [0.8]), status(AIAccount(provider: .gemini), used: [])]
        #expect(AIFeatured.pick(statuses, account: AIFeatured.tightest)?.status.id == work.id)
        #expect(AIFeatured.pick(statuses, account: personal.id)?.status.id == personal.id)
        // An account that is gone falls back on the tightest.
        #expect(AIFeatured.pick(statuses, account: "gone")?.status.id == work.id)
        #expect(AIFeatured.pick([], account: AIFeatured.tightest) == nil)
    }

    @Test func claudeLimitsAreKeyedByWhatTheyAre() {
        var taken: Set<String> = []
        let all = AIFetch.claudeLimitID(group: "weekly", kind: "weekly_all", model: nil, taken: &taken)
        let opus = AIFetch.claudeLimitID(group: "weekly", kind: "weekly_model", model: "Claude Opus 4", taken: &taken)
        let again = AIFetch.claudeLimitID(group: "weekly", kind: "weekly_model", model: "Claude Opus 4", taken: &taken)
        #expect(all == "claude.weekly.weekly_all")
        #expect(opus == "claude.weekly.weekly_model.claude-opus-4")
        #expect(again == "claude.weekly.weekly_model.claude-opus-4.2")
    }

    @Test func aFullAccountPointsToOneWithRoom() {
        let main = AIAccount(provider: .claude)
        let second = AIAccount(provider: .claude, folder: "/tmp/.claude-two")
        // The 5-hour window counts when it is the fuller one; a per-model cap (not primary, no period) doesn't.
        var full = status(main, used: [0.5])
        full.limits.append(AILimit(id: "five", label: "5-hour", used: 0.9, resetsAt: nil, period: 5 * 3600))
        full.limits.append(AILimit(id: "model", label: "Fable", used: 1, resetsAt: nil))
        let roomy = status(second, used: [0.2])
        #expect(AISwitch.fullness(full) == 0.9)
        let pick = AISwitch.suggestion([full, roomy])
        #expect(pick?.from.id == main.id && pick?.to.id == second.id)
        // Nothing to say when no one is nearly out, or the other one is busy too, or it is another provider.
        #expect(AISwitch.suggestion([status(main, used: [0.7]), roomy]) == nil)
        #expect(AISwitch.suggestion([full, status(second, used: [0.7])]) == nil)
        #expect(AISwitch.suggestion([full, status(AIAccount(provider: .codex), used: [0.1])]) == nil)
    }

    @Test func ultraHidesTheFiveHourWindow() {
        #expect(AIFetch.hidesFiveHour(plan: "Ultra", limitID: "claude.five_hour"))
        #expect(AIFetch.hidesFiveHour(plan: "Ultra", limitID: "claude.session.session_all"))
        #expect(!AIFetch.hidesFiveHour(plan: "Ultra", limitID: "claude.weekly.weekly_all"))
        #expect(!AIFetch.hidesFiveHour(plan: "Max 20x", limitID: "claude.five_hour"))
        #expect(!AIFetch.hidesFiveHour(plan: nil, limitID: "claude.five_hour"))
    }

    @Test func theSessionLimitIsNotShownTwiceNextToFiveHour() {
        let reset = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(AIFetch.isFiveHourRepeat(group: "session", model: nil, resetsAt: nil, fiveHourReset: reset))
        #expect(AIFetch.isFiveHourRepeat(group: "other", model: nil, resetsAt: reset.addingTimeInterval(1), fiveHourReset: reset))
        #expect(!AIFetch.isFiveHourRepeat(group: "session", model: nil, resetsAt: reset, fiveHourReset: nil))
        #expect(!AIFetch.isFiveHourRepeat(group: "weekly", model: nil, resetsAt: reset, fiveHourReset: reset))
        #expect(!AIFetch.isFiveHourRepeat(group: "session", model: "Fable", resetsAt: reset, fiveHourReset: reset))
    }

    @Test func burningFastNeedsEnoughOfTheWindowAndHalfTheLimitGone() {
        let now = Date()
        let week: TimeInterval = 7 * 86_400
        func limit(used: Double, hoursIn: Double) -> AILimit {
            let resets = now.addingTimeInterval(week - hoursIn * 3600)
            var limit = AILimit(id: "x", label: "W", used: used, resetsAt: resets, period: week)
            limit.pace = PaceModel.read(used: used, resetsAt: resets, period: week, recentRate: nil, now: now)
            return limit
        }
        // 4 hours into the week (2%) with 60% used: on pace to run out, but too early to be sure.
        let early = limit(used: 0.6, hoursIn: 4)
        #expect(early.pace?.status == .behind)
        #expect(!early.burningFast)
        // A day in (14%) with 60% used: sure.
        #expect(limit(used: 0.6, hoursIn: 24).burningFast)
        // A day in with 30% used: behind, but more than half is left.
        let light = limit(used: 0.3, hoursIn: 24)
        #expect(light.pace?.status == .behind)
        #expect(!light.burningFast)
    }

    @Test func aResetIsAnnouncedOnlyWhenItMatters() {
        let old = Date(timeIntervalSince1970: 1_000_000)
        let next = old.addingTimeInterval(7 * 86_400)
        #expect(AIResetRule.didReset(before: (0.9, old), now: (0.02, next)))
        // Barely used before: nothing worth saying.
        #expect(!AIResetRule.didReset(before: (0.3, old), now: (0, next)))
        // The provider corrected the number in the same window.
        #expect(!AIResetRule.didReset(before: (0.9, old), now: (0.5, old.addingTimeInterval(60))))
        // Still climbing.
        #expect(!AIResetRule.didReset(before: (0.6, old), now: (0.7, old)))
    }

    @Test func agesReadShort() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        UserDefaults.standard.set("en", forKey: Prefs.language)
        #expect(Format.ago(now.addingTimeInterval(-20), now: now) == "just now")
        #expect(Format.ago(now.addingTimeInterval(-12 * 60), now: now) == "12m ago")
        #expect(Format.ago(now.addingTimeInterval(-3 * 3600), now: now) == "3h ago")
    }
}
