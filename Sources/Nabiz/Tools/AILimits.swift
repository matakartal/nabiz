// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation
import Observation
import os
import Security

/// One usage window of an AI subscription: "5-hour 22%, resets in 2 h".
struct AILimit: Identifiable, Sendable {
    var id: String
    let label: String
    /// 0...1
    let used: Double
    let resetsAt: Date?
    /// The plan's main window (Claude's overall weekly limit, Codex's weekly one): what the menu bar shows.
    var primary = false
    /// How long the window lasts (5 h, 7 d…), for the pace; nil when the provider doesn't say.
    var period: TimeInterval?
    /// Where the window is heading at the current speed; filled in by the store.
    var pace: PaceReading?
    /// A cap on one model or feature only (Codex's own window for a single model), not the plan's.
    var scoped = false

    var remaining: Double { max(0, 1 - used) }

    /// On pace to run out before the reset, and sure enough to say so: at least a tenth of the window has passed
    /// (an early burst says little) and less than half is left. Panel colour, alerts and suggestions all use this.
    var burningFast: Bool {
        guard let pace, pace.status == .behind else { return false }
        return pace.expected >= 0.1 && remaining < 0.5
    }

    /// "6% left" or "94%", as the user chose in Settings.
    var displayText: String {
        Prefs.bool(Prefs.aiRemaining)
            ? L("\(Format.percent(remaining)) kaldı", "\(Format.percent(remaining)) left")
            : Format.percent(used)
    }

    /// The short value for the menu bar and closed headers.
    var shortText: String { Format.percent(Prefs.bool(Prefs.aiRemaining) ? remaining : used) }
}

enum AIProvider: String, CaseIterable, Identifiable, Sendable {
    case claude, codex, gemini, grok

    var id: String { rawValue }

    /// For the menu bar and closed section headers.
    var shortName: String {
        switch self {
        case .claude: "Claude"
        case .codex: "Codex"
        case .gemini: "Gemini"
        case .grok: "Grok"
        }
    }

    var name: String {
        switch self {
        case .claude: "Claude"
        case .codex: "ChatGPT · Codex"
        case .gemini: "Gemini"
        case .grok: "Grok"
        }
    }

    /// The settings key that turns this provider on. Every provider is off until the user turns it on.
    var prefKey: String { "ai.\(rawValue)" }

    /// Where the sign-in is read from, shown in Settings.
    var source: String {
        switch self {
        case .claude: L("Claude Code oturumu (Anahtar Zinciri)", "Claude Code sign-in (Keychain)")
        case .codex: "~/.codex/auth.json"
        case .gemini: "~/.gemini/oauth_creds.json"
        case .grok: "~/.grok/auth.json"
        }
    }

    /// The only server the sign-in is sent to: the provider's own.
    var server: String {
        switch self {
        case .claude: "api.anthropic.com"
        case .codex: "chatgpt.com"
        case .gemini: "cloudcode-pa.googleapis.com"
        case .grok: "cli-chat-proxy.grok.com"
        }
    }
}

struct AIStatus: Identifiable, Sendable {
    let account: AIAccount
    var plan: String?
    var limits: [AILimit] = []
    /// Shown instead of limits when they could not be read.
    var problem: String?
    /// The problem is the sign-in itself (missing, expired, rejected): signing in again fixes it.
    var needsSignIn = false
    /// The e-mail, from the CLI's files or else from the provider.
    var email: String?
    /// Who the provider says this is; two folders signed in to the same account are shown once.
    var identity: String?
    /// When `limits` were read. With `stale` set, the latest reading failed and these are the last good ones.
    var readAt: Date?
    var stale = false
    /// The provider said "too many requests" (HTTP 429): don't ask again before this (its Retry-After, or a wait
    /// that grows each time it happens again).
    var retryAfter: TimeInterval?

    init(account: AIAccount) {
        self.account = account
        email = account.email
        identity = account.identity
    }

    var provider: AIProvider { account.provider }
    var id: String { account.id }

    /// The limit to show when there is room for one: the main window, never a per-model one.
    var headline: AILimit? { limits.first(where: \.primary) ?? limits.first }

    /// A failed reading keeps the last good limits (and plan) of the same account, marked stale, so one network
    /// hiccup doesn't blank the panel and the menu bar. The new problem stays, for the tooltip. A window whose reset
    /// time has passed since then has started over: it shows nothing used and no forecast, not the old number.
    func keepingLimits(of previous: AIStatus?, now: Date = Date()) -> AIStatus {
        guard limits.isEmpty, problem != nil, let previous, !previous.limits.isEmpty else { return self }
        var status = self
        status.limits = previous.limits.map { limit in
            guard let resetsAt = limit.resetsAt, resetsAt <= now else { return limit }
            var fresh = AILimit(id: limit.id, label: limit.label, used: 0, resetsAt: nil, primary: limit.primary, period: limit.period)
            fresh.scoped = limit.scoped
            return fresh
        }
        status.plan = plan ?? previous.plan
        status.readAt = previous.readAt
        status.stale = true
        return status
    }
}

/// Which account's limit the menu bar, the closed AI header and the history follow.
enum AIFeatured {
    /// "" in `Prefs.aiBarAccount`: whichever account has the least left in its main window.
    static let tightest = ""

    static func pick(_ statuses: [AIStatus], account: String) -> (status: AIStatus, limit: AILimit)? {
        let candidates = statuses.compactMap { status in status.headline.map { (status: status, limit: $0) } }
        if account != tightest, let chosen = candidates.first(where: { $0.status.id == account }) { return chosen }
        return candidates.min { $0.limit.remaining < $1.limit.remaining }
    }
}

/// One account of a provider nearly out while another has room: the CLI can carry on with the other one. Running
/// sessions keep their own account; only a new one starts with the roomier sign-in.
enum AISwitch {
    static let full = 0.85
    static let roomy = 0.6

    /// How full an account is: its main window, or its 5-hour window when that is fuller. Per-model caps don't count.
    static func fullness(_ status: AIStatus) -> Double? {
        guard !status.needsSignIn else { return nil }
        let windows = status.limits.filter { $0.primary || ($0.period == 5 * 3600 && !$0.scoped) }
        return (windows.isEmpty ? status.headline.map { [$0] } ?? [] : windows).map(\.used).max()
    }

