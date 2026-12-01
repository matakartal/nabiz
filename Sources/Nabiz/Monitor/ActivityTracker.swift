// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import CoreAudio
import Darwin
import IOKit.pwr_mgt

/// Remembers what each app has been doing, so "Speed up" can tell a forgotten app from one that is working: when it
/// was last in front, and its CPU and disk writes over the last minutes. Fed by the samples Monitor already takes, so
/// it costs nothing extra.
@MainActor
final class ActivityTracker {
    static let shared = ActivityTracker()

    struct Sample { let at: Date; let cpu: Double; let diskWrite: Double }

    /// When each app (by bundle id) was last in front, kept across launches so a restart of Nabız doesn't forget it.
    private var lastUsed: [String: Double]
    /// Per process group, the samples of the last quarter hour.
    private var samples: [String: [Sample]] = [:]
    private var observer: NSObjectProtocol?
    private static let key = "boost.lastUsed"
    private static let keep: TimeInterval = 15 * 60

    /// Since when Nabız has watched without a break. What happened before (or while Nabız wasn't running) is unknown,
    /// so no app counts as unused for longer than this.
    private let watchingSince: Date
    private static let sinceKey = "boost.watchingSince", aliveKey = "boost.alive"

    private init() {
        let defaults = UserDefaults.standard
        let month = Date().timeIntervalSince1970 - 30 * 86_400
        lastUsed = (defaults.dictionary(forKey: Self.key) as? [String: Double] ?? [:]).filter { $0.value > month }
        // A relaunch within five minutes (an update, a rebuild) carries on the watch; a longer gap starts over.
        let alive = defaults.double(forKey: Self.aliveKey), since = defaults.double(forKey: Self.sinceKey)
        if alive > 0, since > 0, Date().timeIntervalSince1970 - alive < 300 {
            watchingSince = Date(timeIntervalSince1970: since)
        } else {
            watchingSince = Date()
            defaults.set(watchingSince.timeIntervalSince1970, forKey: Self.sinceKey)
        }
        defaults.set(Date().timeIntervalSince1970, forKey: Self.aliveKey)
        markFront(NSWorkspace.shared.frontmostApplication)
        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            MainActor.assumeIsolated {
                // The app that just lost the front was in use until now.
                if let previous = self?.front { self?.lastUsed[previous] = Date().timeIntervalSince1970 }
                self?.markFront(app)
            }
        }
    }

    private var front: String?

    private func markFront(_ app: NSRunningApplication?) {
        front = app?.bundleIdentifier
        guard let id = front else { return }
        lastUsed[id] = Date().timeIntervalSince1970
        saveLastUsed()
    }

    private var lastUsedSaved = Date.distantPast
    private var aliveSaved = Date.distantPast

    /// At most once a minute: every write wakes everything that follows the settings.
    private func saveLastUsed(force: Bool = false) {
        guard force || Date().timeIntervalSince(lastUsedSaved) >= 60 else { return }
        lastUsedSaved = Date()
        UserDefaults.standard.set(lastUsed, forKey: Self.key)
    }

    /// When the app was last in front: now if it is in front, else the last time it left the front. Never earlier
    /// than its launch (it was just opened) or than the start of Nabız's watch (it may have been used before that).
    func lastUse(of app: NSRunningApplication) -> Date? {
        guard let id = app.bundleIdentifier else { return nil }
        if id == front { return Date() }
        let seen = lastUsed[id].map { Date(timeIntervalSince1970: $0) }
        return Self.lastUse(seen: seen, launched: app.launchDate, watchingSince: watchingSince)
    }

    nonisolated static func lastUse(seen: Date?, launched: Date?, watchingSince: Date) -> Date {
        [seen, launched, watchingSince].compactMap { $0 }.max() ?? watchingSince
    }

    func record(_ groups: [ProcessGroup], at now: Date = Date()) {
        if now.timeIntervalSince(aliveSaved) >= 60 {
            aliveSaved = now
            UserDefaults.standard.set(now.timeIntervalSince1970, forKey: Self.aliveKey)
        }
        for group in groups {
            var list = samples[group.id] ?? []
            list.append(Sample(at: now, cpu: group.cpu, diskWrite: group.diskWrite))
            list.removeAll { now.timeIntervalSince($0.at) > Self.keep }
            samples[group.id] = list
        }
        // Groups that are gone (the app quit) drop out once their last sample ages away.
        samples = samples.filter { !$0.value.isEmpty && now.timeIntervalSince($0.value[$0.value.count - 1].at) <= Self.keep }
    }

    func history(_ groupID: String) -> [Sample] { samples[groupID] ?? [] }

    /// Groups that did real work in the last ten minutes (a sample at 5% of the machine or more), by id.
    func busyGroups(now: Date = Date()) -> Set<String> {
        Set(samples.filter { $0.value.contains { now.timeIntervalSince($0.at) <= BoostRules.watchFor && $0.cpu >= BoostRules.idlePeakCPU } }.keys)
    }
}

/// What an app is doing right now, read from the system at the moment of the check (not remembered).
struct LiveActivity: Sendable {
    /// Processes holding a sleep block (video, a download, a build, a backup), with the block's name.
    var sleepBlocks: [pid_t: String] = [:]
    var playingAudio: Set<pid_t> = []
    var usingMic: Set<pid_t> = []
    /// Each process's parent, for finding what an app has started.
    var parents: [pid_t: pid_t] = [:]
    /// Running process names, for "is a build or a debug session running".
    var names: [pid_t: String] = [:]

