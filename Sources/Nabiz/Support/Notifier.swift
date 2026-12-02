// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import UserNotifications

/// Opt-in alerts for the two things worth interrupting for: memory turning critical, and an AI limit almost used up.
/// Each fires once per episode: memory again only after it recovered, an AI window again only after it reset.
@MainActor
final class Notifier {
    static let shared = Notifier()

    private var memoryWasCritical = false
    private var cpuWarned = false
    private var diskWarned = false
    private var batteryWarned = false
    /// The last fresh reading of every AI limit, to notice a reset.
    private var aiLast: [String: (used: Double, resetsAt: Date?)] = [:]

    /// Asks macOS for permission; the Notifications setting goes back off if the user declines
    /// (unless `keepSetting`, for price alerts, which don't depend on that setting).
    func requestPermission(keepSetting: Bool = false) {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, _ in
            if !granted && !keepSetting {
                Task { @MainActor in
                    UserDefaults.standard.set(false, forKey: Prefs.notifications)
                    // Turned off before (macOS asks only once): show where to turn it back on instead of just
                    // switching back off with no word.
                    let id = Bundle.main.bundleIdentifier ?? ""
                    if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=\(id)") {
                        NSWorkspace.shared.open(url)
                    }
                }
            }
        }
    }

    /// Where clicking a notification takes you.
    enum Open {
        case komuta(KomutaPage)
        case url(URL)
        case reveal(URL)

        var value: String {
            switch self {
            case .komuta(let page): "komuta:" + page.name
            case .url(let url): "url:" + url.absoluteString
            case .reveal(let file): "reveal:" + file.path
            }
        }

        /// Goes there (a click on the notification).
        @MainActor static func go(_ value: String) {
            if value.hasPrefix("komuta:") {
                KomutaWindow.show(KomutaPage(name: String(value.dropFirst(7))) ?? .overview)
            } else if value.hasPrefix("url:"), let url = URL(string: String(value.dropFirst(4))) {
                NSWorkspace.shared.open(url)
            } else if value.hasPrefix("reveal:") {
                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: String(value.dropFirst(7)))])
            }
        }
    }

    /// For features with their own opt-in (price alerts, reminders, timers). The same `id` replaces the last one, so
    /// Notification Center keeps one of each instead of filling up. `sound: false` when the feature plays its own.
    func post(id: String, title: String, body: String, open: Open? = nil, sound: Bool = true) {
        send(id: id, title: title, body: body, open: open, sound: sound)
    }

    func check(monitor: Monitor) {
        guard Prefs.bool(Prefs.notifications) else { return }

        // Memory and CPU go back and forth around their lines: once an hour at most, however often they cross.
        let critical = monitor.system?.pressure == .critical
        if critical && !memoryWasCritical, NotifyLog.allow("memory", every: 3600) {
            let advice = monitor.advice.first { $0.id == "memory" }
            send(id: "memory", title: L("Bellek kritik seviyede", "Memory is critical"),
                 body: advice?.detail ?? L("Ağır uygulamaları kapat.", "Quit heavy apps."), open: .komuta(.overview))
        }
        memoryWasCritical = critical

        // CPU pinned above 90% for three minutes: name what is doing it.
        if let since = monitor.busySince, Date().timeIntervalSince(since) >= 180 {
            if !cpuWarned {
                cpuWarned = true
                guard NotifyLog.allow("cpu", every: 3600) else { return checkRest(monitor) }
                let top = monitor.top(by: .cpu, count: 1).first
                send(id: "cpu", title: L("İşlemci 3 dakikadır çok yoğun", "CPU busy for 3 minutes"),
                     body: top.map { L("En çok \($0.name) kullanıyor (\(Format.percent($0.cpu))).", "\($0.name) uses the most (\(Format.percent($0.cpu))).") }
                         ?? L("Mac yavaşlayabilir ve ısınabilir.", "The Mac may slow down and heat up."), open: .komuta(.overview))
            }
        } else if monitor.busySince == nil {
            cpuWarned = false
        }
        checkRest(monitor)
    }

    private func checkRest(_ monitor: Monitor) {

        // Disk under 10 GB: once, until it is back above 15 GB.
        if let free = monitor.system?.diskFree {
            // Once a day while it stays low, across relaunches too.
            if free < 10 << 30, !diskWarned, NotifyLog.allow("disk", every: 86_400) {
                diskWarned = true
                send(id: "disk", title: L("Disk dolmak üzere", "Disk almost full"),
                     body: L("\(Format.bytes(free)) boş kaldı. Nabız'daki Xcode temizliği ya da Depolama ayarları yardımcı olabilir.",
                             "\(Format.bytes(free)) left. Nabız's Clean Xcode or Storage settings can help."), open: .komuta(.developer))
            } else if free > 15 << 30 {
                diskWarned = false
                NotifyLog.forget("disk")
            }
        }

        // Battery at 10% on battery power: once per discharge.
        if let battery = monitor.battery {
            if !battery.plugged, battery.percent <= 10, !batteryWarned, NotifyLog.allow("battery", every: 2 * 3600) {
                batteryWarned = true
                send(id: "battery", title: L("Pil %\(battery.percent)", "Battery at \(battery.percent)%"),
                     body: L("Şarja takmazsan Mac yakında uyuyacak.", "Plug in soon, or the Mac will go to sleep."), sound: true)
            } else if battery.plugged {
                batteryWarned = false
            }
        }

        // Limits kept from an earlier reading (the latest one failed) say nothing new.
        for status in AILimitsStore.shared.statuses where !status.stale {
            for limit in status.limits {
                let before = aiLast[limit.id]
                aiLast[limit.id] = (limit.used, limit.resetsAt)
                if let before, AIResetRule.didReset(before: before, now: (limit.used, limit.resetsAt)),
                   AIAlertLog.shouldSend("reset", limit: limit.id, resetsAt: limit.resetsAt) {
                    send(id: "reset-\(limit.id)",
                         title: L("\(AILimitsStore.shared.title(status)) limiti sıfırlandı", "\(AILimitsStore.shared.title(status)) limit has reset"),
                         body: L("\(limit.label): yeniden \(Format.percent(limit.remaining)) kullanılabilir.",
                                 "\(limit.label): \(Format.percent(limit.remaining)) is available again."), open: .komuta(.overview))
                }
                guard let pace = limit.pace else {
                    almostUsed(status, limit)
                    continue
                }
                if limit.burningFast, let runway = pace.runway,
                   AIAlertLog.shouldSend("burn", limit: limit.id, resetsAt: limit.resetsAt) {
                    send(id: "burn-\(limit.id)",
                         title: L("\(AILimitsStore.shared.title(status)) hızlı bitiyor", "\(AILimitsStore.shared.title(status)) is burning fast"),
                         body: L("\(limit.label): bu hızla \(Format.duration(runway)) sonra biter, sıfırlanmadan önce.",
                                 "\(limit.label): at this speed it runs out in \(Format.duration(runway)), before it resets."),
                         open: .komuta(.overview))
                }
                if pace.unusedNearReset, AIAlertLog.shouldSend("unused", limit: limit.id, resetsAt: limit.resetsAt) {
                    send(id: "unused-\(limit.id)",
                         title: L("\(AILimitsStore.shared.title(status)): kullan ya da kaybet", "\(AILimitsStore.shared.title(status)): use it or lose it"),
                         body: L("\(limit.label) limitinin \(Format.percent(limit.remaining))'i duruyor ve bir günden az sonra sıfırlanıyor.",
                                 "\(Format.percent(limit.remaining)) of \(limit.label) is left and it resets in under a day."),
                         open: .komuta(.overview))
                }
                almostUsed(status, limit)
            }
        }
    }

    private func almostUsed(_ status: AIStatus, _ limit: AILimit) {
        // "Burning fast" already told of this window running out: one warning a window, not two.
        guard limit.remaining < 0.1, !AIAlertLog.wasSent("burn", limit: limit.id, resetsAt: limit.resetsAt),
              AIAlertLog.shouldSend("low", limit: limit.id, resetsAt: limit.resetsAt) else { return }
        let reset = limit.resetsAt.map { L(" \(Format.countdown(until: $0)) sonra sıfırlanır.", " Resets in \(Format.countdown(until: $0)).") } ?? ""
        send(id: "low-\(limit.id)", title: L("\(AILimitsStore.shared.title(status)) limiti bitmek üzere", "\(AILimitsStore.shared.title(status)) limit almost used"),
             body: L("\(limit.label): \(Format.percent(limit.remaining)) kaldı.", "\(limit.label): \(Format.percent(limit.remaining)) left.") + reset,
             open: .komuta(.overview))
    }

    /// Shows it, first asking macOS for permission if it was never asked: asking and posting at once used to lose
    /// the very first notification while the question was still on screen.
    /// The main switch moved: off clears what is waiting, on sets the reminders again.
    static func applyMainSwitch() {
        let center = UNUserNotificationCenter.current()
        guard Prefs.bool(Prefs.notificationsAll) else {
            center.removeAllPendingNotificationRequests()
            return
        }
        KomutaWeeklyReminder.update()
        ReadingStore.shared.scheduleReminder()
        HabitStore.shared.scheduleReminder()
        TodoReminders.resync()
    }

    nonisolated static func deliver(_ request: UNNotificationRequest) {
        guard Prefs.bool(Prefs.notificationsAll) else { return }
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
            guard settings.authorizationStatus == .notDetermined else {
                center.add(request)
                return
            }
            center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
                if granted { center.add(request) }
            }
        }
    }

    private func send(id: String, title: String, body: String, open: Open? = nil, sound: Bool = true) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        if sound { content.sound = .default }
        if let open { content.userInfo = ["open": open.value] }
        Self.deliver(UNNotificationRequest(identifier: id, content: content, trigger: nil))
    }
}