    static func suggestion(_ statuses: [AIStatus]) -> (from: AIStatus, to: AIStatus)? {
        for provider in AIProvider.allCases {
            let rated = statuses.filter { $0.provider == provider }.compactMap { status in fullness(status).map { (status, $0) } }
            guard let most = rated.max(by: { $0.1 < $1.1 }), most.1 >= full,
                  let least = rated.min(by: { $0.1 < $1.1 }), least.1 <= roomy, least.0.id != most.0.id else { continue }
            return (most.0, least.0)
        }
        return nil
    }
}

/// Reads subscription limits with the sign-ins the official CLIs already keep on this Mac, for every account found.
/// Tokens never leave the Mac except to their own provider and are never stored by Nabız. An expired one is renewed
/// with the CLI's own refresh token: Gemini's only in memory (Google keeps the refresh token), Grok's written back to
/// the CLI's file, the way the CLI itself would, because xAI may replace the refresh token.
@MainActor
@Observable
final class AILimitsStore {
    static let shared = AILimitsStore()

    /// One per account shown, each provider's default account first.
    private(set) var statuses: [AIStatus] = []
    /// Every account found for the providers that are on, hidden ones too (Settings lists them).
    private(set) var accounts: [AIAccount] = []
    private(set) var loading = false
    /// Nicknames by account id, and by "dir:<folder>" for an account added in Settings before it was signed in.
    private(set) var nicknames = UserDefaults.standard.dictionary(forKey: Prefs.aiNicknames) as? [String: String] ?? [:]
    /// Accounts the user turned off in Settings.
    private(set) var hidden = Set(UserDefaults.standard.stringArray(forKey: Prefs.aiHiddenAccounts) ?? [])
    @ObservationIgnored private var fetchedAt: Date?
    @ObservationIgnored private var fetchedFor: [String] = []
    /// Looking for accounts lists the home folder, asks the Keychain and parses ~/.claude.json, so it runs at most
    /// every few minutes, or when the providers or folders change, not on every reading.
    @ObservationIgnored private var discoveredAt: Date?
    @ObservationIgnored private var discoveredFor = ""
    static let discoveryMaxAge: TimeInterval = 300
    @ObservationIgnored private var signInStarted: Date?
    @ObservationIgnored private var looking = false
    @ObservationIgnored private var again = false
    /// Accounts whose provider answered "too many requests": not asked again before the date; the count makes the
    /// next wait longer when it keeps happening.
    @ObservationIgnored private var backoff: [String: (until: Date, times: Int)] = [:]
    /// Showing made-up accounts (`--snapshot … --ai-demo`): nothing is read.
    @ObservationIgnored private var demo = false

    @ObservationIgnored private var history = PaceHistory()

    /// Records each reading and works out where every window is heading.
    private func withPace(_ status: AIStatus) -> AIStatus {
        var status = status
        let now = Date()
        for index in status.limits.indices {
            let limit = status.limits[index]
            history.record(limit.id, used: limit.used, at: now)
            status.limits[index].pace = PaceModel.read(used: limit.used, resetsAt: limit.resetsAt, period: limit.period,
                                                       recentRate: history.recentRate(limit.id, now: now), now: now)
        }
        return status
    }

    /// Limits on pace to run out before they reset, with their account.
    var burning: [(status: AIStatus, limit: AILimit)] {
        statuses.flatMap { status in
            status.limits.filter(\.burningFast).map { (status, $0) }
        }
    }

    /// The limit the menu bar, the closed header and the history show: the account picked in Settings, or the
    /// tightest main window across accounts.
    var featured: (status: AIStatus, limit: AILimit)? {
        AIFeatured.pick(statuses, account: Prefs.string(Prefs.aiBarAccount))
    }

    var enabled: [AIProvider] { AIProvider.allCases.filter { Prefs.bool($0.prefKey) } }

    /// True once the first reading is in (there may be nothing to show when every account is turned off).
    var hasRead: Bool { fetchedAt != nil }

    /// Folders the user added by hand, by provider.
    var folders: [String: [String]] { UserDefaults.standard.dictionary(forKey: Prefs.aiFolders) as? [String: [String]] ?? [:] }