    /// Reads it all off the main thread: a few milliseconds.
    static func read() -> LiveActivity {
        var live = LiveActivity()
        // Each signal is credited to the process and to the app it works for (Safari for its WebKit helper).
        for (pid, name) in Self.sleepBlocks() {
            live.sleepBlocks[pid] = name
            live.sleepBlocks[responsible(for: pid)] = name
        }
        let (output, input) = Self.audio()
        live.playingAudio = Set(output.flatMap { [$0, responsible(for: $0)] })
        live.usingMic = Set(input.flatMap { [$0, responsible(for: $0)] })
        for pid in ProcInfo.allPIDs() where pid > 0 {
            guard let info = ProcInfo.bsdInfo(pid) else { continue }
            live.parents[pid] = pid_t(info.pbi_ppid)
            live.names[pid] = ProcInfo.name(info)
        }
        return live
    }

    /// The app a helper works for: Safari for the WebKit process playing its video. Uses the same call Activity
    /// Monitor does; when it isn't there, the process stands for itself.
    nonisolated static func responsible(for pid: pid_t) -> pid_t {
        guard let lookup = responsibleLookup else { return pid }
        let owner = lookup(pid)
        return owner > 0 ? owner : pid
    }

    private typealias Lookup = @convention(c) (pid_t) -> pid_t
    private nonisolated static let responsibleLookup: Lookup? = {
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_get_pid_responsible_for_pid") else { return nil }
        return unsafeBitCast(symbol, to: Lookup.self)
    }()

    private static func sleepBlocks() -> [pid_t: String] {
        var unmanaged: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsByProcess(&unmanaged) == kIOReturnSuccess,
              let dict = unmanaged?.takeRetainedValue() as? [NSNumber: [[String: Any]]] else { return [:] }
        var result: [pid_t: String] = [:]
        for (pid, assertions) in dict {
            for assertion in assertions {
                // A daemon (audio, a download) may hold it on behalf of the app; credit the app.
                let owner = (assertion["AssertionOnBehalfOfPID"] as? NSNumber)?.int32Value ?? pid.int32Value
                let name = assertion["AssertName"] as? String ?? assertion["AssertType"] as? String ?? ""
                result[owner] = name
            }
        }
        return result
    }

    /// Processes playing sound or listening to the microphone, from Core Audio's list of its clients.
    private static func audio() -> (output: Set<pid_t>, input: Set<pid_t>) {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyProcessObjectList,
                                                 mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        let system = AudioObjectID(kAudioObjectSystemObject)
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr, size > 0 else { return ([], []) }
        var objects = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &objects) == noErr else { return ([], []) }
        var output: Set<pid_t> = [], input: Set<pid_t> = []
        for object in objects {
            guard let pid: pid_t = value(object, kAudioProcessPropertyPID) else { continue }
            if let on: UInt32 = value(object, kAudioProcessPropertyIsRunningOutput), on != 0 { output.insert(pid) }
            if let on: UInt32 = value(object, kAudioProcessPropertyIsRunningInput), on != 0 { input.insert(pid) }
        }
        return (output, input)
    }

    private static func value<T>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> T? {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var size = UInt32(MemoryLayout<T>.size)
        let pointer = UnsafeMutablePointer<T>.allocate(capacity: 1)
        defer { pointer.deallocate() }
        guard AudioObjectGetPropertyData(object, &address, 0, nil, &size, pointer) == noErr else { return nil }
        return pointer.pointee
    }

    /// What keeps an app busy right now, the first found: the microphone, sound, a sleep block, a job it started.
    func busyReason(pids: Set<pid_t>, main: pid_t?, bundle: String?, busyTools: Set<String>) -> KeepReason? {
        if !pids.isDisjoint(with: usingMic) { return .microphone }
        if !pids.isDisjoint(with: playingAudio) { return .sound }
        if let block = pids.lazy.compactMap({ sleepBlocks[$0] }).first { return .sleepBlock(block) }
        if let main, let bundle, let job = job(under: main, bundle: bundle, busyTools: busyTools) { return .runningJob(job) }
        return nil
    }

    /// Work an app has started outside itself: a command typed in its terminal, a coding agent or build tool, or any
    /// helper that used the processor in the last minutes. Its own helpers, idle language servers and a browser
    /// extension's companion (a native messaging host) don't count.
    func job(under pid: pid_t, bundle: String, busyTools: Set<String>) -> String? {
        for child in descendants(of: pid) {
            guard let path = ProcInfo.executable(child), !path.hasPrefix(bundle + "/") else { continue }
            let name = (path as NSString).lastPathComponent
            guard !BoostRules.shells.contains(name) else { continue }
            if ProcInfo.arguments(child).contains(where: Self.isNativeHostArgument) { continue }
            let typed = parents[child].flatMap { names[$0] }.map { BoostRules.shells.contains($0) } ?? false
            if typed || BoostRules.jobNames.contains(name) || busyTools.contains("tool:" + name) { return name }
        }
        return nil
    }

    /// How a browser starts an extension's companion: with the extension's origin, or a "native host" flag (Claude's).
    nonisolated static func isNativeHostArgument(_ argument: String) -> Bool {
        argument.hasPrefix("chrome-extension://") || argument.hasPrefix("moz-extension://") || argument.contains("native-host")
            || argument.contains("native-messaging")
    }

    /// Processes started by `root` (children, grandchildren…).
    func descendants(of root: pid_t) -> [pid_t] {
        var children: [pid_t: [pid_t]] = [:]
        for (pid, parent) in parents { children[parent, default: []].append(pid) }
        var result: [pid_t] = [], queue = children[root] ?? []
        while let next = queue.popLast() {
            result.append(next)
            queue.append(contentsOf: children[next] ?? [])
        }
        return result
    }
}
