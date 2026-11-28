// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation

/// Claude Code for an AI app: what it used and what that would cost at API prices, and which sessions are open,
/// working or waiting for the user.
@MainActor
extension MCPTools {
    static var claudeTools: [MCPTool] {
        [
            MCPTool(name: "claude_usage", title: "Claude Code usage",
                    description: """
                    Claude Code's token use on this Mac and what it would cost at Claude API list prices (USD): today, \
                    yesterday, the last hour, each day, and the biggest projects, models and sessions. Read from Claude Code's \
                    own transcripts (every account folder, subagents included); only token counts are read. A subscription \
                    pays a flat fee instead, so the cost is the API-price worth of the use, not a bill.
                    """,
                    group: .basic,
                    properties: ["days": ["type": "integer", "minimum": 1, "maximum": ClaudeUsage.days,
                                          "description": "Days back, today included; default 7"],
                                 "project": ["type": "string", "description": "Only projects whose folder name contains this, e.g. \"nabiz\""]]) { args in
                try await claudeUsage(days: int(args["days"]) ?? 7, project: args["project"] as? String)
            },
            MCPTool(name: "claude_sessions", title: "Open Claude Code sessions",
                    description: """
                    The Claude Code sessions running on this Mac, the ones waiting for the user first: title, project folder, \
                    status (waiting, working, idle), what a waiting one waits for (a permission prompt), where it runs \
                    (Claude app, Terminal, Agent SDK), the account, when it started and last changed, and what it has used so far.
                    """,
                    group: .basic) { _ in await claudeSessions() },
        ]
    }

    static func claudeUsage(days: Int, project: String?) async throws -> String {
        guard ClaudeUsageStore.isOn else {
            throw MCPToolError("Claude Code usage is turned off. The user can turn it on in Nabız → Settings → AI limits.")
        }
        let records = await ClaudeUsageStore.shared.current()
        return json(ClaudeUsageReport.object(records, days: days, project: project))
    }

    static func claudeSessions() async -> String {
        let sessions = await ClaudeSessionStore.shared.current()
        let usage = ClaudeUsageStore.isOn ? ClaudeUsageStore.shared : nil
        if usage != nil { _ = await ClaudeUsageStore.shared.current(maxAge: 30) }
        let store = ClaudeSessionStore.shared
        let list = sessions.map { session -> [String: Any] in
            var entry: [String: Any] = ["title": ClaudeSessions.title(session), "folder": session.cwd,
                                        "status": ClaudeUsageReport.status(session.status),
                                        "started_in": ClaudeSessions.entrypointName(session.entrypoint)]
            if !session.sessionID.isEmpty { entry["session_id"] = session.sessionID }
            if let project = ClaudeSessions.project(session.cwd) { entry["project"] = project }
            if session.status == .waiting { entry["waiting_for"] = session.waitingFor ?? "the user" }
            if let account = store.account(session) { entry["account"] = account }
            if let started = session.startedAt { entry["started_at"] = ClaudeUsageReport.iso(started) }
            if session.lastActivity > .distantPast { entry["last_activity"] = ClaudeUsageReport.iso(session.lastActivity) }
            if let total = usage?.session(session.sessionID) { entry["usage"] = ClaudeUsageReport.total(total) }
            return entry
        }
        return json(["sessions": list, "waiting": sessions.count(where: { $0.status == .waiting }),
                     "working": sessions.count(where: { $0.status == .busy })] as [String: Any])
    }
}

/// The usage report AI apps get (and `Nabiz --claude-usage` prints), kept apart from the store so it can be tested.
enum ClaudeUsageReport {
    static let prices = """
        Claude API list prices per million tokens; cache writes cost 1.25x input when kept 5 minutes and 2x when kept an \
        hour. A Claude subscription pays a flat fee instead: this is what the same use would cost on the API.
        """

    static func object(_ records: [ClaudeUsageRecord], days: Int, project: String?, now: Date = Date(),
                       calendar: Calendar = .current) -> [String: Any] {
        let days = min(max(days, 1), ClaudeUsage.days)
        let today = calendar.startOfDay(for: now)
        let from = calendar.date(byAdding: .day, value: -(days - 1), to: today) ?? today
        var list = records.filter { $0.start >= from }
        if let project = project?.trimmingCharacters(in: .whitespaces), !project.isEmpty {
            list = list.filter { $0.project.localizedCaseInsensitiveContains(project) }
        }
        var result: [String: Any] = ["currency": "USD", "prices": prices, "days": days,
                                     "total": total(ClaudeUsage.total(list, from: from)),
                                     "today": total(ClaudeUsage.total(list, from: today)),
                                     "last_hour": total(ClaudeUsage.total(list, from: now.addingTimeInterval(-3600)))]
        if days > 1, let yesterday = calendar.date(byAdding: .day, value: -1, to: today) {
            result["yesterday"] = total(ClaudeUsage.total(list, from: yesterday, to: today))
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        if days > 1 {
            result["by_day"] = ClaudeUsage.byDay(list, count: days, now: now, calendar: calendar).map { day in
                total(day.total).merging(["date": formatter.string(from: day.day)]) { first, _ in first }
            }
        }
        result["by_project"] = ClaudeUsage.grouped(list, from: from) { $0.project }.prefix(15).map { group in
            total(group.total).merging(["project": group.name]) { first, _ in first }
        }
        result["by_model"] = ClaudeUsage.grouped(list, from: from) { $0.model }.map { group in
            total(group.total).merging(["model": ClaudeUsage.modelName(group.name), "id": group.name]) { first, _ in first }
        }
        // The biggest sessions, with their project and when they last did something.
        var lastActive: [String: Date] = [:]
        var projects: [String: String] = [:]
        for record in list where !record.sessionID.isEmpty {
            lastActive[record.sessionID] = max(lastActive[record.sessionID] ?? .distantPast, record.start.addingTimeInterval(ClaudeUsage.slot))
            projects[record.sessionID] = record.project
        }
        result["top_sessions"] = ClaudeUsage.grouped(list.filter { !$0.sessionID.isEmpty }, from: from) { $0.sessionID }.prefix(10).map { group in
            var entry = total(group.total)
            entry["session_id"] = group.name
            entry["project"] = projects[group.name] ?? ""
            if let last = lastActive[group.name] { entry["last_active"] = iso(min(last, now)) }
            return entry
        }
        if Set(list.map(\.folder)).count > 1 {
            result["by_account"] = ClaudeUsage.grouped(list, from: from) { $0.folder }.map { group in
                total(group.total).merging(["folder": (group.name as NSString).abbreviatingWithTildeInPath]) { first, _ in first }
            }
        }
        let unpriced = Set(list.filter { $0.total.unpriced > 0 }.map(\.model))
        if !unpriced.isEmpty { result["unpriced_models"] = unpriced.sorted() }
        return result
    }

    static func total(_ total: ClaudeUsageTotal) -> [String: Any] {
        var entry: [String: Any] = [
            "cost_usd": NSDecimalNumber(string: String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), total.cost)),
            "tokens": total.tokens.total, "input": total.tokens.input, "output": total.tokens.output,
            "cache_write": total.tokens.cacheWrite5m + total.tokens.cacheWrite1h, "cache_read": total.tokens.cacheRead,
            "replies": total.tokens.replies,
        ]
        if total.unpriced > 0 { entry["unpriced_tokens"] = total.unpriced }
        return entry
    }

    static func status(_ status: ClaudeSession.Status) -> String {
        switch status {
        case .waiting: "waiting"
        case .busy: "working"
        case .idle: "idle"
        }
    }

    static func iso(_ date: Date) -> String { date.formatted(.iso8601) }
}