    /// Fetches again when the last result is older than `maxAge` seconds or the accounts changed (a new sign-in,
    /// a provider turned on or off). Accounts are looked for again every few minutes, when the providers or folders
    /// change, or with `rediscover` (coming back from a sign-in in Terminal).
    func refreshIfNeeded(force: Bool = false, maxAge: TimeInterval = 120, rediscover: Bool = false) {
        let providers = enabled
        guard !demo else { return }
        guard !providers.isEmpty else {
            statuses = []
            accounts = []
            fetchedFor = []
            discoveredAt = nil
            return
        }
        guard !loading, !looking else {
            if force { again = true }
            return
        }
        let extra = folders
        let signature = providers.map(\.rawValue).joined(separator: ",") + "|"
            + extra.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value.joined(separator: ","))" }.joined(separator: ";")
        let now = Date()
        // Right after a sign-in was started in Terminal, look more often so the new account shows up soon.
        let signingIn = signInStarted.map { now.timeIntervalSince($0) < 600 } ?? false
        let discoveryAge = signingIn ? 30 : Self.discoveryMaxAge
        let discoveryFresh = !rediscover && signature == discoveredFor
            && (discoveredAt.map { now.timeIntervalSince($0) < discoveryAge } ?? false)
        let readingFresh = !force && (fetchedAt.map { now.timeIntervalSince($0) < maxAge } ?? false)
        // The usual case on a monitor tick: nothing changed and the reading is recent. No disk, no Keychain.
        if discoveryFresh && readingFresh && wanted(accounts).map(\.id) == fetchedFor { return }
        if discoveryFresh {
            loading = true
            Task { await fetch(wanted(accounts)) }
            return
        }
        looking = true
        Task {
            let found = await Task.detached(priority: .utility) { AIAccounts.discover(providers, extra: extra) }.value
            looking = false
            discoveredAt = Date()
            discoveredFor = signature
            if found != accounts { accounts = found }
            if readingFresh, wanted(found).map(\.id) == fetchedFor {
                runAgainIfAsked()
                return
            }
            loading = true
            await fetch(wanted(found))
        }
    }

    private func wanted(_ found: [AIAccount]) -> [AIAccount] { found.filter { !hidden.contains($0.id) } }

    /// Reads every account. A failed one keeps its last good limits (see `AIStatus.keepingLimits`).
    private func fetch(_ wanted: [AIAccount]) async {
        var results: [AIStatus] = []
        let previous = statuses
        let started = Date()
        // An account still waiting out a "too many requests" isn't asked; it keeps what it showed.
        let waiting = Set(wanted.filter { (backoff[$0.id]?.until ?? .distantPast) > started }.map(\.id))
        results = previous.filter { waiting.contains($0.id) }
        await withTaskGroup(of: AIStatus.self) { group in
            for account in wanted where !waiting.contains(account.id) {
                group.addTask { await AIFetch.status(for: account) }
            }
            for await status in group { results.append(status) }
        }
        let now = Date()
        for status in results where !waiting.contains(status.id) {
            if let asked = status.retryAfter {
                let times = (backoff[status.id]?.times ?? 0) + 1
                // 1, 2, 4, 8… minutes, up to 30, never shorter than the provider asked.
                let wait = max(asked, min(60 * pow(2, Double(times - 1)), 1800))
                backoff[status.id] = (now.addingTimeInterval(wait), times)
            } else {
                backoff[status.id] = nil
            }
        }
        // The provider can tell that two folders are one account even when their files could not.
        var seen = Set<String>()
        statuses = wanted.compactMap { account in results.first { $0.id == account.id } }
            .filter { status in status.identity.map { seen.insert("\(status.provider.rawValue):\($0)").inserted } ?? true }
            .filter { !hidden.contains($0.id) }
            .map { status in
                // Not asked this time: what it showed stays as it was, with its own age, and adds no reading to
                // the pace history (the same numbers again would look like a pause in use).
                if waiting.contains(status.id) { return status }
                guard status.limits.isEmpty else {
                    var fresh = withPace(status)
                    fresh.readAt = now
                    return fresh
                }
                return status.keepingLimits(of: previous.first { $0.id == status.id })
            }
        fetchedFor = wanted.map(\.id)
        fetchedAt = Date()
        loading = false
        runAgainIfAsked()
    }

    private func runAgainIfAsked() {
        guard again else { return }
        again = false
        refreshIfNeeded(force: true)
    }

    // MARK: Accounts

    /// The nickname as typed ("" when there is none).
    func nickname(_ account: AIAccount) -> String {
        nicknames[account.id] ?? account.folder.flatMap { nicknames["dir:" + $0] } ?? ""
    }

    func setNickname(_ name: String, for account: AIAccount) {
        nicknames[account.id] = name.isEmpty ? nil : name
        if let folder = account.folder { nicknames["dir:" + folder] = nil }
        UserDefaults.standard.set(nicknames, forKey: Prefs.aiNicknames)
    }

    /// What tells an account apart in the panel: its nickname, or, when the provider has more than one account
    /// showing, its team or e-mail (the folder when neither is known). nil for a provider's only account.
    func label(_ status: AIStatus) -> String? {
        let nick = nickname(status.account).trimmingCharacters(in: .whitespaces)
        if !nick.isEmpty { return nick }
        guard statuses.count(where: { $0.provider == status.provider }) > 1 else { return nil }
        return status.account.team ?? status.email ?? status.account.folderName
    }

    /// "Claude · Work" for notifications and suggestions; just "Claude" for a provider's only account.
    func title(_ status: AIStatus) -> String {
        label(status).map { "\(status.provider.shortName) · \($0)" } ?? status.provider.shortName
    }

    /// E-mail, team and where the sign-in lives, for tooltips and Settings.
    func details(_ account: AIAccount, email: String? = nil) -> String {
        [email ?? account.email, account.team, account.folderName ?? L("varsayılan oturum", "default sign-in")]
            .compactMap { $0 }.joined(separator: " · ")
    }

    func isShown(_ account: AIAccount) -> Bool { !hidden.contains(account.id) }

    func setShown(_ shown: Bool, _ account: AIAccount) {
        if shown { hidden.remove(account.id) } else { hidden.insert(account.id) }
        UserDefaults.standard.set(hidden.sorted(), forKey: Prefs.aiHiddenAccounts)
        statuses.removeAll { hidden.contains($0.id) }
        fetchedFor.removeAll { hidden.contains($0) }
        if shown { refreshIfNeeded(force: true) }
    }

    /// Opens Terminal with the provider's own sign-in for this account (its folder, if it has one).
    func signIn(_ account: AIAccount) {
        signInStarted = Date()
        TerminalLauncher.open(NSHomeDirectory(), run: account.signInCommand,
                              title: L("\(account.provider.shortName) girişi", "\(account.provider.shortName) sign-in"))
    }

    /// A second (third…) account: the CLI signs in with a folder of its own next to the default one
    /// ("~/.claude-work"), so the default sign-in stays as it is. The account shows up once the sign-in is done.
    func addAccount(_ provider: AIProvider, nickname: String) {
        let name = nickname.trimmingCharacters(in: .whitespaces)
        let slug = AIAccounts.slug(name)
        let base = NSHomeDirectory() + "/" + provider.folderStem + "-" + (slug.isEmpty ? "2" : slug)
        var folder = base
        var number = 2
        // A folder that already holds a sign-in belongs to another account; an empty one (a sign-in that was
        // left halfway) is used again.
        while AIAccounts.account(provider, folder: folder) != nil {
            folder = base + "-\(number)"
            number += 1
        }
        try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        if !name.isEmpty {
            nicknames["dir:" + folder] = name
            UserDefaults.standard.set(nicknames, forKey: Prefs.aiNicknames)
        }
        UserDefaults.standard.set(true, forKey: provider.prefKey)
        signIn(AIAccount(provider: provider, folder: folder))
    }

    /// A CLI folder the user picked by hand. Returns its provider, or nil when no sign-in is there.
    func addFolder(_ path: String) -> AIProvider? {
        let path = URL(fileURLWithPath: path).standardizedFileURL.path
        guard let provider = AIProvider.allCases.first(where: { AIAccounts.account($0, folder: path) != nil }) else { return nil }
        var all = folders
        if !(all[provider.rawValue] ?? []).contains(path) { all[provider.rawValue, default: []].append(path) }
        UserDefaults.standard.set(all, forKey: Prefs.aiFolders)
        UserDefaults.standard.set(true, forKey: provider.prefKey)
        refreshIfNeeded(force: true)
        return provider
    }

    /// Made-up accounts for `--snapshot` layout checks.
    func showDemo(_ demo: [AIStatus], nicknames demoNicknames: [String: String]) {
        self.demo = true
        statuses = demo.map(withPace)
        accounts = demo.map(\.account)
        nicknames = demoNicknames
        fetchedAt = Date()
        for index in statuses.indices where statuses[index].readAt == nil { statuses[index].readAt = fetchedAt }
    }
}

