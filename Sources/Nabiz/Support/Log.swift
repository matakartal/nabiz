// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation
import OSLog

/// What went wrong, in macOS's own log, so a problem someone reports can be traced. Only Nabız's own doings are
/// written (a command that hung, a file it couldn't read, an update it refused), never what you type, copy, ask or
/// read. Nothing leaves the Mac: Settings → About → "Copy the log" puts this run's lines on the clipboard to send.
enum Log {
    nonisolated static let subsystem = "app.nabiz.menubar"

    nonisolated static let shell = Logger(subsystem: subsystem, category: "shell")
    nonisolated static let storage = Logger(subsystem: subsystem, category: "storage")
    nonisolated static let update = Logger(subsystem: subsystem, category: "update")
    nonisolated static let mcp = Logger(subsystem: subsystem, category: "mcp")
    nonisolated static let ai = Logger(subsystem: subsystem, category: "ai")

    /// This run's lines, oldest first, at most `limit` of them, with your home folder shown as ~.
    nonisolated static func recentText(limit: Int = 2_000) -> String {
        guard let store = try? OSLogStore(scope: .currentProcessIdentifier) else { return "" }
        let predicate = NSPredicate(format: "subsystem == %@", subsystem)
        guard let entries = try? store.getEntries(matching: predicate) else { return "" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        var lines: [String] = []
        for case let entry as OSLogEntryLog in entries {
            lines.append(line(date: formatter.string(from: entry.date), level: entry.level, category: entry.category,
                              message: entry.composedMessage))
            if lines.count > limit { lines.removeFirst(lines.count - limit) }
        }
        return lines.joined(separator: "\n")
    }

    /// One line of the copied log.
    nonisolated static func line(date: String, level: OSLogEntryLog.Level, category: String, message: String) -> String {
        let name = switch level {
        case .fault: "FAULT"
        case .error: "ERROR"
        case .notice: "note"
        case .info: "info"
        case .debug: "debug"
        default: "-"
        }
        return "\(date) \(name) [\(category)] \(redacted(message))"
    }

    /// The home folder names the user; ~ says the same without it.
    nonisolated static func redacted(_ message: String) -> String {
        message.replacingOccurrences(of: NSHomeDirectory(), with: "~")
    }

    /// Header and lines, ready for the clipboard.
    nonisolated static func report() -> String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        let system = ProcessInfo.processInfo.operatingSystemVersionString
        let body = recentText()
        return "Nabız \(version) (\(build)) · macOS \(system)\n\n" + (body.isEmpty ? "(nothing logged in this run)" : body)
    }
}
