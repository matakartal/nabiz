// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import Observation

// "Speed up": one tap that closes what was left running and forgotten, and nothing that is working. Every candidate
// is checked for a reason to stay open; one reason is enough, and a fact that can't be read counts as a reason.

/// Why something stays open. The first one found is shown next to it.
enum KeepReason: Equatable, Sendable {
    case protected, background, inFront, usedRecently(Date), visible, small, notWatchedYet
    case microphone, sound, sleepBlock(String), runningJob(String), busy, writing
    case testing(String), recording, browserOpen, projectChanged, young, dockerCommand

    var text: String {
        switch self {
        case .protected: L("kapatılmayacaklar listesinde", "on the never-close list")
        case .background: L("arka plan uygulaması", "a background app")
        case .inFront: L("şu an kullanıyorsun", "in use right now")
        case .usedRecently(let date): L("\(Format.duration(Date().timeIntervalSince(date))) önce kullandın", "used \(Format.duration(Date().timeIntervalSince(date))) ago")
        case .visible: L("ekranda görünüyor", "showing on screen")
        case .small: L("az bellek kullanıyor", "uses little memory")
        case .notWatchedYet: L("henüz yeterince izlenmedi", "not watched long enough yet")
        case .microphone: L("mikrofon açık", "using the microphone")
        case .sound: L("ses çalıyor", "playing sound")
        case .sleepBlock: L("bir iş sürüyor (uykuyu engelliyor)", "busy (keeping the Mac awake)")
        case .runningJob(let name): L("\(name) çalıştırıyor", "running \(name)")
        case .busy: L("işlemciyi kullanıyor", "using the processor")
        case .writing: L("diske yazıyor", "writing to disk")
        case .testing(let name): L("\(name) çalışıyor", "\(name) is running")
        case .recording: L("kaydediliyor", "being recorded")
        case .browserOpen: L("tarayıcıda açık", "open in a browser")
        case .projectChanged: L("projede yeni değişiklik var", "its project changed recently")
        case .young: L("yeni açıldı", "started recently")
        case .dockerCommand: L("bir Docker komutu çalışıyor", "a Docker command is running")
        }
    }
}

/// Everything known about one running app at the moment of the check.
struct AppFacts: Sendable {
    var name: String
    var memory: UInt64
    var isRegular = true
    var isProtected = false
    var isFront = false
    var lastUse: Date?
    /// How long its CPU and disk writes have been watched.
    var watched: TimeInterval = 0
    /// Share of the whole machine, averaged over the watched time, and the highest single sample.
    var averageCPU: Double = 0
    var peakCPU: Double = 0
    /// Bytes per second, averaged over the watched time.
    var averageWrite: Double = 0
    var visible = false
    var microphone = false
    var sound = false
    var sleepBlock: String?
    var job: String?
}

struct ServerFacts: Sendable {
    var started: Date?
    /// nil when the sockets couldn't be read.
    var connections: Int?
    /// Share of one core during the check; nil when it couldn't be measured.
    var cpu: Double?
    var lastChange: Date?
    /// An older copy of a server that runs again, from the same folder with the same tool.
    var olderDuplicate = false
}

enum BoostRules {
    static let idleAfter: TimeInterval = 2 * 3600
    static let minimumMemory: UInt64 = 300 << 20
    static let watchFor: TimeInterval = 10 * 60
    static let simulatorIdleAfter: TimeInterval = 30 * 60
    static let serverIdleAfter: TimeInterval = 3 * 3600
    /// Below 1% of the machine on average and 5% at the peak: an app that is only waiting.
    static let idleCPU = 0.01, idlePeakCPU = 0.05
    /// About 1 MB a minute: caches and settings, not an export or a download.
    static let idleWrite = 1_048_576.0 / 60

