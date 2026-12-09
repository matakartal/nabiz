// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import Foundation
import Observation

/// A Homebrew package with a newer version waiting.
struct BrewPackage: Sendable, Identifiable, Hashable {
    let name: String
    let installed: String
    let latest: String
    let cask: Bool

    var id: String { (cask ? "cask:" : "formula:") + name }
}

enum Homebrew {
    static let cli = ["/opt/homebrew/bin/brew", "/usr/local/bin/brew"].first(where: FileManager.default.isExecutableFile)

    /// Quiet, local-only and non-interactive: no self-update before a command, no clean-up we didn't ask for, no
    /// hints, and nothing that waits for a password (a cask that needs one fails instead of hanging).
    static let environment = ["HOMEBREW_NO_AUTO_UPDATE=1", "HOMEBREW_NO_INSTALL_CLEANUP=1", "HOMEBREW_NO_ENV_HINTS=1",
                              "HOMEBREW_NO_ANALYTICS=1", "NONINTERACTIVE=1"]

    /// Nabız updates itself; upgrading its own cask from inside it would replace the app while it runs.
    static let ownCask = "nabiz"

    /// What's out of date, from Homebrew's local copy of the package list (no network). Nil when brew failed.
    static func outdated() -> [BrewPackage]? {
        guard let cli else { return nil }
        let result = Shell.run("/usr/bin/env", environment + [cli, "outdated", "--json=v2"], timeout: 60)
        guard result.ok else { return nil }
        return parse(result.output)
    }

    /// Fetches the newest package list from Homebrew. Network; only when the user asks or turned the daily check on.
    static func update() -> Bool {
        guard let cli else { return false }
        return Shell.run("/usr/bin/env", environment + [cli, "update", "--quiet"], timeout: 300).ok
    }

    /// Upgrades the given packages; formulae and casks go separately so a name both use can't pick the wrong one.
    static func upgrade(_ packages: [BrewPackage]) {
        guard let cli else { return }
        let formulae = packages.filter { !$0.cask }.map(\.name)
        let casks = packages.filter(\.cask).map(\.name)
        if !formulae.isEmpty { Shell.run("/usr/bin/env", environment + [cli, "upgrade", "--formula"] + formulae, timeout: 3600) }
        if !casks.isEmpty { Shell.run("/usr/bin/env", environment + [cli, "upgrade", "--cask"] + casks, timeout: 3600) }
    }

    // MARK: Rules (pure, tested)

    /// `brew outdated --json=v2`. Pinned formulae and Nabız itself are left out: neither is upgraded from here.
    static func parse(_ json: String) -> [BrewPackage]? {
        guard let data = json.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        func packages(_ key: String, cask: Bool) -> [BrewPackage] {
            (root[key] as? [[String: Any]] ?? []).compactMap { item in
                guard let name = item["name"] as? String, !name.isEmpty, item["pinned"] as? Bool != true,
                      !(cask && name == ownCask) else { return nil }
                // Older versions of brew give casks one string; newer ones a list, newest last.
                let installed = (item["installed_versions"] as? [String])?.last ?? item["installed_versions"] as? String ?? ""
                return BrewPackage(name: name, installed: installed, latest: item["current_version"] as? String ?? "", cask: cask)
            }
        }
        return (packages("formulae", cask: false) + packages("casks", cask: true)).sorted { $0.name < $1.name }
    }

    /// "1.2.3 → 1.3.0"; just the new version when the old one isn't known.
    static func versions(_ package: BrewPackage) -> String {
        package.installed.isEmpty ? package.latest : "\(package.installed) → \(package.latest)"
    }
}

/// Homebrew packages with an update waiting, read while the panel is open, and upgraded in place on a tap.
@MainActor
@Observable
final class HomebrewStore {
    static let shared = HomebrewStore()
    private(set) var outdated: [BrewPackage] = []
    /// Packages being upgraded now.
    private(set) var upgrading: Set<String> = []
    private(set) var checking = false
    private(set) var checkedAt: Date?
    /// Set by the panel, so a finished upgrade flashes there or, with the panel closed, comes as a notification.
    @ObservationIgnored var panelOpen = false
    @ObservationIgnored private var readAt: Date?
    @ObservationIgnored private var reading = false

    var installed: Bool { Homebrew.cli != nil }
    var busy: Bool { checking || !upgrading.isEmpty }

