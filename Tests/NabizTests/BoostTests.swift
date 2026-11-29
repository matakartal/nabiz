// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import CoreGraphics
import Foundation
import Testing
@testable import Nabiz

/// "Speed up" closes only what is forgotten: every reason to keep something must stop it on its own.
@Suite("Speed up")
struct BoostTests {
    private let now = Date()

    /// An app that has sat idle for three hours, watched for a quarter hour: the one case that may close.
    private var idle: AppFacts {
        var app = AppFacts(name: "Idle", memory: 1 << 30)
        app.lastUse = now.addingTimeInterval(-3 * 3600)
        app.watched = 15 * 60
        return app
    }

    @Test func anIdleForgottenAppCanClose() {
        #expect(BoostRules.keep(idle, now: now) == nil)
    }

    @Test func eachSignalKeepsItOpenOnItsOwn() {
        let cases: [(WritableKeyPath<AppFacts, Bool>, KeepReason)] = [
            (\.isProtected, .protected), (\.isFront, .inFront), (\.visible, .visible), (\.microphone, .microphone), (\.sound, .sound),
        ]
        for (flag, reason) in cases {
            var app = idle
            app[keyPath: flag] = true
            #expect(BoostRules.keep(app, now: now) == reason)
        }
    }

    @Test func workInProgressKeepsItOpen() {
        var exporting = idle
        exporting.sleepBlock = "Exporting"
        #expect(BoostRules.keep(exporting, now: now) == .sleepBlock("Exporting"))

        var terminal = idle
        terminal.job = "xcodebuild"
        #expect(BoostRules.keep(terminal, now: now) == .runningJob("xcodebuild"))

        var rendering = idle
        rendering.averageCPU = 0.2
        #expect(BoostRules.keep(rendering, now: now) == .busy)

        // Mostly quiet, but one burst of work in the last ten minutes is still work.
        var burst = idle
        burst.peakCPU = 0.08
        #expect(BoostRules.keep(burst, now: now) == .busy)

        var downloading = idle
        downloading.averageWrite = 5_000_000
        #expect(BoostRules.keep(downloading, now: now) == .writing)
    }

    @Test func recentUseKeepsItOpen() {
        var app = idle
        app.lastUse = now.addingTimeInterval(-90 * 60)
        #expect(BoostRules.keep(app, now: now) == .usedRecently(app.lastUse!))
    }

    @Test func useBeforeTheWatchIsntCalledIdle() {
        let start = now.addingTimeInterval(-30 * 60)
        // Opened five hours ago, never seen in front: it may have been used just before Nabız started watching.
        #expect(ActivityTracker.lastUse(seen: nil, launched: now.addingTimeInterval(-5 * 3600), watchingSince: start) == start)
        // Last seen yesterday, opened again a minute ago: counts from the launch.
        let launch = now.addingTimeInterval(-60)
        #expect(ActivityTracker.lastUse(seen: now.addingTimeInterval(-86_400), launched: launch, watchingSince: start.addingTimeInterval(-86_400)) == launch)
    }

    @Test func aBrowserExtensionsCompanionIsNotAJob() {
        #expect(LiveActivity.isNativeHostArgument("chrome-extension://hehggadaopoacecdllhhajmbjkdcmajg/"))
        #expect(LiveActivity.isNativeHostArgument("--chrome-native-host"))
        #expect(!LiveActivity.isNativeHostArgument("--print"))
    }

    @Test func whatIsntKnownKeepsItOpen() {
        var unknownUse = idle
        unknownUse.lastUse = nil
        #expect(BoostRules.keep(unknownUse, now: now) == .notWatchedYet)

        // Nabız just started: not enough history to call it idle.
        var fresh = idle
        fresh.watched = 3 * 60
        #expect(BoostRules.keep(fresh, now: now) == .notWatchedYet)
    }

    @Test func smallAndBackgroundAppsAreLeftAlone() {
        var small = idle
        small.memory = 100 << 20
        #expect(BoostRules.keep(small, now: now) == .small)

        var agent = idle
        agent.isRegular = false
        #expect(BoostRules.keep(agent, now: now) == .background)
    }

    @Test func finderClaudeAndPasswordAppsAreProtected() {
        #expect(BoostRules.isProtected("com.apple.finder"))
        #expect(BoostRules.isProtected("com.anthropic.claudefordesktop"))
        #expect(BoostRules.isProtected("com.1password.1password"))
        #expect(BoostRules.isProtected(nil))
        #expect(!BoostRules.isProtected("com.example.idle"))
    }