// MARK: - Fetching

enum AIFetch {
    static func status(for account: AIAccount) async -> AIStatus {
        var status = switch account.provider {
        case .claude: await claude(account)
        case .codex: await codex(account)
        case .gemini: await gemini(account)
        case .grok: await grok(account)
        }
        // Every account keeps its own pace history; the default one keeps the ids it always had.
        if !account.isDefault {
            for index in status.limits.indices { status.limits[index].id = "\(account.id)|\(status.limits[index].id)" }
        }
        return status
    }

    /// Signing in again is the fix: the CLI's own place, or this account's folder.
    private static func expired(_ status: inout AIStatus, tr: String, en: String) {
        status.needsSignIn = true
        status.problem = status.account.isDefault
            ? L("Oturum süresi doldu, \(tr) bir kez aç", "Sign-in expired, open \(en) once")
            : L("Oturum süresi doldu, bu hesapla yeniden giriş yap", "Sign-in expired, sign in with this account again")
    }

    // MARK: Claude

    static func claude(_ account: AIAccount) async -> AIStatus {
        var status = AIStatus(account: account)
        let credentials = account.isDefault
            ? claudeCredentials(service: "Claude Code-credentials", file: NSHomeDirectory() + "/.claude/.credentials.json")
            : claudeCredentials(service: account.keychainService, file: account.file)
        guard let oauth = credentials.oauth, let token = oauth["accessToken"] as? String else {
            status.problem = credentials.error ?? L("Claude Code oturumu bulunamadı", "No Claude Code sign-in found")
            status.needsSignIn = credentials.error == nil
            return status
        }
        // The expiry in the stored sign-in is only a hint: Claude Code renews the token while it runs, and the
        // server may still take it. Ask anyway; only the server saying no means the sign-in really ran out.
        let pastExpiry = number(oauth["expiresAt"]).map { $0 / 1000 < Date().timeIntervalSince1970 } ?? false
        var request = URLRequest(url: URL(string: "https://api.anthropic.com/api/oauth/usage")!, timeoutInterval: 10)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("oauth-2025-04-20", forHTTPHeaderField: "anthropic-beta")
        guard let json = await load(request, into: &status) else {
            if pastExpiry && status.needsSignIn { expired(&status, tr: "Claude Code'u", en: "Claude Code") }
            return status
        }

        // { "five_hour": { "utilization": 22.0, "resets_at": "…" }, "seven_day": {…}, "seven_day_opus": {…} }
        // Newer responses list every window in "limits", including per-model ones (e.g. a model's own weekly cap).
        if let limits = json["limits"] as? [[String: Any]], !limits.isEmpty {
            if let five = json["five_hour"] as? [String: Any], let percent = number(five["utilization"]) {
                status.limits.append(AILimit(id: "claude.five_hour", label: windowLabel("five_hour"), used: percent / 100,
                                             resetsAt: date(five["resets_at"]), period: 5 * 3600))
            }
            var ids = Set(status.limits.map(\.id))
            let fiveHourReset = status.limits.first?.resetsAt
            for limit in limits {
                guard let percent = number(limit["percent"]) else { continue }
                let scope = (limit["scope"] as? [String: Any])?["model"] as? [String: Any]
                let model = scope?["display_name"] as? String
                let group = limit["group"] as? String ?? ""
                // The list repeats the 5-hour window as a "session" limit; it is already shown as "5-hour".
                if isFiveHourRepeat(group: group, model: model, resetsAt: date(limit["resets_at"]), fiveHourReset: fiveHourReset) {
                    continue
                }
                let kind = limit["kind"] as? String ?? ""
                let label = model ?? (group == "weekly" ? windowLabel("seven_day") : group.replacingOccurrences(of: "_", with: " ").capitalized)
                let overall = model == nil && kind.hasSuffix("_all") && group == "weekly"
                // Keyed by what the limit is, not where it sits in the list, so pace history and sent alerts stay
                // with the right limit when Anthropic adds or reorders one.
                let id = claudeLimitID(group: group, kind: kind, model: scope?["id"] as? String ?? model, taken: &ids)
                status.limits.append(AILimit(id: id, label: label, used: percent / 100,
                                             resetsAt: date(limit["resets_at"]), primary: overall,
                                             period: group == "weekly" ? 7 * 86_400 : nil))
            }
            if status.limits.isEmpty { status.problem = L("Limit bilgisi yok", "No limit data") }
            await claudeProfile(token: token, into: &status)
            return status
        }

        let order = ["five_hour", "seven_day"]
        let keys = json.keys.sorted { (order.firstIndex(of: $0) ?? 9, $0) < (order.firstIndex(of: $1) ?? 9, $1) }
        for key in keys where key != "extra_usage" || ((json[key] as? [String: Any])?["is_enabled"] as? Bool ?? false) {
            guard let window = json[key] as? [String: Any], let percent = number(window["utilization"]) else { continue }
            status.limits.append(AILimit(id: "claude.\(key)", label: windowLabel(key), used: percent / 100,
                                         resetsAt: date(window["resets_at"]), primary: key == "seven_day",
                                         period: key == "five_hour" ? 5 * 3600 : key.hasPrefix("seven_day") ? 7 * 86_400 : nil))
        }
        if status.limits.isEmpty { status.problem = L("Limit bilgisi yok", "No limit data") }
        await claudeProfile(token: token, into: &status)
        return status
    }

    /// The plan as Anthropic's server reports it now, and who the account is. The token's own "subscriptionType"
    /// can be out of date (it is set when the CLI signs in), so it is never used; with no server answer the plan is
    /// simply not shown.
    private static func claudeProfile(token: String, into status: inout AIStatus) async {
        var request = URLRequest(url: URL(string: "https://api.anthropic.com/api/oauth/profile")!, timeoutInterval: 10)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("oauth-2025-04-20", forHTTPHeaderField: "anthropic-beta")
        var ignored = AIStatus(account: status.account)
        guard let json = await load(request, into: &ignored) else { return }
        let person = json["account"] as? [String: Any]
        let organization = json["organization"] as? [String: Any]
        if status.email == nil { status.email = person?["email_address"] as? String ?? person?["email"] as? String }
        if status.identity == nil, let user = person?["uuid"] as? String {
            status.identity = "\(user)/\(organization?["uuid"] as? String ?? "")"
        }
        status.plan = claudePlan(json)
        status.limits.removeAll { hidesFiveHour(plan: status.plan, limitID: $0.id) }
    }