    /// nil when the app can go; otherwise the first reason to keep it. Order: what the user chose, what they are
    /// doing, then what the app is doing.
    static func keep(_ app: AppFacts, now: Date = Date()) -> KeepReason? {
        if app.isProtected { return .protected }
        if !app.isRegular { return .background }
        if app.isFront { return .inFront }
        if app.memory < minimumMemory { return .small }
        guard let lastUse = app.lastUse else { return .notWatchedYet }
        if now.timeIntervalSince(lastUse) < idleAfter { return .usedRecently(lastUse) }
        if app.visible { return .visible }
        if app.microphone { return .microphone }
        if app.sound { return .sound }
        if let block = app.sleepBlock { return .sleepBlock(block) }
        if let job = app.job { return .runningJob(job) }
        if app.watched < watchFor { return .notWatchedYet }
        if app.averageCPU >= idleCPU || app.peakCPU >= idlePeakCPU { return .busy }
        if app.averageWrite >= idleWrite { return .writing }
        return nil
    }

    static func keepSimulators(lastUse: Date?, visible: Bool, job: String?, recording: Bool, now: Date = Date()) -> KeepReason? {
        if recording { return .recording }
        if let job { return .testing(job) }
        if visible { return .visible }
        if let lastUse, now.timeIntervalSince(lastUse) < simulatorIdleAfter { return .usedRecently(lastUse) }
        return nil
    }

    static func keepServer(_ server: ServerFacts, now: Date = Date()) -> KeepReason? {
        guard let connections = server.connections, let cpu = server.cpu else { return .notWatchedYet }
        if connections > 0 { return .browserOpen }
        if cpu >= 0.01 { return .busy }
        // A forgotten second copy can go at once; a lone server only after hours with nothing changed.
        if server.olderDuplicate { return nil }
        guard let started = server.started else { return .notWatchedYet }
        if now.timeIntervalSince(started) < serverIdleAfter { return .young }
        if let change = server.lastChange, now.timeIntervalSince(change) < serverIdleAfter { return .projectChanged }
        return nil
    }

    static func keepDocker(commandRunning: Bool, lastUse: Date?, now: Date = Date()) -> KeepReason? {
        if commandRunning { return .dockerCommand }
        if let lastUse, now.timeIntervalSince(lastUse) < simulatorIdleAfter { return .usedRecently(lastUse) }
        return nil
    }

    /// Coding agents and build tools: started by an app, they are work in progress even without a shell around them.
    static let jobNames: Set<String> = ["claude", "claude.exe", "codex", "gemini", "aider", "cursor-agent", "opencode", "goose",
                                        "xcodebuild", "swift-build", "swift-frontend", "cargo", "rustc", "make", "cmake", "ninja",
                                        "gradle", "ffmpeg", "yt-dlp", "rsync", "git", "docker", "brew"]
    /// Shells and the login wrapper a terminal starts on its own.
    static let shells: Set<String> = ["zsh", "bash", "sh", "fish", "login", "nu", "pwsh", "dash", "tcsh", "csh", "ksh"]
    /// A build, test or debug session using a simulator.
    static let simulatorJobs: Set<String> = ["xcodebuild", "xctest", "debugserver", "lldb-rpc-server", "simctl",
                                             "idb_companion", "maestro", "appium", "detox"]
    static let dockerCommands: Set<String> = ["docker", "docker-compose", "docker-buildx", "com.docker.cli"]

    /// Apps never closed: Finder, Nabız, Claude (it would end this kind of session) and password apps.
    static let alwaysKept: Set<String> = ["com.apple.finder", "com.anthropic.claudefordesktop", "com.apple.dock",
                                          Bundle.main.bundleIdentifier ?? "app.nabiz.menubar"]

    /// The user's never-close list, comma separated bundle ids.
    static var neverClose: Set<String> {
        Set(Prefs.string(Prefs.boostNeverClose).split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }).subtracting([""])
    }

    static func isProtected(_ bundleID: String?) -> Bool {
        guard let bundleID else { return true }
        return alwaysKept.contains(bundleID) || neverClose.contains(bundleID) || ScreenPrivacy.isPrivate(bundle: bundleID)
    }

    /// The Mac has room: memory normal, swap not full, CPU not pinned and not hot. Then nothing is ticked.
    static func relaxed(_ system: SystemSnapshot, cpuBusy: Bool) -> Bool {
        let swapFull = system.swapTotal > 0 && system.swapFraction > 0.6 && system.swapUsed >= 2 << 30
        return system.pressure == .normal && !swapFull && !cpuBusy && system.thermal < ProcessInfo.ThermalState.serious.rawValue
    }

    /// Nearly full: under 10% free and under 20 GB (80 GB free on a big disk is plenty).
    static func diskLow(free: UInt64?, total: UInt64?) -> Bool {
        guard let free, let total, total > 0 else { return false }
        return Double(free) < min(Double(total) * 0.10, 20 * 1_073_741_824)
    }
}