/// A limit worth announcing as reset: it had nearly run out (90% used), and now usage fell back by more than a
/// quarter (providers move their reset time a little on every reading, so the time alone is not enough).
enum AIResetRule {
    static func didReset(before: (used: Double, resetsAt: Date?), now: (used: Double, resetsAt: Date?)) -> Bool {
        guard before.used >= 0.9, now.used <= before.used - 0.25 else { return false }
        // A window that rolled over ends later than the old one; a provider correcting a number does not.
        guard let old = before.resetsAt, let new = now.resetsAt else { return true }
        return new.timeIntervalSince(old) > 3600
    }
}

/// Remembers, across restarts, which AI alerts were sent. Each kind of alert goes out at most once per limit window:
/// providers report the reset time a little differently on every reading, so the window is matched to the hour,
/// and the same alert never repeats within 12 hours whatever the provider reports.
@MainActor
enum AIAlertLog {
    private static let key = "aiAlertLog"
    static let cooldown: TimeInterval = 12 * 3600

    /// This kind of alert already went out for this window (without recording anything).
    static func wasSent(_ kind: String, limit: String, resetsAt: Date?, defaults: UserDefaults = .standard) -> Bool {
        let log = defaults.dictionary(forKey: key) as? [String: [Double]] ?? [:]
        guard let entry = log["\(kind):\(limit)"], entry.count == 2 else { return false }
        return abs(entry[0] - ((resetsAt?.timeIntervalSince1970 ?? 0) / 3600).rounded()) <= 1
    }