    /// Ultra has no 5-hour window; an account that still gets one from Anthropic doesn't show it.
    static func hidesFiveHour(plan: String?, limitID: String) -> Bool {
        plan == "Ultra" && (limitID == "claude.five_hour" || limitID.hasPrefix("claude.session"))
    }

    private static func claudePlan(_ json: [String: Any]) -> String? {
        var words: [String] = []
        for scope in ["organization", "account"] {
            guard let dict = json[scope] as? [String: Any] else { continue }
            for (key, value) in dict where ["type", "tier", "plan", "subscription", "has_"].contains(where: key.contains) {
                if let text = value as? String { words.append(text.lowercased()) }
                if let flag = value as? Bool, flag { words.append(key.lowercased()) }
            }
        }
        let all = words.joined(separator: " ")
        if all.contains("ultra") { return "Ultra" }
        if all.contains("max_20x") || all.contains("max20") { return "Max 20x" }
        if all.contains("max_5x") || all.contains("max5") { return "Max 5x" }
        if all.contains("max") { return "Max" }
        if all.contains("enterprise") { return "Enterprise" }
        if all.contains("team") { return "Team" }
        if all.contains("pro") { return "Pro" }
        return nil
    }

    /// Claude Code keeps its sign-in in the login Keychain on macOS (and in ~/.claude/.credentials.json elsewhere).
    /// The Keychain read goes through the Security framework, so macOS shows its standard
    /// "Nabız wants to use your confidential information" prompt; choose Always Allow to keep it quiet.
    private static func claudeCredentials(service: String?, file: String?) -> (oauth: [String: Any]?, error: String?) {
        var error: String?
        guard let service else {
            return (file.flatMap { oauth(from: FileManager.default.contents(atPath: $0)) }, nil)
        }
        // Refused or left unanswered a moment ago: don't ask again on every refresh.
        if let until = refused.withLock({ $0[service] }), until > Date() {
            return (file.flatMap { oauth(from: FileManager.default.contents(atPath: $0)) },
                    L("Anahtar Zinciri izni verilmedi", "Keychain access wasn't allowed"))
        }
        // There can be several items (old installs left one under account "unknown"). Try the newest first,
        // the one under this Mac user's name before any other.
        var listQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecReturnAttributes as String: true,
            kSecMatchLimit as String: kSecMatchLimitAll,
        ]
        var listed: CFTypeRef?
        _ = SecItemCopyMatching(listQuery as CFDictionary, &listed)
        listQuery.removeAll()
        let accounts = ((listed as? [[String: Any]]) ?? [])
            .sorted {
                let mine0 = ($0[kSecAttrAccount as String] as? String) == NSUserName()
                let mine1 = ($1[kSecAttrAccount as String] as? String) == NSUserName()
                if mine0 != mine1 { return mine0 }
                return ($0[kSecAttrModificationDate as String] as? Date ?? .distantPast)
                    > ($1[kSecAttrModificationDate as String] as? Date ?? .distantPast)
            }
            .compactMap { $0[kSecAttrAccount as String] as? String }

