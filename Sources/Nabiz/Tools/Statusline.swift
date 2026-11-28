// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation

/// What the status line needs, written by the running app to a small file in Application Support. Claude Code runs
/// the status line command after every reply, so `Nabiz --statusline` must answer in milliseconds: it reads only
/// this file, never the network, the Keychain or the transcripts.
struct StatuslineCache: Codable, Equatable, Sendable {
    struct Window: Codable, Equatable, Sendable {
        var used: Double
        var resetsAt: Date?
    }

    struct Account: Codable, Equatable, Sendable {
        /// Every Claude Code folder signed in to this account, as absolute paths ("~/.claude" for the default one).
        var folders: [String]
        var isDefault: Bool
        var fiveHour: Window?
        var weekly: Window?
        /// When the limits were read; old ones are left out rather than shown as if they were current.
        var readAt: Date?
    }

    var accounts: [Account] = []
    /// Local midnight of the day `todayCost` belongs to: after midnight yesterday's total isn't today's.
    var day: Date?
    var todayCost: Double?
    /// The app's language ("tr" or "en") and whether limits read as what's left, so the line matches the app.
    var language = "en"
    var showsLeft = true
}

enum Statusline {
    /// Limits read longer ago than this are left out: the app has most likely quit.
    static let maxAge: TimeInterval = 3600
    /// The app keeps the file up to date while the status line ran in the last this many seconds.
    static let inUseFor: TimeInterval = 15 * 60