/// One line of the plan: something that can be closed, or is left open with its reason.
struct BoostItem: Identifiable, Sendable {
    enum Target: Hashable, Sendable {
        case app(String), simulators, server(pid_t), docker, disk
    }

    let target: Target
    let name: String
    let memory: UInt64
    let keep: KeepReason?
    /// The .app whose icon the row shows.
    var bundlePath: String?

    var id: String {
        switch target {
        case .app(let path): "app:" + path
        case .simulators: "simulators"
        case .server(let pid): "server:\(pid)"
        case .docker: "docker"
        case .disk: "disk"
        }
    }
}

struct BoostResult: Sendable {
    var closed: [BoostItem] = []
    /// Apps that were asked to quit and are still open (most likely asking about an unsaved document).
    var waiting: [String] = []
    /// Things that started working between the plan and the tap, so they were left alone.
    var leftAlone: [String] = []
    var freed: UInt64 = 0
    var cleanedDisk = false
    /// What "Reopen" brings back: apps, booted simulators, Docker.
    var reopenApps: [URL] = []
    var reopenSimulators: [String] = []
}

@MainActor
@Observable
final class BoostStore {
    static let shared = BoostStore()

    enum Phase { case idle, scanning, ready, running, done }

    private(set) var phase: Phase = .idle
    private(set) var items: [BoostItem] = []
    private(set) var relaxed = false
    private(set) var result: BoostResult?
    /// Ids the user unticked (or, when the Mac is relaxed, ticked).
    var toggled: Set<String> = []

    var closable: [BoostItem] { items.filter { $0.keep == nil } }
    var kept: [BoostItem] { items.filter { $0.keep != nil } }

    func isSelected(_ item: BoostItem) -> Bool { relaxed ? toggled.contains(item.id) : !toggled.contains(item.id) }
    var selected: [BoostItem] { closable.filter(isSelected) }

    func toggle(_ item: BoostItem) {
        if toggled.contains(item.id) { toggled.remove(item.id) } else { toggled.insert(item.id) }
    }

    func reset() {
        phase = .idle
        items = []
        result = nil
        toggled = []
    }

    func scan(_ monitor: Monitor) {
        guard phase != .scanning, phase != .running else { return }
        phase = .scanning
        result = nil
        toggled = []
        Task {
            let plan = await Self.plan(monitor)
            items = plan.items
            relaxed = plan.relaxed
            phase = .ready
        }
    }