        for account in accounts {
            // Claude Code writes the item afresh with `security` whenever it renews its sign-in, which drops any
            // "Always Allow" given to Nabız; `security` itself stays trusted, so reading through it asks nothing.
            switch securityRead(service: service, account: account) {
            case .data(let data): if let oauth = oauth(from: data) { return (oauth, nil) }
            // It asked and no one answered: asking again ourselves would only show a second dialog.
            case .timedOut:
                refused.withLock { $0[service] = Date().addingTimeInterval(30 * 60) }
                return (nil, L("Anahtar Zinciri cevap vermedi", "The Keychain didn't answer"))
            case .failed: break
            }
            let query: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: service,
                kSecAttrAccount as String: account,
                kSecReturnData as String: true,
                kSecMatchLimit as String: kSecMatchLimitOne,
            ]
            var item: CFTypeRef?
            let result = SecItemCopyMatching(query as CFDictionary, &item)
            if result == errSecSuccess, let oauth = oauth(from: item as? Data) { return (oauth, nil) }
            if [errSecUserCanceled, errSecAuthFailed, errSecInteractionNotAllowed].contains(result) {
                refused.withLock { $0[service] = Date().addingTimeInterval(30 * 60) }
            }
            if result != errSecSuccess && result != errSecItemNotFound {
                let message = SecCopyErrorMessageString(result, nil) as String? ?? "OSStatus \(result)"
                error = L("Anahtar Zinciri: \(message)", "Keychain: \(message)")
            }
        }
        if let file, let oauth = oauth(from: FileManager.default.contents(atPath: file)) { return (oauth, nil) }
        return (nil, error)
    }

    /// Keychain items the user refused (or never answered), with when to try again.
    private static let refused = OSAllocatedUnfairLock<[String: Date]>(initialState: [:])

    private enum SecurityRead { case data(Data), failed, timedOut }

    /// The item's secret as `/usr/bin/security` reads it.
    private static func securityRead(service: String, account: String) -> SecurityRead {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/security")
        process.arguments = ["find-generic-password", "-s", service, "-a", account, "-w"]
        let out = Pipe()
        process.standardOutput = out
        process.standardError = FileHandle.nullDevice
        let done = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in done.signal() }
        guard (try? process.run()) != nil else { return .failed }
        // A sign-in is a few KB, well inside the pipe's buffer, so it can wait for the end before reading.
        // Long enough to type a password into a dialog it shows.
        if done.wait(timeout: .now() + 60) == .timedOut { process.terminate(); return .timedOut }
        return process.terminationStatus == 0 ? .data(out.fileHandleForReading.readDataToEndOfFile()) : .failed
    }

    private static func oauth(from data: Data?) -> [String: Any]? {
        guard let data, let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return json["claudeAiOauth"] as? [String: Any]
    }

    /// "claude.weekly.weekly_all", "claude.weekly.weekly_model.claude-opus-4"; a second limit with the same
    /// description gets ".2". The old ids ("claude.limit.0") simply stop being used: pace history lives in memory,
    /// and an alert already sent under an old id can at worst go out once more.
    static func claudeLimitID(group: String, kind: String, model: String?, taken: inout Set<String>) -> String {
        let base = ["claude", group, kind, model ?? ""].filter { !$0.isEmpty }
            .map { $0.lowercased().replacingOccurrences(of: " ", with: "-") }.joined(separator: ".")
        var id = base == "claude" ? "claude.limit" : base
        var number = 2
        while taken.contains(id) {
            id = "\(base).\(number)"
            number += 1
        }
        taken.insert(id)
        return id
    }

    /// A limit without a model, outside the weekly group, that resets with the 5-hour window is that window again.
    static func isFiveHourRepeat(group: String, model: String?, resetsAt: Date?, fiveHourReset: Date?) -> Bool {
        guard model == nil, group != "weekly", let fiveHourReset else { return false }
        if group == "session" { return true }
        guard let resetsAt else { return false }
        return abs(resetsAt.timeIntervalSince(fiveHourReset)) < 120
    }

    private static func windowLabel(_ key: String) -> String {
        switch key {
        case "five_hour": return L("5 saat", "5-hour")
        case "seven_day": return L("Haftalık", "Weekly")
        case "extra_usage": return L("Ek kullanım", "Extra usage")
        default:
            let model = key.replacingOccurrences(of: "seven_day_", with: "").replacingOccurrences(of: "_", with: " ").capitalized
            return key.hasPrefix("seven_day_") ? model : key.replacingOccurrences(of: "_", with: " ").capitalized
        }
    }

    // MARK: Codex / ChatGPT

    static func codex(_ account: AIAccount) async -> AIStatus {
        var status = AIStatus(account: account)
        guard let data = FileManager.default.contents(atPath: account.file ?? NSHomeDirectory() + "/.codex/auth.json"),
              let auth = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tokens = auth["tokens"] as? [String: Any], let token = tokens["access_token"] as? String
        else {
            status.problem = L("Codex oturumu bulunamadı", "No Codex sign-in found")
            status.needsSignIn = true
            return status
        }
        var request = URLRequest(url: URL(string: "https://chatgpt.com/backend-api/wham/usage")!, timeoutInterval: 10)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("codex_cli_rs", forHTTPHeaderField: "User-Agent")
        if let account = tokens["account_id"] as? String { request.setValue(account, forHTTPHeaderField: "ChatGPT-Account-Id") }
        guard let json = await load(request, into: &status) else { return status }

        status.plan = (json["plan_type"] as? String)?.capitalized
        status.limits = codexLimits(json)
        if status.limits.isEmpty { status.problem = L("Limit bilgisi yok", "No limit data") }
        return status
    }

    /// Every object that carries "used_percent" is a window (primary = short, secondary = weekly). The plan's own
    /// windows come first, shortest first, and its longest is the main one. Caps on a single model or feature
    /// ("additional_rate_limits", e.g. a Codex model's own weekly window) follow under that model's name and are
    /// never the main one, so the menu bar and the account switch don't follow them.
    static func codexLimits(_ json: [String: Any], now: Date = Date()) -> [AILimit] {
        var windows: [(path: String, window: [String: Any])] = []
        collect(json, path: "", into: &windows)
        let extras = json["additional_rate_limits"] as? [[String: Any]] ?? []
        /// The index of the extra limit a window belongs to ("additional_rate_limits.0.rate_limit.primary_window").
        func extra(_ path: String) -> Int? {
            let parts = path.split(separator: ".")
            guard parts.count > 1, parts[0] == "additional_rate_limits" else { return nil }
            return Int(parts[1])
        }
        let ordered = windows.sorted { a, b in
            (extra(a.path) ?? -1, seconds(a.window), a.path) < (extra(b.path) ?? -1, seconds(b.window), b.path)
        }
        var limits: [AILimit] = []
        for (path, window) in ordered {
            guard let percent = number(window["used_percent"]) else { continue }
            var reset = date(window["reset_at"]) ?? date(window["resets_at"])
            if reset == nil, let after = number(window["reset_after_seconds"]) ?? number(window["resets_in_seconds"]) {
                reset = now.addingTimeInterval(after)
            }
            var label = durationLabel(seconds(window))
            let index = extra(path)
            if let index {
                let info = index < extras.count ? extras[index] : [:]
                let name = (info["limit_name"] as? String ?? info["metered_feature"] as? String)?
                    .trimmingCharacters(in: .whitespaces)
                if let name, !name.isEmpty {
                    let siblings = ordered.count(where: { extra($0.path) == index })
                    label = siblings > 1 ? "\(name) · \(label)" : name
                }
            }
            var limit = AILimit(id: "codex.\(path)", label: label, used: percent / 100, resetsAt: reset,
                                period: seconds(window) > 0 ? seconds(window) : nil)
            limit.scoped = index != nil
            limits.append(limit)
        }
        if let main = limits.lastIndex(where: { !$0.scoped }) ?? limits.indices.last { limits[main].primary = true }
        return limits
    }

    private static func collect(_ value: Any, path: String, into windows: inout [(path: String, window: [String: Any])]) {
        if let dict = value as? [String: Any] {
            if dict["used_percent"] != nil {
                windows.append((path, dict))
                return
            }
            for (key, child) in dict { collect(child, path: path.isEmpty ? key : "\(path).\(key)", into: &windows) }
        } else if let list = value as? [Any] {
            for (index, child) in list.enumerated() { collect(child, path: "\(path).\(index)", into: &windows) }
        }
    }

    private static func seconds(_ window: [String: Any]) -> Double {
        number(window["limit_window_seconds"]) ?? number(window["window_minutes"]).map { $0 * 60 } ?? 0
    }

    private static func durationLabel(_ seconds: Double) -> String {
        switch seconds {
        case 0: return L("Limit", "Limit")
        case ..<86_400: return L("\(Int((seconds / 3600).rounded())) saat", "\(Int((seconds / 3600).rounded()))-hour")
        case 518_400...: return L("Haftalık", "Weekly")
        default: return L("\(Int((seconds / 86_400).rounded())) gün", "\(Int((seconds / 86_400).rounded()))-day")
        }
    }

    // MARK: Gemini

    static func gemini(_ account: AIAccount) async -> AIStatus {
        var status = AIStatus(account: account)
        guard let data = FileManager.default.contents(atPath: account.file ?? NSHomeDirectory() + "/.gemini/oauth_creds.json"),
              let creds = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let saved = creds["access_token"] as? String
        else {
            status.problem = L("Gemini CLI oturumu bulunamadı", "No Gemini CLI sign-in found")
            status.needsSignIn = true
            return status
        }
        var token = saved
        if let expires = number(creds["expiry_date"]), expires / 1000 < Date().timeIntervalSince1970 + 60 {
            // The access token lasts an hour; Gemini CLI renews it only while it runs. Renew it here the same way,
            // in memory: Google keeps the refresh token, so the CLI's file stays valid as it is.
            guard let refresh = creds["refresh_token"] as? String, let client = GeminiCLI.client,
                  let fresh = await renew(URL(string: "https://oauth2.googleapis.com/token")!, [
                      "grant_type": "refresh_token", "refresh_token": refresh,
                      "client_id": client.id, "client_secret": client.secret,
                  ]), let access = fresh["access_token"] as? String
            else {
                expired(&status, tr: "Gemini CLI'yi", en: "Gemini CLI")
                return status
            }
            token = access
        }
        let base = "https://cloudcode-pa.googleapis.com/v1internal:"
        func post(_ method: String, _ body: [String: Any]) -> URLRequest {
            var request = URLRequest(url: URL(string: base + method)!, timeoutInterval: 10)
            request.httpMethod = "POST"
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try? JSONSerialization.data(withJSONObject: body)
            return request
        }
        let metadata = ["ideType": "IDE_UNSPECIFIED", "platform": "PLATFORM_UNSPECIFIED", "pluginType": "GEMINI"]
        guard let assist = await load(post("loadCodeAssist", ["metadata": metadata]), into: &status) else { return status }
        status.plan = (assist["currentTier"] as? [String: Any])?["name"] as? String
        // Google closed Gemini CLI's individual tier and sends people to Antigravity: no tier, "UNSUPPORTED_CLIENT".
        let ineligible = assist["ineligibleTiers"] as? [[String: Any]] ?? []
        if status.plan == nil, ineligible.contains(where: { $0["reasonCode"] as? String == "UNSUPPORTED_CLIENT" }) {
            status.problem = L("Google bu hesapta Gemini CLI kotasını kapattı (Antigravity'ye taşındı)",
                               "Google ended Gemini CLI quota for this account (moved to Antigravity)")
            return status
        }
        let project = (assist["cloudaicompanionProject"] as? String)
            ?? ((assist["cloudaicompanionProject"] as? [String: Any])?["id"] as? String)
        var body: [String: Any] = [:]
        if let project { body["project"] = project }
        guard let quota = await load(post("retrieveUserQuota", body), into: &status) else { return status }

        // { "buckets": [ { "modelId": "gemini-2.5-pro", "remainingFraction": 0.93, "resetTime": "…" } ] }
        var byModel: [String: AILimit] = [:]
        for bucket in quota["buckets"] as? [[String: Any]] ?? [] {
            guard let model = bucket["modelId"] as? String, let remaining = number(bucket["remainingFraction"]) else { continue }
            let limit = AILimit(id: "gemini.\(model)", label: modelLabel(model), used: 1 - remaining, resetsAt: date(bucket["resetTime"]),
                                period: 86_400)
            if (byModel[model]?.used ?? -1) < limit.used { byModel[model] = limit }
        }
        status.limits = byModel.values.sorted { $0.label < $1.label }
        if status.limits.isEmpty { status.problem = L("Limit bilgisi yok", "No limit data") }
        return status
    }

    /// "gemini-2.5-pro" → "2.5 Pro".
    private static func modelLabel(_ id: String) -> String {
        id.replacingOccurrences(of: "gemini-", with: "").split(separator: "-").map { $0.capitalized }.joined(separator: " ")
    }

    // MARK: Grok

    /// The refresh token goes only to xAI's own sign-in server over HTTPS, whatever address auth.json names.
    static func grokTokenURL(_ issuer: String) -> URL? {
        guard let base = URL(string: issuer), base.scheme == "https", let host = base.host?.lowercased(),
              ["x.ai", "grok.com"].contains(where: { host == $0 || host.hasSuffix("." + $0) }) else { return nil }
        return URL(string: issuer.hasSuffix("/") ? issuer + "oauth2/token" : issuer + "/oauth2/token")
    }

    /// Written to a new file that only you can read, then moved into place, so the tokens are never readable by
    /// others, not even for a moment.
    private static func writePrivately(_ data: Data, to path: String) {
        let temp = path + ".nabiz-\(UUID().uuidString.prefix(8))"
        // Created with its permissions, new and only for you, before a single byte goes in.
        let fd = open(temp, O_WRONLY | O_CREAT | O_EXCL, 0o600)
        guard fd >= 0 else { return }
        let written = data.withUnsafeBytes { write(fd, $0.baseAddress, $0.count) }
        close(fd)
        guard written == data.count, rename(temp, path) == 0 else {
            unlink(temp)
            return
        }
    }

    static func grok(_ account: AIAccount) async -> AIStatus {
        var status = AIStatus(account: account)
        let file = account.file ?? NSHomeDirectory() + "/.grok/auth.json"
        guard let data = FileManager.default.contents(atPath: file),
              let all = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let (entryKey, entry) = all.compactMap({ key, value in (value as? [String: Any]).map { (key, $0) } })
                  .first(where: { $0.1["key"] is String }),
              var token = entry["key"] as? String
        else {
            status.problem = L("Grok CLI oturumu bulunamadı", "No Grok CLI sign-in found")
            status.needsSignIn = true
            return status
        }
        if let expires = date(entry["expires_at"]), expires.timeIntervalSinceNow < 60 {
            // The token lasts a day. Renew it as the CLI would and write the new pair back, so the CLI keeps working
            // even if xAI replaced the refresh token.
            guard let refresh = entry["refresh_token"] as? String,
                  let client = entry["oidc_client_id"] as? String,
                  let issuer = entry["oidc_issuer"] as? String, let url = grokTokenURL(issuer),
                  let fresh = await renew(url, ["grant_type": "refresh_token", "refresh_token": refresh, "client_id": client]),
                  let access = fresh["access_token"] as? String
            else {
                expired(&status, tr: "Grok CLI'yi", en: "Grok CLI")
                return status
            }
            token = access
            var updated = entry
            updated["key"] = access
            if let next = fresh["refresh_token"] as? String { updated["refresh_token"] = next }
            if let seconds = number(fresh["expires_in"]) {
                let formatter = ISO8601DateFormatter()
                formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
                updated["expires_at"] = formatter.string(from: Date().addingTimeInterval(seconds))
            }
            // The CLI may have renewed it meanwhile: then its newer pair stays and ours isn't written over it.
            let now = FileManager.default.contents(atPath: file).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            if var current = now, ((current[entryKey] as? [String: Any])?["refresh_token"] as? String) == refresh {
                // Onto the file as it is now, so anything else the CLI changed meanwhile stays.
                current[entryKey] = updated
                if let out = try? JSONSerialization.data(withJSONObject: current, options: [.prettyPrinted, .sortedKeys]) {
                    writePrivately(out, to: file)
                }
            }
        }
        func get(_ path: String) -> URLRequest {
            var request = URLRequest(url: URL(string: "https://cli-chat-proxy.grok.com/v1/" + path)!, timeoutInterval: 10)
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            request.setValue("xai-grok-cli", forHTTPHeaderField: "X-XAI-Token-Auth")
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            return request
        }
        // A team account answers 412 "no personal team": it has no quota of its own.
        if let (body, response) = try? await URLSession.shared.data(for: get("billing?format=credits")),
           (response as? HTTPURLResponse)?.statusCode == 412,
           String(decoding: body, as: UTF8.self).localizedCaseInsensitiveContains("no personal team") {
            status.problem = L("Takım hesabının kişisel kotası yok", "Team accounts have no personal quota")
            return status
        }
        guard let billing = await load(get("billing?format=credits"), into: &status) else { return status }
        // { "config": { "currentPeriod": { "type": "USAGE_PERIOD_TYPE_WEEKLY", "start": "…", "end": "…" },
        //               "creditUsagePercent": 12.5, "onDemandCap": { "val": 0 } } } — a zero percent is left out.
        let config = billing["config"] as? [String: Any] ?? [:]
        let period = config["currentPeriod"] as? [String: Any] ?? [:]
        if let start = date(period["start"]), let end = date(period["end"]), end > start {
            let weekly = (period["type"] as? String) == "USAGE_PERIOD_TYPE_WEEKLY"
            status.limits.append(AILimit(id: "grok.credits", label: weekly ? windowLabel("seven_day") : L("Dönem", "Period"),
                                         used: min(max((number(config["creditUsagePercent"]) ?? 0) / 100, 0), 1),
                                         resetsAt: end, primary: true, period: end.timeIntervalSince(start)))
        }
        if let settings = await loadQuietly(get("settings")),
           let tier = (settings["subscription_tier_display"] as? String)?.trimmingCharacters(in: .whitespaces), !tier.isEmpty {
            status.plan = tier
        }
        if status.limits.isEmpty { status.problem = L("Limit bilgisi yok", "No limit data") }
        return status
    }

    // MARK: Helpers

    /// A form-encoded OAuth token request; the JSON answer, or nil when it was refused.
    private static func renew(_ url: URL, _ fields: [String: String]) async -> [String: Any]? {
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        request.httpBody = Data(fields.map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")" }
            .joined(separator: "&").utf8)
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }

    /// Like `load`, for extras (a plan name) whose failure should not hide the limits.
    private static func loadQuietly(_ request: URLRequest) async -> [String: Any]? {
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }

    /// Loads a JSON object, or fills `status.problem` with why it could not.
    private static func load(_ request: URLRequest, into status: inout AIStatus) async -> [String: Any]? {
        guard let (data, response) = try? await URLSession.shared.data(for: request) else {
            status.problem = L("Bağlanılamadı", "Could not connect")
            return nil
        }
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200 else {
            if code == 429 {
                let header = (response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Retry-After")
                status.retryAfter = header.flatMap(TimeInterval.init) ?? 0
                status.problem = L("Çok sık soruldu, birazdan yeniden denenecek", "Asked too often, will try again shortly")
                return nil
            }
            status.needsSignIn = code == 401 || code == 403
            status.problem = code == 401 || code == 403
                ? L("Oturum geçersiz, CLI'yi bir kez aç", "Sign-in rejected, open the CLI once")
                : L("Okunamadı (HTTP \(code))", "Could not read (HTTP \(code))")
            return nil
        }
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            status.problem = L("Beklenmeyen cevap", "Unexpected response")
            return nil
        }
        return json
    }

    private static func number(_ value: Any?) -> Double? {
        switch value {
        case let n as NSNumber: n.doubleValue
        case let s as String: Double(s)
        default: nil
        }
    }

    /// ISO 8601 (with or without fractional seconds) or epoch seconds.
    private static func date(_ value: Any?) -> Date? {
        if let seconds = number(value), seconds > 1_000_000_000 {
            return Date(timeIntervalSince1970: seconds > 10_000_000_000 ? seconds / 1000 : seconds)
        }
        guard let text = value as? String else { return nil }
        let withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return withFraction.date(from: text) ?? ISO8601DateFormatter().date(from: text)
    }
}

