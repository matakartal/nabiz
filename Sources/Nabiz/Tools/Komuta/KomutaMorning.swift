// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit

/// Opens Komuta once a day, the first time the Mac is used after 5 in the morning (Nabız starting, the Mac waking or
/// being unlocked), when that is turned on in Settings → Komuta. No timer: it only listens for those moments.
@MainActor
enum KomutaMorning {
    private static var observers: [NSObjectProtocol] = []

    static func start() {
        guard observers.isEmpty else { return }
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification, NSWorkspace.screensDidWakeNotification] {
            observers.append(workspace.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { check() }
            })
        }
        observers.append(DistributedNotificationCenter.default().addObserver(forName: .init("com.apple.screenIsUnlocked"), object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { check() }
        })
        // A moment after launch, so the menu bar and the panel come first.
        Task {
            try? await Task.sleep(for: .seconds(3))
            check()
        }
    }

    static func check(now: Date = Date()) {
        guard Prefs.bool(Prefs.komutaMorning), shouldOpen(now: now, last: Prefs.string(Prefs.komutaMorningDay)) else { return }
        UserDefaults.standard.set(day(now), forKey: Prefs.komutaMorningDay)
        KomutaWindow.show(.overview)
    }

    /// After 5 in the morning, and not yet today.
    nonisolated static func shouldOpen(now: Date, last: String, calendar: Calendar = .current) -> Bool {
        calendar.component(.hour, from: now) >= 5 && day(now, calendar: calendar) != last
    }

    /// "2026-11-29" for the day `date` falls on.
    nonisolated static func day(_ date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}