    static func shouldSend(_ kind: String, limit: String, resetsAt: Date?, now: Date = Date(),
                           defaults: UserDefaults = .standard) -> Bool {
        var log = defaults.dictionary(forKey: key) as? [String: [Double]] ?? [:]
        let id = "\(kind):\(limit)"
        let window = ((resetsAt?.timeIntervalSince1970 ?? 0) / 3600).rounded()
        if let entry = log[id], entry.count == 2 {
            let (sentWindow, sentAt) = (entry[0], entry[1])
            let sameWindow = abs(sentWindow - window) <= 1
            if sameWindow || now.timeIntervalSince1970 - sentAt < cooldown { return false }
        }
        log[id] = [window, now.timeIntervalSince1970]
        defaults.set(log, forKey: key)
        return true
    }
}

/// When each kind of alert last went out, kept across relaunches, so a value hovering at its line (memory, the CPU,
/// a nearly full disk) can't bring the same alert again and again.
@MainActor
enum NotifyLog {
    private static let key = "notifyLog"

    /// True (and remembered) when `kind` last went out at least `every` seconds ago.
    static func allow(_ kind: String, every: TimeInterval, now: Date = Date(), defaults: UserDefaults = .standard) -> Bool {
        var log = defaults.dictionary(forKey: key) as? [String: Double] ?? [:]
        if let last = log[kind], now.timeIntervalSince1970 - last < every { return false }
        log[kind] = now.timeIntervalSince1970
        defaults.set(log, forKey: key)
        return true
    }

    /// The condition is over (the disk has room again): the next time it comes, it's news.
    static func forget(_ kind: String, defaults: UserDefaults = .standard) {
        var log = defaults.dictionary(forKey: key) as? [String: Double] ?? [:]
        guard log.removeValue(forKey: kind) != nil else { return }
        defaults.set(log, forKey: key)
    }
}