    private static var folder: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?.appendingPathComponent("Nabiz")
    }

    static var cacheURL: URL? { folder?.appendingPathComponent("statusline.json") }
    /// Touched by every status line run, so the app knows someone is looking and keeps the cache fresh.
    static var markerURL: URL? { folder?.appendingPathComponent("statusline-used") }

    // MARK: The line

    /// "5h 22% · week 41% · today $12.30 · session $1.20". `input` is what Claude Code sends on stdin; `configDir`
    /// is its `CLAUDE_CONFIG_DIR`, which tells which account this session is signed in to.
    static func line(_ cache: StatuslineCache?, input: Data, configDir: String?, now: Date = Date(),
                     calendar: Calendar = .current) -> String {
        var parts: [String] = []
        if let cache, let account = account(cache.accounts, configDir: configDir), let readAt = account.readAt,
           now.timeIntervalSince(readAt) < maxAge {
            if let text = window(account.fiveHour, now: now, showsLeft: cache.showsLeft) { parts.append(L("5 saat \(text)", "5h \(text)")) }
            if let text = window(account.weekly, now: now, showsLeft: cache.showsLeft) { parts.append(L("hafta \(text)", "week \(text)")) }
        }
        if let cost = cache?.todayCost, let day = cache?.day, day == calendar.startOfDay(for: now) {
            parts.append(L("bugün \(ClaudeUsage.dollars(cost))", "today \(ClaudeUsage.dollars(cost))"))
        }
        if let cost = sessionCost(input) { parts.append(L("oturum \(ClaudeUsage.dollars(cost))", "session \(ClaudeUsage.dollars(cost))")) }
        guard parts.isEmpty else { return parts.joined(separator: " · ") }
        // No file yet: the app writes it within a few seconds of the first run, if it's running.
        return cache == nil ? L("Nabız: uygulama bekleniyor…", "Nabız: waiting for the app…") : "Nabız"
    }

    /// A window that has reset since it was read says nothing about now, so it is left out.
    private static func window(_ window: StatuslineCache.Window?, now: Date, showsLeft: Bool) -> String? {
        guard let window, window.resetsAt.map({ $0 > now }) ?? true else { return nil }
        let percent = Format.percent(showsLeft ? max(0, 1 - window.used) : window.used)
        return showsLeft ? L("\(percent) kaldı", "\(percent) left") : percent
    }

    /// The account of this Claude Code session: the one whose folder is `CLAUDE_CONFIG_DIR`, or the default one.
    /// A folder Nabız doesn't know gets no limits rather than another account's.
    static func account(_ accounts: [StatuslineCache.Account], configDir: String?) -> StatuslineCache.Account? {
        if let configDir, !configDir.isEmpty {
            let wanted = normalized(configDir)
            return accounts.first { $0.folders.map(normalized).contains(wanted) }
        }
        return accounts.first(where: \.isDefault) ?? (accounts.count == 1 ? accounts.first : nil)
    }

    private static func normalized(_ path: String) -> String {
        let standard = ((path as NSString).expandingTildeInPath as NSString).standardizingPath
        return standard.count > 1 && standard.hasSuffix("/") ? String(standard.dropLast()) : standard
    }

    /// The session's own cost as Claude Code works it out (`cost.total_cost_usd`), when it sends one.
    static func sessionCost(_ input: Data) -> Double? {
        guard !input.isEmpty, let json = try? JSONSerialization.jsonObject(with: input) as? [String: Any],
              let cost = json["cost"] as? [String: Any], let total = cost["total_cost_usd"] as? NSNumber else { return nil }
        let value = total.doubleValue
        return value.isFinite && value > 0 ? value : nil
    }

    // MARK: The command

    /// `Nabiz --statusline`: prints the line and exits.
    static func run() -> Never {
        let input = readInput()
        var cache: StatuslineCache?
        if let url = cacheURL, let data = try? Data(contentsOf: url) {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .secondsSince1970
            cache = try? decoder.decode(StatuslineCache.self, from: data)
        }
        // Speak the app's language, whatever this process would pick on its own.
        if let cache {
            var arguments = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
            arguments[Prefs.language] = cache.language
            UserDefaults.standard.setVolatileDomain(arguments, forName: UserDefaults.argumentDomain)
        }
        if let marker = markerURL {
            try? FileManager.default.createDirectory(at: marker.deletingLastPathComponent(), withIntermediateDirectories: true)
            FileManager.default.createFile(atPath: marker.path, contents: nil)
        }
        print(line(cache, input: input, configDir: ProcessInfo.processInfo.environment["CLAUDE_CONFIG_DIR"]))
        exit(0)
    }

    /// Whatever Claude Code sent on stdin, waiting at most `timeout` milliseconds: an empty or never-closed stdin
    /// must not hold up the line. A terminal is not read at all.
    private static func readInput(timeout: Double = 100) -> Data {
        guard isatty(STDIN_FILENO) == 0 else { return Data() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 16_384)
        let deadline = Date().addingTimeInterval(timeout / 1000)
        while data.count < 1 << 20 {
            var poller = pollfd(fd: STDIN_FILENO, events: Int16(POLLIN), revents: 0)
            let left = Int32(max(deadline.timeIntervalSinceNow * 1000, 0))
            guard poll(&poller, 1, left) > 0 else { break }
            let count = read(STDIN_FILENO, &buffer, buffer.count)
            guard count > 0 else { break }
            data.append(buffer, count: count)
        }
        return data
    }

    // MARK: Keeping the file up to date (in the app)

    @MainActor private static var written: StatuslineCache?
    @MainActor private static var checkedAt: Date?
    @MainActor private static var used = false

    /// The status line ran lately. Looked up at most every 30 seconds: one file's date.
    @MainActor static var inUse: Bool {
        let now = Date()
        if checkedAt.map({ now.timeIntervalSince($0) < 30 }) ?? false { return used }
        checkedAt = now
        let modified = markerURL.flatMap { try? FileManager.default.attributesOfItem(atPath: $0.path)[.modificationDate] as? Date }
        used = modified.map { now.timeIntervalSince($0) < inUseFor } ?? false
        return used
    }

    /// Writes the file when what it says changed, and only while the status line is in use.
    @MainActor static func update() {
        guard inUse else {
            written = nil
            return
        }
        let cache = current()
        guard cache != written, let url = cacheURL else { return }
        written = cache
        Task.detached(priority: .utility) {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .secondsSince1970
            guard let data = try? encoder.encode(cache) else { return }
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? data.write(to: url, options: .atomic)
        }
    }

    @MainActor private static func current() -> StatuslineCache {
        let limits = AILimitsStore.shared
        var cache = StatuslineCache(language: Prefs.isTurkish ? "tr" : "en", showsLeft: Prefs.bool(Prefs.aiRemaining))
        // Folders signed in to the same account share one status (and one id).
        let claude = limits.accounts.filter { $0.provider == .claude }
        var order: [String] = []
        var folders: [String: [String]] = [:]
        var isDefault: [String: Bool] = [:]
        for account in claude {
            if folders[account.id] == nil { order.append(account.id) }
            folders[account.id, default: []].append(account.folder ?? ClaudeSessions.defaultDir)
            isDefault[account.id] = (isDefault[account.id] ?? false) || account.isDefault
        }
        cache.accounts = order.map { id in
            let status = limits.statuses.first { $0.id == id }
            var entry = StatuslineCache.Account(folders: folders[id] ?? [], isDefault: isDefault[id] ?? false, readAt: status?.readAt)
            if let status {
                let windows = Self.windows(status.limits)
                entry.fiveHour = windows.fiveHour
                entry.weekly = windows.weekly
            }
            return entry
        }
        let usage = ClaudeUsageStore.shared
        if ClaudeUsageStore.isOn, usage.hasRead {
            cache.day = Calendar.current.startOfDay(for: Date())
            cache.todayCost = usage.today.cost
        }
        return cache
    }

    /// The 5-hour window and the overall weekly one; a model's own weekly cap is not "the" weekly limit.
    static func windows(_ limits: [AILimit]) -> (fiveHour: StatuslineCache.Window?, weekly: StatuslineCache.Window?) {
        let five = limits.first { $0.period == 5 * 3600 }
        let week = limits.first(where: \.primary)
            ?? limits.first { $0.period == 7 * 86_400 && ClaudeUsage.family(of: $0) == nil }
        return (five.map { .init(used: $0.used, resetsAt: $0.resetsAt) }, week.map { .init(used: $0.used, resetsAt: $0.resetsAt) })
    }

    /// The snippet for `~/.claude/settings.json`.
    @MainActor static var setupJSON: String {
        let command = Shell.quote(MCPSetup.command) + " --statusline"
        let object: [String: Any] = ["statusLine": ["type": "command", "command": command]]
        let data = (try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .withoutEscapingSlashes, .sortedKeys])) ?? Data()
        return String(decoding: data, as: UTF8.self)
    }
}