    /// Checks everything again, then closes only what is still ticked and still idle.
    func run(_ monitor: Monitor) {
        guard phase == .ready else { return }
        let wanted = Set(selected.map(\.id))
        guard !wanted.isEmpty else { return }
        phase = .running
        Task {
            let fresh = await Self.plan(monitor)
            var result = BoostResult()
            let now = Dictionary(fresh.items.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            var go: [BoostItem] = []
            for id in wanted {
                guard let item = now[id], item.keep == nil else {
                    result.leftAlone.append(items.first { $0.id == id }?.name ?? id)
                    continue
                }
                go.append(item)
            }
            await Self.close(go, monitor: monitor, into: &result)
            self.result = result
            items = []
            phase = .done
            await monitor.tick(forceSimulators: true)
        }
    }

    /// Brings back what the last run closed: apps open in the background, simulators boot again.
    func reopen() {
        guard let result else { return }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        for url in result.reopenApps { NSWorkspace.shared.openApplication(at: url, configuration: configuration) }
        let simulators = result.reopenSimulators
        if !simulators.isEmpty {
            Task.detached(priority: .userInitiated) {
                for id in simulators { _ = Shell.run("/usr/bin/xcrun", ["simctl", "boot", id], usePath: false, timeout: 60) }
            }
            if let app = ProcessSampler.simulatorApp { NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: app), configuration: configuration) }
        }
        self.result = nil
        phase = .idle
        Monitor.panelActions.flash(L("Geri açılıyor", "Reopening"))
    }

    // MARK: Plan

    private static func plan(_ monitor: Monitor) async -> (items: [BoostItem], relaxed: Bool) {
        await monitor.refreshDevServers()
        let groups = monitor.groups
        let servers = monitor.devServers
        let tracker = ActivityTracker.shared
        let own = ProcessInfo.processInfo.processIdentifier
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let apps = NSWorkspace.shared.runningApplications.filter { $0.processIdentifier != own && !$0.isTerminated }
        let simulatorApp = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.iphonesimulator").first
        let dockerApp = NSRunningApplication.runningApplications(withBundleIdentifier: "com.docker.docker").first
        let simulatorUse = simulatorApp.flatMap(tracker.lastUse(of:))
        let simulatorPID = simulatorApp?.processIdentifier
        let dockerUse = dockerApp.flatMap(tracker.lastUse(of:))
        let recording = SimTools.shared.recording != nil
        let idleDocker = monitor.idleDocker
        let system = monitor.system
        let cpuBusy = monitor.busySince != nil

        struct Candidate: Sendable {
            let path: String, bundleID: String?, pid: pid_t, name: String, regular: Bool, front: Bool, lastUse: Date?
        }
        let candidates = apps.compactMap { app -> Candidate? in
            guard let path = app.bundleURL?.path else { return nil }
            return Candidate(path: path, bundleID: app.bundleIdentifier, pid: app.processIdentifier,
                             name: app.localizedName ?? (path as NSString).lastPathComponent, regular: app.activationPolicy == .regular,
                             front: app.processIdentifier == front, lastUse: tracker.lastUse(of: app))
        }
        let protected = Dictionary(candidates.map { ($0.path, BoostRules.isProtected($0.bundleID)) }, uniquingKeysWith: { $0 || $1 })
        let histories = Dictionary(uniqueKeysWithValues: Set(candidates.map(\.path)).map { ($0, tracker.history($0)) })
        let busyTools = tracker.busyGroups()
        let groupByPath = Dictionary(groups.filter { $0.kind == .app }.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })

        return await Task.detached(priority: .userInitiated) {
            let live = LiveActivity.read()
            let visible = WindowVisibility.visiblePIDs(excluding: own)
            let now = Date()
            var items: [BoostItem] = []

            let visibleOwners = Set(visible.flatMap { [$0, LiveActivity.responsible(for: $0)] })

            // Apps: one row per bundle, so two copies of an app are one decision.
            var seen = Set<String>()
            for app in candidates where seen.insert(app.path).inserted {
                let group = groupByPath[app.path]
                let pids = Set((group?.pids ?? []) + [app.pid])
                let samples = histories[app.path] ?? []
                var facts = AppFacts(name: app.name, memory: group?.memory ?? 0)
                facts.isRegular = app.regular
                facts.isProtected = protected[app.path] ?? true
                facts.isFront = app.front
                facts.lastUse = app.lastUse
                if let first = samples.first {
                    facts.watched = now.timeIntervalSince(first.at)
                    facts.averageCPU = samples.map(\.cpu).reduce(0, +) / Double(samples.count)
                    facts.peakCPU = samples.map(\.cpu).max() ?? 0
                    facts.averageWrite = samples.map(\.diskWrite).reduce(0, +) / Double(samples.count)
                }
                facts.visible = !pids.isDisjoint(with: visibleOwners)
                facts.microphone = !pids.isDisjoint(with: live.usingMic)
                facts.sound = !pids.isDisjoint(with: live.playingAudio)
                facts.sleepBlock = pids.lazy.compactMap { live.sleepBlocks[$0] }.first
                facts.job = live.job(under: app.pid, bundle: app.path, busyTools: busyTools)
                let keep = BoostRules.keep(facts, now: now)
                // Small or background apps aren't worth a row; the rest show, kept ones with their reason.
                if keep == .small || keep == .background || (keep == .protected && facts.memory < BoostRules.minimumMemory) { continue }
                items.append(BoostItem(target: .app(app.path), name: app.name, memory: facts.memory, keep: keep, bundlePath: app.path))
            }

            // Simulators.
            if let sims = groups.first(where: { $0.kind == .simulators }), sims.memory >= BoostRules.minimumMemory {
                let job = live.names.values.first { BoostRules.simulatorJobs.contains($0) }
                let simVisible = simulatorPID.map { visibleOwners.contains($0) } ?? false
                let keep = BoostRules.keepSimulators(lastUse: simulatorUse, visible: simVisible, job: job, recording: recording, now: now)
                items.append(BoostItem(target: .simulators, name: L("Simülatörler", "Simulators"), memory: sims.memory, keep: keep,
                                       bundlePath: ProcessSampler.simulatorApp))
            }

            // Docker with nothing running in it.
            if let docker = idleDocker {
                let command = live.names.values.contains { BoostRules.dockerCommands.contains($0) }
                items.append(BoostItem(target: .docker, name: "Docker", memory: docker.memory,
                                       keep: BoostRules.keepDocker(commandRunning: command, lastUse: dockerUse, now: now),
                                       bundlePath: ProcessSampler.dockerApp))
            }

            // Dev servers: CPU measured over one second for each.
            let before = Dictionary(servers.map { ($0.pid, ProcInfo.cpuNanos($0.pid)) }, uniquingKeysWith: { a, _ in a })
            if !servers.isEmpty { usleep(1_000_000) }
            let newest = Dictionary(grouping: servers, by: { "\($0.folder)|\($0.tool)" }).compactMapValues { list in
                list.max { ($0.started ?? .distantPast) < ($1.started ?? .distantPast) }?.pid
            }
            for server in servers {
                var facts = ServerFacts(started: server.started)
                facts.connections = ProcInfo.isAlive(server.pid) ? ProcInfo.connectionCount(server.pid) : nil
                if let start = before[server.pid] ?? nil, let end = ProcInfo.cpuNanos(server.pid), end >= start {
                    facts.cpu = Double(end - start) / 1e9
                }
                facts.olderDuplicate = newest["\(server.folder)|\(server.tool)"] != server.pid
                facts.lastChange = ProjectActivity.lastChange(in: server.project)
                items.append(BoostItem(target: .server(server.pid), name: "\(server.projectName) · \(server.portsText)",
                                       memory: 0, keep: BoostRules.keepServer(facts, now: now)))
            }

            // The disk, only when it is nearly full.
            let total = (try? URL(fileURLWithPath: "/").resourceValues(forKeys: [.volumeTotalCapacityKey]))?.volumeTotalCapacity
            if BoostRules.diskLow(free: system?.diskFree, total: total.map { UInt64($0) }) {
                items.append(BoostItem(target: .disk, name: L("Geliştirici artıkları (güvenli olanlar)", "Developer leftovers (the safe ones)"),
                                       memory: 0, keep: nil))
            }

            let relaxed = system.map { BoostRules.relaxed($0, cpuBusy: cpuBusy) } ?? false
            return (items.sorted { ($0.keep == nil ? 0 : 1, $1.memory) < ($1.keep == nil ? 0 : 1, $0.memory) }, relaxed)
        }.value
    }

    // MARK: Closing

    private static func close(_ items: [BoostItem], monitor: Monitor, into result: inout BoostResult) async {
        var asked: [(BoostItem, [NSRunningApplication])] = []
        for item in items {
            switch item.target {
            case .app(let path):
                let running = NSWorkspace.shared.runningApplications.filter { $0.bundleURL?.path == path && !BoostRules.isProtected($0.bundleIdentifier) }
                // The polite quit: an app with unsaved work asks first, as with ⌘Q.
                running.forEach { $0.terminate() }
                asked.append((item, running))
            case .simulators:
                result.reopenSimulators = monitor.simulators.map(\.id).filter { !$0.hasPrefix("android:") }
                await Task.detached(priority: .userInitiated) { Simulators.shutdownAll() }.value
                NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.iphonesimulator").forEach { $0.terminate() }
                result.closed.append(item)
                result.freed += item.memory
            case .server(let pid):
                if await Task.detached(priority: .userInitiated, operation: { DevServers.stop(pid) }).value { result.closed.append(item) }
            case .docker:
                let docker = NSRunningApplication.runningApplications(withBundleIdentifier: "com.docker.docker")
                docker.forEach { $0.terminate() }
                if let url = docker.first?.bundleURL { result.reopenApps.append(url) }
                result.closed.append(item)
                result.freed += item.memory
            case .disk:
                DevCleanupStore.shared.cleanSafe(notify: false)
                result.cleanedDisk = true
            }
        }
        // Up to ten seconds for apps to quit; one still open is waiting for an answer about unsaved work.
        for _ in 0..<20 where asked.contains(where: { !$0.1.allSatisfy(\.isTerminated) }) {
            try? await Task.sleep(for: .milliseconds(500))
        }
        for (item, apps) in asked {
            if apps.allSatisfy(\.isTerminated) {
                result.closed.append(item)
                result.freed += item.memory
                if let url = apps.first?.bundleURL { result.reopenApps.append(url) }
            } else {
                result.waiting.append(item.name)
            }
        }
    }
}