    @Test func simulatorsStayWhileTestedRecordedOrWatched() {
        let old = now.addingTimeInterval(-3600)
        #expect(BoostRules.keepSimulators(lastUse: old, visible: false, job: nil, recording: false, now: now) == nil)
        #expect(BoostRules.keepSimulators(lastUse: old, visible: false, job: "xcodebuild", recording: false, now: now) == .testing("xcodebuild"))
        #expect(BoostRules.keepSimulators(lastUse: old, visible: false, job: nil, recording: true, now: now) == .recording)
        #expect(BoostRules.keepSimulators(lastUse: old, visible: true, job: nil, recording: false, now: now) == .visible)
        let recent = now.addingTimeInterval(-600)
        #expect(BoostRules.keepSimulators(lastUse: recent, visible: false, job: nil, recording: false, now: now) == .usedRecently(recent))
    }

    @Test func aDevServerStaysWhileOpenBusyOrItsProjectChanges() {
        let long = now.addingTimeInterval(-4 * 3600)
        var forgotten = ServerFacts(started: long, connections: 0, cpu: 0, lastChange: long)
        #expect(BoostRules.keepServer(forgotten, now: now) == nil)

        var open = forgotten
        open.connections = 1
        #expect(BoostRules.keepServer(open, now: now) == .browserOpen)

        var compiling = forgotten
        compiling.cpu = 0.3
        #expect(BoostRules.keepServer(compiling, now: now) == .busy)

        var editing = forgotten
        editing.lastChange = now.addingTimeInterval(-600)
        #expect(BoostRules.keepServer(editing, now: now) == .projectChanged)

        var young = forgotten
        young.started = now.addingTimeInterval(-600)
        #expect(BoostRules.keepServer(young, now: now) == .young)

        // An older second copy goes even while the project is being edited, but never while a tab uses it.
        forgotten.olderDuplicate = true
        forgotten.lastChange = now
        forgotten.started = now.addingTimeInterval(-600)
        #expect(BoostRules.keepServer(forgotten, now: now) == nil)
        forgotten.connections = 2
        #expect(BoostRules.keepServer(forgotten, now: now) == .browserOpen)

        // Sockets or CPU that couldn't be read: left alone.
        #expect(BoostRules.keepServer(ServerFacts(started: long, connections: nil, cpu: 0), now: now) == .notWatchedYet)
    }

    @Test func dockerStaysWhileACommandRuns() {
        #expect(BoostRules.keepDocker(commandRunning: true, lastUse: nil, now: now) == .dockerCommand)
        #expect(BoostRules.keepDocker(commandRunning: false, lastUse: nil, now: now) == nil)
    }

    @Test func theDiskIsCleanedOnlyWhenNearlyFull() {
        let gb: UInt64 = 1 << 30
        #expect(BoostRules.diskLow(free: 15 * gb, total: 500 * gb))
        #expect(!BoostRules.diskLow(free: 80 * gb, total: 1000 * gb))
        #expect(!BoostRules.diskLow(free: 30 * gb, total: 100 * gb))
        #expect(!BoostRules.diskLow(free: nil, total: 100 * gb))
    }

    @Test func aRelaxedMacTicksNothing() {
        var system = SystemSnapshot(cpu: 0.1, cores: 8, load: 1, memoryUsed: 8 << 30, memoryTotal: 16 << 30, pressure: .normal,
                                    swapUsed: 0, swapTotal: 0, gpu: nil, diskFree: nil, bootDate: nil, thermal: 0)
        #expect(BoostRules.relaxed(system, cpuBusy: false))
        #expect(!BoostRules.relaxed(system, cpuBusy: true))
        system.pressure = .warning
        #expect(!BoostRules.relaxed(system, cpuBusy: false))
    }

    @Test func aCoveredWindowIsNotVisible() {
        let window = CGRect(x: 0, y: 0, width: 400, height: 400)
        #expect(WindowVisibility.visibleShare(of: window, under: []) == 1)
        #expect(WindowVisibility.visibleShare(of: window, under: [CGRect(x: -10, y: -10, width: 500, height: 500)]) == 0)
        #expect(WindowVisibility.visibleShare(of: window, under: [CGRect(x: 0, y: 0, width: 200, height: 400)]) == 0.5)
    }
}