/// Gemini CLI's own OAuth client, read from the installed CLI (an installed app's client "secret" ships in it, so
/// it is not kept in Nabız's source). Found once, in the CLI's bundled JavaScript.
private enum GeminiCLI {
    static let client: (id: String, secret: String)? = {
        let fm = FileManager.default
        var roots = ["/opt/homebrew/lib/node_modules/@google/gemini-cli", "/usr/local/lib/node_modules/@google/gemini-cli"]
        if let resolved = try? fm.destinationOfSymbolicLink(atPath: "/opt/homebrew/bin/gemini") {
            let url = URL(fileURLWithPath: resolved, relativeTo: URL(fileURLWithPath: "/opt/homebrew/bin")).standardizedFileURL
            roots.insert(url.deletingLastPathComponent().deletingLastPathComponent().path, at: 0)
        }
        for root in roots {
            for dir in [root + "/bundle", root + "/dist", root] {
                for name in (try? fm.contentsOfDirectory(atPath: dir)) ?? [] where name.hasSuffix(".js") {
                    guard let text = try? String(contentsOfFile: dir + "/" + name, encoding: .utf8),
                          text.contains("OAUTH_CLIENT_SECRET"),
                          let id = value("OAUTH_CLIENT_ID", in: text), let secret = value("OAUTH_CLIENT_SECRET", in: text)
                    else { continue }
                    return (id, secret)
                }
            }
        }
        return nil
    }()

    /// `NAME = "value"` in the CLI's source.
    private static func value(_ name: String, in text: String) -> String? {
        guard let match = text.firstMatch(of: try! Regex("\\b\(name)\\s*=\\s*\"([^\"]+)\"")) else { return nil }
        return match.output[1].substring.map(String.init)
    }
}