    var summary: String {
        L("\(outdated.count) güncelleme", outdated.count == 1 ? "1 update" : "\(outdated.count) updates")
    }

    /// Reads what's out of date from Homebrew's local list, at most every 10 minutes; with the daily check on, it
    /// fetches a fresh list first once a day.
    func refresh(force: Bool = false) {
        guard installed, !reading, !busy else { return }
        if Prefs.bool(Prefs.homebrewDailyCheck), Date().timeIntervalSince(lastUpdate) > 86_400 {
            check()
            return
        }
        guard force || readAt.map({ Date().timeIntervalSince($0) > 600 }) ?? true else { return }
        reading = true
        Task {
            if let list = await Task.detached(priority: .utility) { Homebrew.outdated() }.value { outdated = list }
            readAt = Date()
            reading = false
        }
    }

    /// Asks Homebrew for the newest versions (network), then lists what's out of date.
    func check() {
        guard installed, !busy else { return }
        checking = true
        Task {
            let ok = await Task.detached(priority: .userInitiated) { Homebrew.update() }.value
            if ok { UserDefaults.standard.set(Date(), forKey: Prefs.homebrewUpdatedAt) }
            if let list = await Task.detached(priority: .userInitiated) { Homebrew.outdated() }.value { outdated = list }
            readAt = Date()
            checkedAt = Date()
            checking = false
            if !ok { Monitor.panelActions.flash(L("Homebrew'a ulaşılamadı", "Couldn't reach Homebrew")) }
        }
    }

    func upgradeAll() { upgrade(outdated) }

    /// Upgrades in the background; the rows show a spinner, and the panel (or a notification once it's closed) says
    /// how it went. A package still out of date afterwards gets "Open in Terminal", where brew can ask what it needs.
    func upgrade(_ packages: [BrewPackage]) {
        let packages = packages.filter { !upgrading.contains($0.id) }
        guard installed, !checking, !packages.isEmpty else { return }
        upgrading.formUnion(packages.map(\.id))
        Task {
            let list = await Task.detached(priority: .userInitiated) { () -> [BrewPackage]? in
                Homebrew.upgrade(packages)
                return Homebrew.outdated()
            }.value
            upgrading.subtract(packages.map(\.id))
            if let list { outdated = list }
            readAt = Date()
            let failed = packages.filter { package in outdated.contains { $0.id == package.id } }
            report(done: packages.count - failed.count, failed: failed)
        }
    }

    /// Opens Terminal with brew upgrading the ones that couldn't be done here (a password, a question, a running app).
    func openInTerminal(_ packages: [BrewPackage]) {
        guard let cli = Homebrew.cli, !packages.isEmpty else { return }
        var commands: [String] = []
        let formulae = packages.filter { !$0.cask }.map { Shell.quote($0.name) }
        let casks = packages.filter(\.cask).map { Shell.quote($0.name) }
        if !formulae.isEmpty { commands.append("\(Shell.quote(cli)) upgrade --formula \(formulae.joined(separator: " "))") }
        if !casks.isEmpty { commands.append("\(Shell.quote(cli)) upgrade --cask \(casks.joined(separator: " "))") }
        TerminalLauncher.open(NSHomeDirectory(), run: commands.joined(separator: "; "), title: "Homebrew")
    }

    private var lastUpdate: Date { UserDefaults.standard.object(forKey: Prefs.homebrewUpdatedAt) as? Date ?? .distantPast }

    private func report(done: Int, failed: [BrewPackage]) {
        let title: String
        let body: String
        if failed.isEmpty {
            title = done == 1 ? L("Paket güncellendi", "Package updated") : L("\(done) paket güncellendi", "\(done) packages updated")
            body = L("Homebrew paketleri güncel.", "Your Homebrew packages are up to date.")
        } else {
            title = L("\(failed.count) paket güncellenemedi", failed.count == 1 ? "1 package couldn't update" : "\(failed.count) packages couldn't update")
            body = L("Panelden Terminal'de açıp bakabilirsin: \(failed.map(\.name).joined(separator: ", "))",
                     "Open them in Terminal from the panel: \(failed.map(\.name).joined(separator: ", "))")
        }
        if panelOpen {
            Monitor.panelActions.flash(title)
        } else {
            Notifier.shared.post(id: "homebrew", title: title, body: body, open: .komuta(.developer))
        }
    }
}