/// Which processes have a window the user can see: on screen, big enough, and at least a quarter of it not covered
/// by windows in front. Works without Screen Recording permission (only bounds and owners are read).
enum WindowVisibility {
    static func visiblePIDs(excluding own: pid_t) -> Set<pid_t> {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return [] }
        struct Window { let pid: pid_t; let rect: CGRect; let layer: Int }
        let windows: [Window] = list.compactMap { info in
            guard let pid = (info[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value,
                  let bounds = info[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds),
                  (info[kCGWindowAlpha as String] as? NSNumber)?.doubleValue ?? 1 > 0.05 else { return nil }
            return Window(pid: pid, rect: rect, layer: (info[kCGWindowLayer as String] as? NSNumber)?.intValue ?? 0)
        }
        var result = Set<pid_t>()
        // Front to back: each normal window is tested against those in front of it (Nabız's own panel doesn't count).
        for (index, window) in windows.enumerated() where window.layer == 0 && window.pid != own
            && window.rect.width >= 120 && window.rect.height >= 120 {
            // The lock screen and screen saver sit above everything; they hide windows only for a moment.
            let shield = Int(CGShieldingWindowLevel())
            let above = windows[..<index].filter { $0.pid != own && $0.layer >= 0 && $0.layer < shield && $0.rect.intersects(window.rect) }.map(\.rect)
            if visibleShare(of: window.rect, under: above) >= 0.25 { result.insert(window.pid) }
        }
        return result
    }

    /// The share of `rect` not covered, from an 8×8 grid of points.
    static func visibleShare(of rect: CGRect, under covers: [CGRect]) -> Double {
        var open = 0
        for x in 0..<8 {
            for y in 0..<8 {
                let point = CGPoint(x: rect.minX + rect.width * (Double(x) + 0.5) / 8, y: rect.minY + rect.height * (Double(y) + 0.5) / 8)
                if !covers.contains(where: { $0.contains(point) }) { open += 1 }
            }
        }
        return Double(open) / 64
    }
}

/// When a project's files last changed, from a short walk that skips build output and dependencies.
enum ProjectActivity {
    private static let skipped: Set<String> = ["node_modules", ".git", "build", "dist", ".next", "DerivedData", "Pods",
                                               ".build", "target", ".venv", "vendor", ".turbo", ".cache"]

    static func lastChange(in folder: String, limit: Int = 5000) -> Date? {
        let url = URL(fileURLWithPath: folder)
        guard let walker = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.contentModificationDateKey, .isDirectoryKey],
                                                          options: [.skipsPackageDescendants]) else { return nil }
        var newest: Date?, count = 0
        for case let file as URL in walker {
            count += 1
            if count > limit { break }
            if skipped.contains(file.lastPathComponent) { walker.skipDescendants(); continue }
            if walker.level > 5 { walker.skipDescendants() }
            guard let date = (try? file.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate else { continue }
            if newest.map({ date > $0 }) ?? true { newest = date }
        }
        return newest
    }
}
