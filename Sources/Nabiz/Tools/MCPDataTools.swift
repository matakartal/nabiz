// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit

/// What Nabız's own AI chat reads of everything the user keeps in Nabız: Komuta's companies and life, notes and
/// to-dos, habits and reading, past chats, the week, the Mac's health and history, money, timers, the launcher's
/// own things, captures and settings, with one search over all of it.
///
/// Only Nabız's chat gets these (with "Let the AI read this Mac"); other AI apps never do, whatever Settings → MCP
/// says. They only read. Each answer stays under `answerBudget`: long lists are sorted most useful first and cut,
/// saying how many more there are, so the AI knows to ask more narrowly.
@MainActor
extension MCPTools {
    static var dataTools: [MCPTool] {
        [
            MCPTool(name: "nabiz_overview", title: "Everything at a glance",
                    description: """
                    Start here for "how's my day", "what needs me" or when unsure where something is. The date and time now, \
                    the day's brief (meetings, what's due, habits, reading, the Mac), everything that needs the user (late or \
                    soon company work, expiring documents, coming-up bills and dates, over-budget categories, late and today's \
                    to-dos, Mac problems), what's running (focus, timers), and every area of Nabız with how much it holds and \
                    the tool that reads it.
                    """,
                    group: .personal) { _ in overview() },
            MCPTool(name: "search_everything", title: "Search everything",
                    description: """
                    One search over everything the user keeps in Nabız, ignoring case and accents, every word must appear: \
                    companies and products (work, people, decisions, links, legal, bank and account details, the notebook, \
                    notes), notes, past AI chats (titles and messages), the calendar from a year ago to a year ahead, goals, \
                    coming-up dates, the journal, budget entries, habits, snippets, quicklinks, AI commands, schedules, the \
                    clipboard history and Settings. Each hit says where it is, the words around the match and its date, with \
                    the name or id to read it in full with the matching tool.
                    """,
                    group: .personal,
                    properties: ["query": ["type": "string", "description": "Words to find, e.g. \"acme vergi\" or \"dentist\"."],
                                 "limit": ["type": "integer", "minimum": 1, "maximum": 40, "description": "Hits per area; default 8."]],
                    required: ["query"]) { args in
                try await searchEverything(try string(args["query"], "query"), limit: int(args["limit"]) ?? 8)
            },
            MCPTool(name: "companies", title: "Companies and products",
                    description: """
                    The user's companies in Komuta. Without a name: each company with its products, open work (how many, \
                    what's next), people and what needs attention. With a company or product name (or id): everything about \
                    it — legal and tax details, bank and account details, people with phone and email, links, all its work \
                    (stage, due and done dates), decisions, its notebook (roadmap, a line a day, ideas), notes, the files in \
                    its documents folder with expiry dates, its meetings from the calendar (a month back, two ahead) and each \
                    product in full (code folders, website, repo, bundle ID, its own work, decisions, notebook and notes).
                    """,
                    group: .personal,
                    properties: ["name": ["type": "string", "description": "A company's or product's name (or part of it), or its id."]]) { args in
                try await companies(args["name"] as? String)
            },
            MCPTool(name: "todos", title: "To-dos and work",
                    description: """
                    Every to-do in the user's notes (their checklist lines) with its date and time, priority, whether it's \
                    late, today, tomorrow or later, and the note it's in; plus the open work of every company and product. \
                    Open ones by default, the most pressing first.
                    """,
                    group: .personal,
                    properties: ["show": ["type": "string", "enum": ["open", "done", "all"], "description": "Default open."],
                                 "query": ["type": "string", "description": "Only those containing these words."]]) { args in
                todos(show: args["show"] as? String ?? "open", query: args["query"] as? String ?? "")
            },
            MCPTool(name: "habits", title: "Habits",
                    description: """
                    The user's habits: name, times a day that count as done, whether today is done, the current and longest \
                    streak, days done in all, and each day done (date → times) over the last days. The habit that follows \
                    the reading plan is marked.
                    """,
                    group: .personal,
                    properties: ["days": ["type": "integer", "minimum": 1, "maximum": 400, "description": "Days back to list; default 30."]]) { args in
                habits(days: int(args["days"]) ?? 30)
            },
            MCPTool(name: "reading_plans", title: "Reading plans",
                    description: """
                    The user's reading plans for the Quran, the Tevrat and the İncil: days in the plan and done, when it \
                    started and was last read, whether today's reading is done and what it is (chapters and verses), and \
                    which books are downloaded. Also today's quote, when the panel shows one.
                    """,
                    group: .personal) { _ in readingPlans() },
            MCPTool(name: "goals", title: "Goals",
                    description: """
                    The user's goals: target, where they are now (a goal tied to a habit counts that habit's days since the \
                    goal was set), unit, progress, due date, days left, and whether the pace so far gets there in time.
                    """,
                    group: .personal) { _ in goals() },
            MCPTool(name: "coming_up", title: "Coming-up dates",
                    description: """
                    Dates the user keeps track of: subscriptions, bills, taxes, domains, birthdays and others, soonest first, \
                    with the next date, days left, how it repeats, the amount and currency, the reminder and the company it \
                    belongs to; plus what the repeating ones cost a month in all.
                    """,
                    group: .personal) { _ in comingUp() },
            MCPTool(name: "budget", title: "Budget",
                    description: """
                    The user's budget for a month: income, spending and what's left, spending by category against its limit, \
                    every entry (date, amount, income or spending, category, note), the fixed monthly costs from coming-up \
                    dates, and the months before it side by side.
                    """,
                    group: .personal,
                    properties: ["month": ["type": "string", "description": "YYYY-MM; default this month."],
                                 "months": ["type": "integer", "minimum": 1, "maximum": 24, "description": "Months to compare, this one included; default 6."]]) { args in
                try budget(month: args["month"] as? String, months: int(args["months"]) ?? 6)
            },
            MCPTool(name: "journal", title: "Journal",
                    description: """
                    The user's journal: a line a day and its mood (1 hard, 2 low, 3 okay, 4 good, 5 great), newest first, \
                    with the streak of days written and the average mood.
                    """,
                    group: .personal,
                    properties: ["from": ["type": "string", "description": "YYYY-MM-DD, inclusive."],
                                 "to": ["type": "string", "description": "YYYY-MM-DD, inclusive; default today."],
                                 "query": ["type": "string", "description": "Only days containing these words."]]) { args in
                try journal(from: args["from"] as? String, to: args["to"] as? String, query: args["query"] as? String ?? "")
            },
            MCPTool(name: "chats", title: "Past AI chats",
                    description: """
                    The user's AI chats in Nabız, newest first: id, title, which AI and model, folder, when, how many messages \
                    and the newest words. With a query, only chats whose title or messages contain it, with the words around \
                    the match. Read one with chat_read.
                    """,
                    group: .personal,
                    properties: ["query": ["type": "string"],
                                 "limit": ["type": "integer", "minimum": 1, "maximum": 100, "description": "Default 20."],
                                 "archived": ["type": "boolean", "description": "Include archived chats; default true."]]) { args in
                chats(query: args["query"] as? String ?? "", limit: int(args["limit"]) ?? 20, archived: args["archived"] as? Bool ?? true)
            },
            MCPTool(name: "chat_read", title: "Read a past chat",
                    description: "One chat's messages in order, by its id from chats. A long chat comes in parts: call again with next_from.",
                    group: .personal,
                    properties: ["id": ["type": "string"], "from": ["type": "integer", "minimum": 0, "description": "First message, from 0."]],
                    required: ["id"]) { args in
                try chatRead(args["id"], from: int(args["from"]) ?? 0)
            },
            MCPTool(name: "weekly_report", title: "Weekly report",
                    description: """
                    Komuta's report of a week, the seven days up to today (or weeks before): habits done, journal days and \
                    mood, meetings and their hours, spending and income by category against the week before, company work \
                    finished and decisions made, what's due next week, and for this week the Mac's average load and what \
                    Claude Code used.
                    """,
                    group: .personal,
                    properties: ["weeks_ago": ["type": "integer", "minimum": 0, "maximum": 52, "description": "0 is the seven days up to today."]]) { args in
                weeklyReport(weeksAgo: int(args["weeks_ago"]) ?? 0)
            },
            MCPTool(name: "mac_health", title: "The Mac's health",
                    description: """
                    What Nabız's health check says about this Mac: each problem it found and the fix it offers, the security \
                    checks (FileVault, firewall, Gatekeeper, SIP, updates), battery health and cycles, running simulators, \
                    and what developer clean-up could free when a scan ran. For live numbers use system_status.
                    """,
                    group: .personal) { _ in macHealth() },
            MCPTool(name: "mac_history", title: "The Mac over time",
                    description: "Processor, memory and graphics use and the AI limit's use over the last hour, day or week (Nabız keeps a week): average, highest, lowest and a short series.",
                    group: .personal,
                    properties: ["span": ["type": "string", "enum": ["hour", "day", "week"], "description": "Default day."]]) { args in
                macHistory(span: args["span"] as? String ?? "day")
            },
            MCPTool(name: "weather", title: "Weather",
                    description: "The weather where the user chose in Nabız: now, the next hours' rain and the coming days (high, low, rain chance, sunrise and sunset).",
                    group: .personal, openWorld: true) { _ in try await weather() },
            MCPTool(name: "portfolio", title: "Positions and price alerts",
                    description: """
                    The user's Hyperliquid account when they added its public address in Nabız (read-only): account value, \
                    margin, unrealised profit, each position with size, entry and mark price, leverage and how close it is to \
                    liquidation; their price alerts; and the markets they watch. Live prices: market_prices.
                    """,
                    group: .personal, openWorld: true) { _ in await portfolio() },
            MCPTool(name: "focus_and_timers", title: "Focus, timers and schedules",
                    description: "What's running now and planned: Pomodoro (phase, time left, today's count), focus mode and what it blocks, keep-awake, the timer, the sleep timer, and the user's scheduled actions with their next run.",
                    group: .personal) { _ in focusAndTimers() },
            MCPTool(name: "launcher_items", title: "Things made for the launcher",
                    description: "What the user set up in Nabız's launcher: snippets (keyword, name, text), quicklinks, aliases and hotkeys, scripts and Shortcuts, window layouts and their own AI commands.",
                    group: .personal) { _ in launcherItems() },
            MCPTool(name: "captures", title: "Screenshots, recordings and the shelf",
                    description: "Nabız's recent screenshots and screen recordings (date, file, length) and the files on the file shelf.",
                    group: .personal) { _ in await captures() },
            MCPTool(name: "nabiz_settings", title: "Nabız's settings",
                    description: """
                    Nabız's settings. Without a query, the ones the user changed from the defaults. With one, the settings \
                    pages where it is (to tell the user where to click) and every matching setting with its value and default.
                    """,
                    group: .personal,
                    properties: ["query": ["type": "string", "description": "A word such as pomodoro, clipboard or calendar."]]) { args in
                settings(query: args["query"] as? String ?? "")
            },
        ]
    }

    /// The words the chat shows while the AI reads with a tool ("Looking at your notes…").
    static func readingLabel(_ tool: String?) -> String {
        switch tool {
        case "companies": L("Şirketlerine bakıyor…", "Looking at your companies…")
        case "notes_search", "note_read": L("Notlarına bakıyor…", "Looking at your notes…")
        case "todos": L("Yapılacaklarına bakıyor…", "Looking at your to-dos…")
        case "calendar_events": L("Takvimine bakıyor…", "Looking at your calendar…")
        case "habits": L("Alışkanlıklarına bakıyor…", "Looking at your habits…")
        case "reading_plans": L("Okumana bakıyor…", "Looking at your reading…")
        case "goals": L("Hedeflerine bakıyor…", "Looking at your goals…")
        case "coming_up": L("Yaklaşan tarihlere bakıyor…", "Looking at what's coming up…")
        case "budget": L("Bütçene bakıyor…", "Looking at your budget…")
        case "journal": L("Günlüğüne bakıyor…", "Looking at your journal…")
        case "chats", "chat_read": L("Eski sohbetlere bakıyor…", "Looking at your past chats…")
        case "weekly_report": L("Haftana bakıyor…", "Looking at your week…")
        case "search_everything": L("Nabız'da arıyor…", "Searching Nabız…")
        case "nabiz_overview": L("Gününe bakıyor…", "Looking at your day…")
        case "weather": L("Havaya bakıyor…", "Looking at the weather…")
        case "portfolio", "market_prices", "exchange_rates": L("Piyasalara bakıyor…", "Looking at the markets…")
        case "clipboard_history": L("Panoya bakıyor…", "Looking at your clipboard…")
        case "ai_limits", "claude_usage", "claude_sessions": L("AI kullanımına bakıyor…", "Looking at your AI use…")
        case "nabiz_settings": L("Ayarlara bakıyor…", "Looking at the settings…")
        case "calculate": L("Hesaplıyor…", "Working it out…")
        default: L("Mac'ine bakıyor…", "Looking at your Mac…")
        }
    }

    // MARK: Overview

    private static func overview() -> String {
        let now = Date()
        var result: [String: Any] = ["now": local(now), "time_zone": TimeZone.current.identifier,
                                     "weekday": now.formatted(.dateTime.weekday(.wide).locale(Locale(identifier: "en_US")))]
        if let monitor = SettingsWindow.monitor {
            let facts = KomutaBrief.facts(monitor: monitor, now: now)
            if !facts.isEmpty { result["brief"] = facts }
        }
        var needs: [String: Any] = [:]
        let companies = CompanyStore.shared
        let work = companies.notices.map { notice -> [String: Any] in
            ["company": companies.company(notice.company)?.name ?? "", "title": notice.title, "due": day(notice.due), "late": notice.late,
             "kind": notice.id.hasPrefix("d:") ? "document expires" : "work"]
        }
        if !work.isEmpty { needs["companies"] = work }
        let life = LifeStore.shared.notices(now: now).map { ["title": $0.title, "detail": $0.detail, "due": day($0.due)] }
        if !life.isEmpty { needs["life"] = life }
        let due = NoteStore.shared.dueTodos(now: now).map { todo(todo: $0.todo, meta: $0.meta, now: now) }
        if !due.isEmpty { needs["todos"] = due }
        if let monitor = SettingsWindow.monitor, !monitor.advice.isEmpty {
            needs["mac"] = monitor.advice.map(advice)
        }
        result["needs_the_user"] = needs.isEmpty ? "Nothing needs the user right now." : needs
        let running = runningNow()
        if !running.isEmpty { result["running_now"] = running }
        result["areas"] = areas()
        return fit(result)
    }

    /// Each area of Nabız, how much it holds, and the tool that reads it.
    private static func areas() -> [[String: Any]] {
        let notes = NoteStore.shared.notes.filter { !$0.isEmpty }
        let todos = NoteStore.shared.todos
        let companies = CompanyStore.shared.companies
        let life = LifeStore.shared
        let habits = HabitStore.shared
        AIChatStore.shared.loadIfNeeded()
        let chats = AIChatStore.shared.conversations
        var list: [[String: Any]] = [
            ["area": "companies and products", "tool": "companies",
             "holds": "\(companies.count) companies, \(companies.reduce(0) { $0 + $1.products.count }) products"],
            ["area": "notes", "tool": "notes_search, note_read", "holds": "\(notes.count) notes"],
            ["area": "to-dos", "tool": "todos", "holds": "\(todos.filter { !$0.done }.count) open, \(todos.filter(\.done).count) done"],
            ["area": "habits", "tool": "habits", "holds": "\(habits.habits.count) habits, \(habits.doneToday()) done today"],
            ["area": "reading plans", "tool": "reading_plans", "holds": "\(ReadingStore.shared.active.count) active"],
            ["area": "goals", "tool": "goals", "holds": "\(life.goals.count) goals"],
            ["area": "coming-up dates", "tool": "coming_up", "holds": "\(life.dates.count) dates"],
            ["area": "journal", "tool": "journal", "holds": "\(life.journal.count) days, streak \(life.journalStreak())"],
            ["area": "budget", "tool": "budget", "holds": "\(life.entries.count) entries in \(life.currency)"],
            ["area": "past AI chats", "tool": "chats, chat_read",
             "holds": "\(chats.filter { !$0.archived }.count) chats, \(chats.filter(\.archived).count) archived"],
            ["area": "weekly report", "tool": "weekly_report"],
            ["area": "the Mac", "tool": "system_status, mac_health, mac_history, window_list"],
            ["area": "developer", "tool": "projects, dev_servers, dev_server_logs, port_info, docker_containers, claude_sessions"],
            ["area": "AI subscriptions", "tool": "ai_limits, claude_usage"],
            ["area": "money", "tool": "portfolio, market_prices, exchange_rates"],
            ["area": "weather", "tool": "weather"],
            ["area": "focus, timers and schedules", "tool": "focus_and_timers"],
            ["area": "launcher items (snippets, quicklinks, aliases, scripts, layouts, AI commands)", "tool": "launcher_items"],
            ["area": "screenshots, recordings, file shelf", "tool": "captures"],
            ["area": "settings", "tool": "nabiz_settings"],
            ["area": "anything, by words", "tool": "search_everything"],
        ]
        let agenda = CalendarAgenda.shared
        if Prefs.bool(Prefs.calendarEnabled), agenda.authorized {
            let today = agenda.events(days: 1).count
            list.insert(["area": "calendar", "tool": "calendar_events", "holds": "\(today) events today"], at: 2)
        } else {
            list.insert(["area": "calendar", "tool": "calendar_events", "holds": "not connected (Settings → Calendar)"], at: 2)
        }
        if Prefs.bool(Prefs.clipboardEnabled) {
            list.insert(["area": "clipboard history", "tool": "clipboard_history",
                         "holds": "\(ClipboardHistory.shared.items.count) items"], at: list.count - 2)
        }
        return list
    }

    /// Focus, timers and keep-awake that are on now.
    private static func runningNow() -> [String] {
        var list: [String] = []
        let pomodoro = Pomodoro.shared
        if pomodoro.isActive { list.append("Pomodoro \(pomodoro.phase.title)" + (pomodoro.remainingText.map { ", \($0) left" } ?? "")) }
        let focus = FocusMode.shared
        if focus.isOn { list.append("Focus mode" + (focus.remainingText.map { ", \($0) left" } ?? "")) }
        let timer = CountdownTimer.shared
        if timer.isRunning { list.append("Timer" + (timer.remainingText.map { ", \($0) left" } ?? "")) }
        let awake = KeepAwake.shared
        if awake.isOn { list.append("Keeping the Mac awake" + (awake.until.map { " until \(local($0))" } ?? "")) }
        if let at = SleepTimer.shared.at { list.append("The Mac sleeps at \(local(at))") }
        return list
    }

    private static func advice(_ item: Advice) -> [String: Any] {
        var entry: [String: Any] = ["title": item.title, "detail": item.detail,
                                    "level": item.level == .danger ? "serious" : item.level == .warning ? "warning" : "info"]
        if let fix = item.fix { entry["fix_in_nabiz"] = fix.title }
        return entry
    }

    // MARK: Search

    private static func searchEverything(_ query: String, limit: Int) async throws -> String {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let each = min(max(limit, 1), 40)
        var found: [String: [[String: Any]]] = [:]
        func add(_ area: String, _ hit: [String: Any]) { found[area, default: []].append(hit) }
        /// Every word is in the text or its context (the company's name), and at least one in the text itself.
        func hit(_ text: String, _ context: String) -> Bool {
            KomutaSearch.matches(context + " " + text, query) && query.split(separator: " ").contains { KomutaSearch.matches(text, String($0)) }
        }

        // Companies and products: every text they hold, with the company (and product) name counted as context, so
        // "acme tax" finds Acme's tax number.
        for company in CompanyStore.shared.companies {
            guard let tree = pruned(plain(company)) as? [String: Any] else { continue }
            for leaf in leaves(tree) where leaf.text.count < 20_000 {
                let context = [company.name, leaf.product ?? ""].joined(separator: " ")
                guard hit(leaf.text, context) else { continue }
                var item: [String: Any] = ["company": company.name, "field": leaf.path, "text": snippet(leaf.text, query)]
                if let product = leaf.product { item["product"] = product }
                add("companies", item)
            }
        }

        for note in NoteStore.shared.sorted where !note.isEmpty && KomutaSearch.matches(note.text, query) {
            add("notes", ["id": note.id.uuidString, "title": note.title, "text": snippet(note.text, query), "modified": local(note.modified)])
        }

        AIChatStore.shared.loadIfNeeded()
        for chat in AIChatStore.shared.conversations {
            let titled = KomutaSearch.matches(chat.title, query)
            let messages = chat.messages.filter { !$0.text.isEmpty && KomutaSearch.matches($0.text + " " + ($0.attachmentName ?? ""), query) }
            guard titled || !messages.isEmpty else { continue }
            var item: [String: Any] = ["id": chat.id.uuidString, "title": chat.title, "updated": local(chat.updated)]
            if let first = messages.first {
                item["text"] = snippet(first.text, query)
                item["said_by"] = first.role == .user ? "the user" : "the AI"
                item["matching_messages"] = messages.count
            }
            add("chats", item)
        }

        let agenda = CalendarAgenda.shared
        if Prefs.bool(Prefs.calendarEnabled), agenda.authorized, let start = Calendar.current.date(byAdding: .day, value: -366, to: Date()),
           let end = Calendar.current.date(byAdding: .day, value: 366, to: Date()) {
            let events = agenda.events(from: start, to: end)
            for event in events where KomutaSearch.matches([event.title, event.location ?? "", event.notes ?? "", event.calendar].joined(separator: " "), query) {
                var item = calendarItem(event)
                item["notes"] = event.notes.map { snippet($0, query) }
                add("calendar", item)
            }
            // Nearest first: what's coming, then the most recent past.
            found["calendar"]?.sort { abs(isoDate($0["start"]).timeIntervalSinceNow) < abs(isoDate($1["start"]).timeIntervalSinceNow) }
        }

        let life = LifeStore.shared
        for goal in life.goals where KomutaSearch.matches(goal.title + " " + goal.unit, query) {
            add("goals", ["title": goal.title, "progress_percent": Int((goal.fraction(life.value(goal)) * 100).rounded())])
        }
        for (date, next) in life.upcoming() where KomutaSearch.matches(date.title + " " + date.kind.rawValue, query) {
            add("coming_up", ["title": date.title, "kind": date.kind.rawValue, "next": day(next)])
        }
        for (key, entry) in life.journal.sorted(by: { $0.key > $1.key }) where KomutaSearch.matches(entry.text, query) {
            add("journal", ["date": key, "text": snippet(entry.text, query), "mood": entry.mood])
        }
        for entry in life.entries.sorted(by: { $0.date > $1.date }) where KomutaSearch.matches(entry.category + " " + entry.note, query) {
            add("budget", ["date": day(entry.date), "amount": decimals(entry.amount, 2), "currency": life.currency, "income": entry.income,
                           "category": entry.category, "note": entry.note])
        }
        for habit in HabitStore.shared.habits where KomutaSearch.matches(habit.title, query) {
            add("habits", ["name": habit.title, "streak": HabitDays.streak(habit)])
        }

        let launcher = LauncherStore.shared
        for snippet in launcher.snippets where KomutaSearch.matches([snippet.keyword, snippet.name, snippet.text].joined(separator: " "), query) {
            add("snippets", ["keyword": snippet.keyword, "name": snippet.name, "text": Self.snippet(snippet.text, query)])
        }
        for link in launcher.quicklinks where KomutaSearch.matches([link.keyword, link.name, link.url].joined(separator: " "), query) {
            add("quicklinks", ["keyword": link.keyword, "name": link.name, "url": link.url])
        }
        for command in AICommandStore.shared.commands where KomutaSearch.matches(command.name + " " + command.prompt, query) {
            add("ai_commands", ["name": command.name, "prompt": snippet(command.prompt, query)])
        }
        for task in Scheduler.shared.tasks where KomutaSearch.matches(task.action.title + " " + task.note, query) {
            add("schedules", ["action": task.action.title, "at": task.timeText, "note": task.note, "on": task.enabled])
        }
        if Prefs.bool(Prefs.clipboardEnabled) {
            for item in ClipboardHistory.shared.items where item.kind != .image {
                let text = clipText(item)
                guard !SecretText.looksSecret(text), KomutaSearch.matches(text, query) else { continue }
                add("clipboard", ["copied": local(item.date), "text": snippet(text, query), "app": item.app ?? ""])
            }
        }
        for setting in SettingsIndex.search(query, limit: each) {
            add("settings", ["title": setting.title, "page": setting.target.page.title])
        }

        let total = found.values.reduce(0) { $0 + $1.count }
        guard total > 0 else {
            return "Nothing in Nabız contains \"\(query)\". Try fewer or other words, or another spelling."
        }
        var results: [String: Any] = [:]
        for (area, hits) in found {
            var list: [Any] = Array(hits.prefix(each))
            if hits.count > each { list.append("… \(hits.count - each) more here; ask with a bigger limit or more words") }
            results[area] = list
        }
        return fit(["query": query, "hits": total, "results": results])
    }

    /// Every text in a company's saved data, with where it sits ("tasks.title", "people.email") and the product it
    /// belongs to. Read from the saved form, so whatever Komuta keeps about a company is found.
    nonisolated static func leaves(_ value: Any, path: String = "", product: String? = nil) -> [(path: String, text: String, product: String?)] {
        switch value {
        case let dict as [String: Any]:
            let product = path == "products" ? (dict["name"] as? String) ?? product : product
            return dict.sorted { $0.key < $1.key }.flatMap { key, item in
                leaves(item, path: path.isEmpty ? key : path + "." + key, product: product)
            }
        case let list as [Any]:
            return list.flatMap { leaves($0, path: path, product: product) }
        case let text as String:
            return [(path, text, product)]
        default:
            return []
        }
    }

    // MARK: Companies

    private static func companies(_ name: String?) async throws -> String {
        let store = CompanyStore.shared
        guard !store.companies.isEmpty else { return "The user hasn't added any companies to Komuta yet." }
        let name = (name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return fit(["companies": store.companies.map(companySummary)]) }
        if let company = best(store.companies, name, id: { $0.id }, title: { $0.name }) {
            return fit(await companyDetail(company))
        }
        let products = store.companies.flatMap { company in company.products.map { (company: company, product: $0) } }
        if let match = best(products, name, id: { $0.product.id }, title: { $0.product.name }) {
            return fit(productDetail(match.product, of: match.company))
        }
        throw MCPToolError("No company or product called \(name). The companies: "
                           + store.companies.map { "\($0.name) (\($0.products.map(\.name).joined(separator: ", ")))" }.joined(separator: "; "))
    }

    /// The item with this id, the same name, or the name that matches best.
    private static func best<T>(_ items: [T], _ name: String, id: (T) -> UUID, title: (T) -> String) -> T? {
        if let uuid = UUID(uuidString: name), let item = items.first(where: { id($0) == uuid }) { return item }
        if let item = items.first(where: { Fuzzy.fold(title($0)) == Fuzzy.fold(name) }) { return item }
        return items.compactMap { item in Fuzzy.score(name, title(item)).map { ($0, item) } }.filter { $0.0 >= 600 }.max { $0.0 < $1.0 }?.1
    }

    /// A line about a company for the list: its products, open work, people and what needs attention.
    private static func companySummary(_ company: Company) -> [String: Any] {
        let tree = plain(company) as? [String: Any] ?? [:]
        let work = openWork(tree, company: company.name)
        var item: [String: Any] = ["name": company.name, "id": company.id.uuidString, "open_work": work.count,
                                   "people": company.people.map(\.name), "decisions": company.decisions.count]
        if !company.details.legalName.isEmpty { item["legal_name"] = company.details.legalName }
        let products = (tree["products"] as? [[String: Any]]) ?? []
        item["products"] = products.map { product -> [String: Any] in
            var entry: [String: Any] = ["name": product["name"] as? String ?? ""]
            for key in ["website", "repo", "bundleID"] { if let value = product[key] as? String, !value.isEmpty { entry[key] = value } }
            return entry
        }
        if let next = work.first(where: { $0["due"] != nil }) { item["next_due"] = next }
        let notices = company.notices()
        if !notices.isEmpty { item["needs_attention"] = notices.map { ["title": $0.title, "due": day($0.due), "late": $0.late] } }
        return item
    }

    /// Everything about one company, from its saved form (so nothing it keeps is left out), with its documents
    /// folder's files and its meetings from the calendar.
    private static func companyDetail(_ company: Company) async -> [String: Any] {
        var tree = pruned(plain(company)) as? [String: Any] ?? [:]
        tree = ordered(tree)
        if let folder = tree.removeValue(forKey: "documents") { tree["documents_folder"] = folder }
        if let expiries = tree.removeValue(forKey: "expiries") { tree["document_expiry_dates"] = expiries }
        if let word = tree.removeValue(forKey: "meetingWord") { tree["meeting_word_in_calendar_titles"] = word }
        if let folder = company.documents, !folder.isEmpty {
            let files = await Task.detached(priority: .userInitiated) { CompanyDocument.list(folder, limit: 150) }.value
            tree["documents_in_folder"] = files.map { file -> [String: Any] in
                var entry: [String: Any] = ["name": file.name, "folder": file.isFolder]
                if let modified = file.modified { entry["modified"] = day(modified) }
                if let expires = company.expiries[file.name] { entry["expires"] = day(expires) }
                return entry
            }
        }
        let meetings = companyMeetings(company)
        if !meetings.isEmpty { tree["meetings"] = meetings }
        let notices = company.notices()
        if !notices.isEmpty { tree["needs_attention"] = notices.map { ["title": $0.title, "due": day($0.due), "late": $0.late] } }
        return tree
    }

    private static func productDetail(_ product: CompanyProduct, of company: Company) -> [String: Any] {
        var tree = ordered(pruned(plain(product)) as? [String: Any] ?? [:])
        tree["company"] = company.name
        return tree
    }

    /// The calendar's events with the company's name (or chosen word) in their title, a month back to two ahead.
    private static func companyMeetings(_ company: Company) -> [[String: Any]] {
        let agenda = CalendarAgenda.shared
        let key = company.meetingKey
        guard Prefs.bool(Prefs.calendarEnabled), agenda.authorized, !key.isEmpty,
              let start = Calendar.current.date(byAdding: .day, value: -31, to: Date()),
              let end = Calendar.current.date(byAdding: .day, value: 62, to: Date()) else { return [] }
        return agenda.events(from: start, to: end).filter { $0.title.localizedStandardContains(key) }.map(calendarItem)
    }

    /// The open work in a company's saved form, its products' too, those with a date first.
    nonisolated static func openWork(_ tree: [String: Any], company: String) -> [[String: Any]] {
        var list: [[String: Any]] = []
        func collect(_ tasks: Any?, product: String?) {
            for task in (tasks as? [[String: Any]]) ?? [] where task["done"] == nil {
                var item: [String: Any] = ["title": task["title"] as? String ?? "", "company": company]
                if let due = task["due"] { item["due"] = due }
                if let stage = task["stage"] { item["stage"] = stage }
                if let product { item["product"] = product }
                list.append(item)
            }
        }
        collect(tree["tasks"], product: nil)
        for product in (tree["products"] as? [[String: Any]]) ?? [] { collect(product["tasks"], product: product["name"] as? String) }
        return list.sorted { a, b in
            switch (a["due"] as? String, b["due"] as? String) {
            case let (x?, y?): x < y
            case (_?, nil): true
            default: false
            }
        }
    }

    /// Lists in a company's saved form, most useful first: open work by date then finished work newest first, and
    /// the newest decisions, notebook days and ideas.
    nonisolated static func ordered(_ value: [String: Any]) -> [String: Any] {
        var tree = value
        for (key, item) in value {
            if let dict = item as? [String: Any] {
                tree[key] = ordered(dict)
            } else if let list = item as? [[String: Any]] {
                let children = list.map(ordered)
                switch key {
                case "tasks":
                    tree[key] = children.sorted { a, b in
                        let (doneA, doneB) = (a["done"] as? String, b["done"] as? String)
                        if (doneA == nil) != (doneB == nil) { return doneA == nil }
                        if let doneA, let doneB { return doneA > doneB }
                        switch (a["due"] as? String, b["due"] as? String) {
                        case let (x?, y?): return x < y
                        case (_?, nil): return true
                        default: return false
                        }
                    }
                case "decisions", "days", "ideas":
                    tree[key] = children.sorted { ($0["date"] as? String ?? "") > ($1["date"] as? String ?? "") }
                default:
                    tree[key] = children
                }
            }
        }
        return tree
    }

    // MARK: To-dos

    private static func todos(show: String, query: String) -> String {
        let now = Date()
        let query = query.trimmingCharacters(in: .whitespaces)
        let wanted = NoteStore.shared.todos.filter { todo in
            (show == "all" || (show == "done") == todo.done) && (query.isEmpty || KomutaSearch.matches(todo.body + " " + todo.noteTitle, query))
        }
        let sorted = wanted.map { ($0, $0.meta) }.sorted { a, b in
            if a.0.done != b.0.done { return !a.0.done }
            switch (a.1.due, b.1.due) {
            case let (x?, y?): return x == y ? a.1.priority > b.1.priority : x < y
            case (_?, nil): return true
            case (nil, _?): return false
            default: return a.1.priority > b.1.priority
            }
        }
        var result: [String: Any] = ["todos": sorted.map { todo(todo: $0.0, meta: $0.1, now: now) }]
        if sorted.isEmpty { result["todos"] = "No \(show == "all" ? "" : show + " ")to-dos\(query.isEmpty ? "" : " with \"\(query)\"")." }
        if show != "done" {
            let work = CompanyStore.shared.companies.flatMap { company in
                openWork(plain(company) as? [String: Any] ?? [:], company: company.name)
            }.filter { query.isEmpty || KomutaSearch.matches([$0["title"], $0["company"], $0["product"]].compactMap { $0 as? String }.joined(separator: " "), query) }
            if !work.isEmpty { result["company_work_open"] = work }
        }
        return fit(result)
    }

    private static func todo(todo: NoteTodo, meta: TodoMeta, now: Date) -> [String: Any] {
        var item: [String: Any] = ["title": meta.title, "done": todo.done, "note": todo.noteTitle, "note_id": todo.note.uuidString]
        if let due = meta.due {
            item["due"] = meta.timed ? local(due) : day(due)
            if !todo.done {
                let calendar = Calendar.current
                item["when"] = TodoDates.overdue(meta, now: now) && !TodoDates.isToday(meta, now: now) ? "late"
                    : calendar.isDate(due, inSameDayAs: now) ? "today"
                    : calendar.isDateInTomorrow(due) ? "tomorrow" : "later"
            }
        }
        if meta.priority != .none { item["priority"] = meta.priority == .high ? "high" : "medium" }
        return item
    }

    // MARK: Life

    private static func habits(days: Int) -> String {
        let store = HabitStore.shared
        guard !store.habits.isEmpty else { return "The user has no habits in Nabız yet." }
        let calendar = Calendar.current
        let start = calendar.date(byAdding: .day, value: -(min(max(days, 1), 400) - 1), to: calendar.startOfDay(for: Date())) ?? Date()
        let since = HabitDays.key(start)
        let today = Date()
        return fit(["today": day(today), "habits": store.habits.map { habit -> [String: Any] in
            var item: [String: Any] = [
                "name": habit.title, "times_a_day": max(habit.goal, 1), "done_today": habit.done(on: today), "today_count": habit.count(on: today),
                "streak": HabitDays.streak(habit), "longest_streak": HabitDays.longest(habit), "days_done_in_all": HabitDays.total(habit),
                "since": day(habit.created),
            ]
            if habit.kind == .reading { item["follows_reading_plan"] = true }
            let recent = habit.days.filter { $0.key >= since && $0.value > 0 }.sorted { $0.key > $1.key }
            item["days"] = recent.map { "\($0.key): \($0.value)" }
            item["days_done_in_period"] = recent.filter { $0.value >= max(habit.goal, 1) }.count
            return item
        }])
    }

    private static func readingPlans() -> String {
        let store = ReadingStore.shared
        var result: [String: Any] = ["plans": store.plans.map { plan -> [String: Any] in
            var item: [String: Any] = ["book": plan.book?.title ?? plan.family, "days": plan.days, "days_done": plan.done,
                                       "finished": plan.finished, "started": day(plan.started), "read_today": plan.readToday]
            if let last = plan.lastRead { item["last_read"] = local(last) }
            if let book = plan.book, !plan.finished {
                let label = store.label(book)
                if !label.isEmpty { item["todays_reading"] = label }
                item["progress"] = store.progress(book)
            }
            return item
        }]
        if store.plans.isEmpty { result["plans"] = "No reading plan yet." }
        result["downloaded_books"] = BookID.allCases.filter { BookStore.shared.isInstalled($0) }.map(\.title)
        if Prefs.bool(Prefs.showQuote), let quote = DailyQuote.today(Prefs.string(Prefs.quoteSources)) {
            result["quote_of_the_day"] = ["text": quote.text, "who": quote.who]
        }
        return fit(result)
    }

    private static func goals() -> String {
        let life = LifeStore.shared
        guard !life.goals.isEmpty else { return "The user has no goals in Komuta yet." }
        let now = Date()
        return fit(["goals": life.goals.map { goal -> [String: Any] in
            let value = life.value(goal)
            let fraction = goal.fraction(value)
            var item: [String: Any] = ["title": goal.title, "target": decimals(goal.target, 2), "now": decimals(value, 2), "progress_percent": Int((fraction * 100).rounded()),
                                       "set_on": day(goal.created)]
            if !goal.unit.isEmpty { item["unit"] = goal.unit }
            if let id = goal.habit, let habit = HabitStore.shared.habits.first(where: { $0.id == id }) { item["counts_days_of_habit"] = habit.title }
            if let due = goal.due {
                item["due"] = day(due)
                item["days_left"] = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: now), to: Calendar.current.startOfDay(for: due)).day ?? 0
                if fraction >= 1 {
                    item["pace"] = "reached"
                } else if value > 0 {
                    // The same reckoning as the goals page: at the pace so far, when does it get there?
                    let perDay = value / max(now.timeIntervalSince(goal.created) / 86_400, 1)
                    if let finish = Calendar.current.date(byAdding: .day, value: Int(((goal.target - value) / perDay).rounded(.up)), to: now) {
                        item["at_this_pace_done"] = day(finish)
                        item["pace"] = finish <= due ? "on track" : "behind"
                    }
                } else {
                    item["pace"] = "not started"
                }
            }
            return item
        }])
    }

    private static func comingUp() -> String {
        let life = LifeStore.shared
        guard !life.dates.isEmpty else { return "The user has no coming-up dates in Komuta yet." }
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        return fit(["currency": life.currency, "fixed_costs_a_month": decimals(life.fixedMonthly, 2),
                    "dates": life.upcoming().map { date, next -> [String: Any] in
            var item: [String: Any] = ["title": date.title, "kind": date.kind.rawValue, "next": day(next), "repeats": date.repeats.rawValue,
                                       "days_left": calendar.dateComponents([.day], from: today, to: calendar.startOfDay(for: next)).day ?? 0,
                                       "remind_days_before": date.remindDays]
            if let amount = date.amount { item["amount"] = decimals(amount, 2) }
            if let id = date.company, let company = CompanyStore.shared.company(id) { item["company"] = company.name }
            return item
        }])
    }

    private static func budget(month text: String?, months: Int) throws -> String {
        let life = LifeStore.shared
        let calendar = Calendar.current
        var month = Date()
        if let text, !text.isEmpty {
            guard let parsed = monthDate(text) else { throw MCPToolError("month must look like 2026-11") }
            month = parsed
        }
        let entries = life.entries(in: month)
        let income = entries.filter(\.income).reduce(0) { $0 + $1.amount }
        let spent = entries.filter { !$0.income }.reduce(0) { $0 + $1.amount }
        let used = Set(entries.filter { !$0.income }.map(\.category))
        let categories = life.categories.map(\.name) + used.filter { name in !life.categories.contains { $0.name == name } }.sorted()
        var result: [String: Any] = [
            "month": monthKey(month), "currency": life.currency, "income": decimals(income, 2), "spent": decimals(spent, 2), "left": decimals(income - spent, 2),
            "fixed_costs_a_month": decimals(life.fixedMonthly, 2),
            "by_category": categories.map { name -> [String: Any] in
                var item: [String: Any] = ["category": name, "spent": decimals(life.spent(name, in: month), 2)]
                if let limit = life.categories.first(where: { $0.name == name })?.limit { item["limit"] = decimals(limit, 2) }
                return item
            },
            "entries": entries.map { entry -> [String: Any] in
                var item: [String: Any] = ["date": day(entry.date), "amount": decimals(entry.amount, 2), "type": entry.income ? "income" : "spending", "category": entry.category]
                if !entry.note.isEmpty { item["note"] = entry.note }
                return item
            },
        ]
        if entries.isEmpty { result["entries"] = "Nothing written down for this month." }
        let count = min(max(months, 1), 24)
        result["months"] = (0..<count).compactMap { calendar.date(byAdding: .month, value: -$0, to: month) }.map { date -> [String: Any] in
            let list = life.entries(in: date)
            return ["month": monthKey(date), "income": decimals(list.filter(\.income).reduce(0) { $0 + $1.amount }, 2),
                    "spent": decimals(list.filter { !$0.income }.reduce(0) { $0 + $1.amount }, 2)]
        }
        return fit(result)
    }

    private static func journal(from: String?, to: String?, query: String) throws -> String {
        let life = LifeStore.shared
        guard !life.journal.isEmpty else { return "The user hasn't written in the journal yet." }
        for (name, value) in [("from", from), ("to", to)] {
            if let value, !value.isEmpty, dayDate(value) == nil { throw MCPToolError("\(name) must look like 2026-11-29") }
        }
        let query = query.trimmingCharacters(in: .whitespaces)
        let days = life.journal.filter { key, entry in
            (from.map { $0.isEmpty || key >= $0 } ?? true) && (to.map { $0.isEmpty || key <= $0 } ?? true)
                && (query.isEmpty || KomutaSearch.matches(entry.text, query))
        }.sorted { $0.key > $1.key }
        let moods = days.map(\.value.mood).filter { $0 > 0 }
        var result: [String: Any] = ["streak": life.journalStreak(), "days_written_in_all": life.journal.count, "days": days.map { key, entry -> [String: Any] in
            var item: [String: Any] = ["date": key, "text": entry.text]
            if entry.mood > 0 { item["mood"] = entry.mood }
            return item
        }]
        if !moods.isEmpty { result["average_mood"] = decimals(Double(moods.reduce(0, +)) / Double(moods.count), 1) }
        if days.isEmpty { result["days"] = "No journal days match." }
        return fit(result)
    }

    // MARK: Chats

    private static func chats(query: String, limit: Int, archived: Bool) -> String {
        guard Prefs.bool(Prefs.aiHistory) else { return "Nabız doesn't keep chats: Keep chats is off in Settings → AI → Chat." }
        let store = AIChatStore.shared
        store.loadIfNeeded()
        let query = query.trimmingCharacters(in: .whitespaces)
        let list = store.conversations.filter { archived || !$0.archived }.compactMap { chat -> [String: Any]? in
            var item: [String: Any] = ["id": chat.id.uuidString, "title": chat.title, "ai": chat.engine.shortName, "created": local(chat.created),
                                       "updated": local(chat.updated), "messages": chat.messages.count]
            if !chat.model.isEmpty { item["model"] = chat.model }
            if chat.pinned { item["pinned"] = true }
            if chat.archived { item["archived"] = true }
            if let id = chat.folder, let folder = store.folders.first(where: { $0.id == id }) { item["folder"] = folder.name }
            if query.isEmpty {
                item["newest_words"] = chat.preview
                return item
            }
            let matches = chat.messages.filter { KomutaSearch.matches($0.text, query) }
            guard KomutaSearch.matches(chat.title, query) || !matches.isEmpty else { return nil }
            if let first = matches.first { item["match"] = snippet(first.text, query) }
            return item
        }
        guard !list.isEmpty else { return query.isEmpty ? "No chats yet." : "No chat contains \"\(query)\"." }
        var shown: [Any] = Array(list.prefix(min(max(limit, 1), 100)))
        if list.count > shown.count { shown.append("… \(list.count - shown.count) more; ask with a bigger limit or a query") }
        return fit(["chats": shown])
    }

    private static func chatRead(_ value: Any?, from: Int) throws -> String {
        let text = try string(value, "id")
        AIChatStore.shared.loadIfNeeded()
        guard let id = UUID(uuidString: text), let chat = AIChatStore.shared.conversation(id) else {
            throw MCPToolError("No chat with id \(text). Call chats for ids.")
        }
        var result: [String: Any] = ["id": chat.id.uuidString, "title": chat.title, "messages_in_all": chat.messages.count]
        if from == 0, let summary = chat.summary { result["summary_of_the_start"] = summary }
        var messages: [[String: Any]] = []
        var used = 0
        var next: Int?
        for (index, message) in chat.messages.enumerated() where index >= from {
            var item: [String: Any] = ["n": index, "from": message.role == .user ? "user" : "ai", "date": local(message.date),
                                       "text": message.text.isEmpty ? (message.error.map { "(failed: \($0))" } ?? "") : message.text]
            if message.role == .assistant, let model = message.model { item["model"] = model }
            if let name = message.attachmentName ?? message.attachment.map({ String($0.prefix(60)) }) { item["attached"] = name }
            if let images = message.images, !images.isEmpty { item["images"] = images.count }
            let itemSize = size(item)
            // One message alone may fill a part; it's cut there rather than never shown.
            if used + itemSize > answerBudget * 8 / 10, !messages.isEmpty {
                next = index
                break
            }
            messages.append(item)
            used += itemSize
        }
        result["messages"] = messages
        if let next { result["next_from"] = next }
        return fit(result)
    }

    // MARK: The week

    private static func weeklyReport(weeksAgo: Int) -> String {
        let calendar = Calendar.current
        let weeksAgo = min(max(weeksAgo, 0), 52)
        let last = calendar.date(byAdding: .day, value: -7 * weeksAgo, to: calendar.startOfDay(for: Date())) ?? Date()
        let days = (0..<7).reversed().compactMap { calendar.date(byAdding: .day, value: -$0, to: last) }
        let week = WeekSummary(days: days, calendar: calendar)
        let names = CompanyStore.shared
        var result: [String: Any] = [
            "from": day(days.first ?? last), "to": day(last),
            "habits": ["done": week.habitDone, "possible": week.habitPossible],
            "meetings": week.meetings.map(calendarItem), "hours_in_meetings": decimals(week.meetingTime / 3600, 1),
            "spent": decimals(week.spent, 2), "income": decimals(week.income, 2), "currency": LifeStore.shared.currency,
            "spending_by_category": week.byCategory.map { ["category": $0.name, "amount": decimals($0.amount, 2)] },
            "journal_days": week.journalDays,
            "company_work_done": week.tasksDone.map { ["title": $0.title, "company": $0.company] },
            "decisions": week.decisions.map { ["title": $0.title, "company": $0.company] },
            "due_next_week": week.nextWeek.map { ["title": $0.title, "company": names.company($0.company)?.name ?? "", "due": day($0.due), "late": $0.late] },
        ]
        if let busiest = week.busiestDay { result["busiest_day"] = day(busiest) }
        if let change = week.spentChange { result["spending_against_the_week_before"] = change }
        if let mood = week.averageMood { result["average_mood"] = decimals(mood, 1) }
        result["each_day"] = days.map { date -> [String: Any] in
            var item: [String: Any] = ["date": day(date), "habits_done": HabitStore.shared.habits.filter { $0.done(on: date) }.map(\.title)]
            if let entry = LifeStore.shared.journal[HabitDays.key(date)] {
                item["journal"] = entry.text
                if entry.mood > 0 { item["mood"] = entry.mood }
            }
            return item
        }
        if weeksAgo == 0 {
            var mac: [String: Any] = [:]
            for series in [UsageHistory.Series.cpu, .memory] {
                let points = UsageHistory.shared.points(series, span: 7 * 86_400, buckets: 168)
                if !points.isEmpty { mac["\(series.rawValue)_average_percent"] = decimals(points.reduce(0) { $0 + $1.value } / Double(points.count), 1) }
            }
            if ClaudeUsageStore.isOn { mac["claude_code_usd_at_api_prices"] = decimals(ClaudeUsageStore.shared.week.cost, 2) }
            if !mac.isEmpty { result["mac"] = mac }
        }
        return fit(result)
    }

    // MARK: The Mac

    private static func macHealth() -> String {
        guard let monitor = SettingsWindow.monitor else { return "Nabız is still starting; try again in a moment." }
        var result: [String: Any] = ["problems": monitor.advice.isEmpty ? "None: everything looks fine." as Any : monitor.advice.map(advice)]
        if !monitor.security.isEmpty {
            result["security"] = monitor.security.map { ["check": $0.title, "on": $0.on] }
        }
        if let battery = monitor.batteryHealth {
            var item: [String: Any] = [:]
            if let health = battery.health { item["health_percent"] = Int((health * 100).rounded()) }
            if let cycles = battery.cycles { item["cycles"] = cycles }
            if let watts = battery.adapterWatts { item["charger_watts"] = watts }
            if !item.isEmpty { result["battery"] = item }
        }
        if !monitor.simulators.isEmpty { result["simulators_running"] = monitor.simulators.map { "\($0.name) (\($0.runtime))" } }
        let cleanup = DevCleanupStore.shared
        if cleanup.scannedAt != nil, !cleanup.items.isEmpty {
            result["developer_cleanup"] = ["could_free_gb": decimals(Double(cleanup.total) / 1_073_741_824, 1),
                                           "safe_to_free_gb": decimals(Double(cleanup.safeTotal) / 1_073_741_824, 1),
                                           "items": cleanup.items.map { ["what": $0.title, "gb": decimals(Double($0.size) / 1_073_741_824, 2), "safe": $0.isSafe] }]
        }
        return fit(result)
    }

    private static func macHistory(span: String) -> String {
        let (seconds, buckets): (TimeInterval, Int) = switch span {
        case "hour": (3600, 30)
        case "week": (7 * 86_400, 56)
        default: (86_400, 48)
        }
        var result: [String: Any] = ["span": span, "values": "percent, 0 to 100"]
        for series in UsageHistory.Series.allCases {
            let points = UsageHistory.shared.points(series, span: seconds, buckets: buckets)
            guard !points.isEmpty else { continue }
            let values = points.map(\.value)
            result[series == .ai ? "ai_limit" : series.rawValue] = [
                "average": decimals(values.reduce(0, +) / Double(values.count), 1), "highest": decimals(values.max() ?? 0, 1),
                "lowest": decimals(values.min() ?? 0, 1),
                "series": points.map { "\(local($0.date)) \(Int($0.value.rounded()))" },
            ]
        }
        if result.count == 2 { return "Nabız has no history yet; it keeps a minute-by-minute week while it runs." }
        return fit(result)
    }

    private static func weather() async throws -> String {
        let store = WeatherStore.shared
        guard WeatherStore.place != nil else { throw MCPToolError("No place is set for the weather. The user can choose one in Nabız → Settings → Weather.") }
        if store.report.map({ $0.isOld(now: Date()) }) ?? true {
            store.refreshIfNeeded()
            let before = store.report?.fetched
            for _ in 0..<12 where store.report?.fetched == before { try? await Task.sleep(for: .milliseconds(250)) }
        }
        guard let report = store.report else { throw MCPToolError("The weather hasn't loaded yet; try again in a moment.") }
        let unit = report.fahrenheit ? "°F" : "°C"
        var now: [String: Any] = ["temperature": decimals(report.temperature, 1), "feels_like": decimals(report.feelsLike, 1), "sky": WeatherCode.title(report.code)]
        if let humidity = report.humidity { now["humidity_percent"] = humidity }
        if let wind = report.wind { now["wind_kmh"] = decimals(wind, 0) }
        return fit([
            "place": [report.place.name, report.place.detail].filter { !$0.isEmpty }.joined(separator: ", "), "unit": unit,
            "as_of": local(report.fetched), "now": now,
            "hours": report.hours.filter { $0.date > Date() }.prefix(24).map { ["at": local($0.date), "rain_percent": $0.rain, "sky": WeatherCode.title($0.code)] },
            "days": report.days.map { item -> [String: Any] in
                var entry: [String: Any] = ["date": day(item.date), "high": decimals(item.high, 0), "low": decimals(item.low, 0), "sky": WeatherCode.title(item.code)]
                if let rain = item.rain { entry["rain_percent"] = rain }
                if let rise = item.sunrise { entry["sunrise"] = local(rise) }
                if let set = item.sunset { entry["sunset"] = local(set) }
                return entry
            },
        ])
    }

    private static func portfolio() async -> String {
        var result: [String: Any] = [:]
        let positions = PositionStore.shared
        if positions.address != nil {
            positions.refresh(maxAge: 30)
            for _ in 0..<12 where positions.account == nil && !positions.failed { try? await Task.sleep(for: .milliseconds(250)) }
            if let account = positions.account {
                var item: [String: Any] = ["account_value_usd": decimals(account.accountValue, 2), "margin_used_usd": decimals(account.marginUsed, 2),
                                           "withdrawable_usd": decimals(account.withdrawable, 2), "unrealized_pnl_usd": decimals(account.unrealizedPnl, 2),
                                           "near_liquidation": account.nearLiquidation]
                if let ratio = account.marginRatio { item["margin_ratio_percent"] = decimals(ratio * 100, 1) }
                item["positions"] = account.positions.map { position -> [String: Any] in
                    var entry: [String: Any] = ["market": position.name, "side": position.isLong ? "long" : "short", "size": decimals(position.size, 6),
                                                "value_usd": decimals(position.positionValue, 2), "unrealized_pnl_usd": decimals(position.unrealizedPnl, 2),
                                                "return_on_equity_percent": decimals(position.returnOnEquity * 100, 1), "leverage": decimals(position.leverage, 1),
                                                "margin": position.isolated ? "isolated" : "cross", "funding_since_open_usd": decimals(position.fundingSinceOpen, 2)]
                    if let price = position.entryPrice { entry["entry_price"] = decimals(price, 6) }
                    if let mark = position.markPrice {
                        entry["mark_price"] = decimals(mark, 6)
                        if let distance = position.liquidationDistance(mark: mark) { entry["liquidation_distance_percent"] = decimals(distance * 100, 1) }
                    }
                    if let liquidation = position.liquidationPrice { entry["liquidation_price"] = decimals(liquidation, 6) }
                    return entry
                }
                result["hyperliquid"] = item
            } else {
                result["hyperliquid"] = positions.failed ? "Couldn't reach Hyperliquid just now." : "Still loading."
            }
        } else {
            result["hyperliquid"] = "No address added (Settings → Markets)."
        }
        let alerts = PriceAlerts.shared.alerts
        if !alerts.isEmpty {
            result["price_alerts"] = alerts.map { alert -> [String: Any] in
                var item: [String: Any] = ["market": alert.market, "when": alert.above ? "above" : "below", "price": decimals(alert.price, 6), "armed": alert.armed]
                if alert.repeats == true { item["repeats"] = true }
                if let fired = alert.firedAt { item["last_fired"] = local(fired) }
                return item
            }
        }
        let watched = MarketStore.shared.watchedIDs
        if !watched.isEmpty { result["watched_markets"] = watched }
        let currencies = Prefs.string(Prefs.watchedCurrencies)
        if !currencies.isEmpty { result["watched_currencies"] = currencies; result["main_currency"] = Prefs.string(Prefs.baseCurrency) }
        return fit(result)
    }

    private static func focusAndTimers() -> String {
        let pomodoro = Pomodoro.shared
        var result: [String: Any] = [:]
        var pomo: [String: Any] = ["running": pomodoro.isActive, "today_sessions": pomodoro.today.count, "today_minutes": pomodoro.today.minutes,
                                   "work_minutes": pomodoro.minutes(.work)]
        if pomodoro.isActive {
            pomo["phase"] = pomodoro.phase.title
            if let left = pomodoro.remainingText { pomo["left"] = left }
        }
        result["pomodoro"] = pomo
        let focus = FocusMode.shared
        var focusItem: [String: Any] = ["on": focus.isOn]
        if focus.isOn, let left = focus.remainingText { focusItem["left"] = left }
        let apps = focus.blocked.sorted().map { id in
            NSWorkspace.shared.urlForApplication(withBundleIdentifier: id).map { $0.deletingPathExtension().lastPathComponent } ?? id
        }
        if !apps.isEmpty { focusItem["blocks_apps"] = apps }
        if Prefs.bool(Prefs.focusBlockSites), !SiteBlocker.shared.sites.isEmpty { focusItem["blocks_sites"] = SiteBlocker.shared.sites }
        result["focus_mode"] = focusItem
        let awake = KeepAwake.shared
        result["keep_awake"] = awake.isOn ? (awake.until.map { "on until \(local($0))" } ?? "on") : "off"
        let timer = CountdownTimer.shared
        result["timer"] = timer.isRunning ? (timer.remainingText.map { "\($0) left" } ?? "running") : "off"
        if let at = SleepTimer.shared.at { result["sleep_timer"] = "the Mac sleeps at \(local(at))" }
        let tasks = Scheduler.shared.tasks
        if !tasks.isEmpty {
            let names = [1: "Sun", 2: "Mon", 3: "Tue", 4: "Wed", 5: "Thu", 6: "Fri", 7: "Sat"]
            result["schedules"] = tasks.map { task -> [String: Any] in
                var item: [String: Any] = ["action": task.action.title, "at": task.timeText, "on": task.enabled,
                                           "days": task.weekdays.count == 7 || task.weekdays.isEmpty ? "every day" : task.weekdays.sorted().compactMap { names[$0] }.joined(separator: ", ")]
                if !task.note.isEmpty { item["note"] = task.note }
                if task.enabled, let next = task.next() { item["next"] = local(next) }
                if let last = task.lastRun { item["last_ran"] = local(last) }
                return item
            }
        }
        return fit(result)
    }

    private static func launcherItems() -> String {
        let launcher = LauncherStore.shared
        var result: [String: Any] = [:]
        if !launcher.snippets.isEmpty { result["snippets"] = launcher.snippets.map { ["keyword": $0.keyword, "name": $0.name, "text": $0.text] } }
        if !launcher.quicklinks.isEmpty { result["quicklinks"] = launcher.quicklinks.map { ["keyword": $0.keyword, "name": $0.name, "url": $0.url] } }
        let bindings = ItemBindings.shared.all.filter { !$0.isEmpty }
        if !bindings.isEmpty {
            result["aliases_and_hotkeys"] = bindings.map { binding -> [String: Any] in
                var item: [String: Any] = ["item": binding.title]
                if let alias = binding.alias, !alias.isEmpty { item["alias"] = alias }
                if let combo = binding.combo { item["hotkey"] = combo.label }
                return item
            }
        }
        let extensions = Extensions.shared
        if !extensions.scripts.isEmpty { result["scripts"] = extensions.scripts.map(\.title) }
        if !extensions.shortcuts.isEmpty { result["shortcuts"] = extensions.shortcuts }
        let layouts = WindowLayouts.shared.layouts
        if !layouts.isEmpty {
            result["window_layouts"] = layouts.map { layout -> [String: Any] in
                var item: [String: Any] = ["name": layout.name, "x": layout.x, "y": layout.y, "width": layout.width, "height": layout.height]
                if let app = layout.app { item["app"] = app }
                return item
            }
        }
        let commands = AICommandStore.shared.commands
        if !commands.isEmpty { result["ai_commands"] = commands.map { ["name": $0.name, "prompt": $0.prompt] } }
        return result.isEmpty ? "The user hasn't made any snippets, quicklinks, aliases, scripts, layouts or AI commands yet." : fit(result)
    }

    private static func captures() async -> String {
        let shots = ShotHistory.shared
        if !shots.loaded {
            shots.load()
            for _ in 0..<12 where !shots.loaded { try? await Task.sleep(for: .milliseconds(150)) }
        }
        var result: [String: Any] = [:]
        if !shots.entries.isEmpty {
            result["screenshots"] = shots.entries.prefix(60).map { ["taken": local($0.date), "file": $0.url.lastPathComponent] }
        }
        let recordings = RecStore.all()
        if !recordings.isEmpty {
            result["recordings"] = recordings.prefix(40).map { ["id": $0.id.uuidString, "made": local($0.created), "seconds": Int($0.duration.rounded())] }
        }
        let shelf = FileShelf.shared.files
        if !shelf.isEmpty { result["file_shelf"] = shelf.map(\.path) }
        return result.isEmpty ? "No screenshots, recordings or shelf files yet." : fit(result)
    }

    // MARK: Settings

    private static func settings(query: String) -> String {
        let query = query.trimmingCharacters(in: .whitespaces)
        let defaults = UserDefaults.standard
        let registered = defaults.volatileDomain(forName: UserDefaults.registrationDomain)
        var values: [[String: Any]] = []
        for key in registered.keys.sorted() where readable(key) {
            guard let value = defaults.object(forKey: key), let shown = settingValue(value) else { continue }
            let standard = registered[key].flatMap(settingValue)
            let changed = standard.map { "\($0)" != "\(shown)" } ?? true
            if query.isEmpty ? !changed : !KomutaSearch.matches(key, query) { continue }
            var item: [String: Any] = ["key": key, "value": shown]
            if changed, let standard { item["default"] = standard }
            values.append(item)
        }
        var result: [String: Any] = [query.isEmpty ? "changed_from_defaults" : "settings": values]
        if !query.isEmpty {
            result["where_in_settings"] = SettingsIndex.search(query, limit: 12).map { ["title": $0.title, "page": $0.target.page.title] }
        }
        return fit(result)
    }

    /// Settings that hold no secrets or private text the AI has no need for.
    nonisolated static func readable(_ key: String) -> Bool {
        let lower = key.lowercased()
        return !["token", "secret", "password", "apikey", "api_key", "cookie", "session", "instructions"].contains { lower.contains($0) }
    }

    /// A setting as plain JSON: numbers, switches and short words; nothing else.
    nonisolated static func settingValue(_ value: Any) -> Any? {
        switch value {
        case let number as NSNumber: return number
        case let text as String: return text.count <= 200 && !SecretText.looksSecret(text) ? text : nil
        default: return nil
        }
    }

    // MARK: Shared pieces

    private static func calendarItem(_ event: CalendarAgenda.Event) -> [String: Any] {
        var item: [String: Any] = ["title": event.title, "start": event.allDay ? day(event.start) : local(event.start),
                                   "end": event.allDay ? day(event.end) : local(event.end), "calendar": event.calendar]
        if event.allDay { item["all_day"] = true }
        if let location = event.location, !location.isEmpty { item["location"] = location }
        if let link = event.meetingURL { item["meeting_link"] = link.absoluteString }
        return item
    }

    /// What a clipboard item holds as text.
    static func clipText(_ item: ClipItem) -> String {
        item.kind == .files ? (item.files ?? []).joined(separator: "\n") : (item.text ?? item.preview)
    }

    private static func snippet(_ text: String, _ query: String) -> String {
        text.count <= 240 ? text : KomutaSearch.snippet(text, query, length: 240)
    }

    private static func isoDate(_ value: Any?) -> Date {
        guard let text = value as? String else { return .distantFuture }
        return localTime.date(from: text) ?? dayFormat.date(from: text) ?? .distantFuture
    }

    // MARK: Dates and sizes

    /// Local time with its offset ("2026-11-29T21:00:00+03:00"), so the AI never has to turn UTC into the user's time.
    nonisolated(unsafe) private static let localTime: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        formatter.timeZone = .current
        return formatter
    }()

    nonisolated private static let dayFormat: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    nonisolated static func local(_ date: Date) -> String { localTime.string(from: date) }

    /// "2026-11-29", the day the date falls on here.
    nonisolated static func day(_ date: Date) -> String { HabitDays.key(date) }

    nonisolated static func dayDate(_ text: String) -> Date? {
        text.count == 10 ? dayFormat.date(from: text) : nil
    }

    nonisolated static func monthDate(_ text: String) -> Date? {
        let parts = text.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 2, (1...12).contains(parts[1]), parts[0] > 1900 else { return nil }
        return Calendar.current.date(from: DateComponents(year: parts[0], month: parts[1], day: 1))
    }

    nonisolated static func monthKey(_ date: Date) -> String { String(HabitDays.key(date).prefix(7)) }

    /// A number with at most `digits` decimals, written to JSON as it reads ("12.3", not "12.300000000000001").
    nonisolated static func decimals(_ value: Double, _ digits: Int) -> NSDecimalNumber {
        guard value.isFinite else { return 0 }
        let scale = pow(10, Double(digits))
        return NSDecimalNumber(string: String((value * scale).rounded() / scale))
    }

    /// A saved value as plain JSON (dictionaries, lists, text, numbers), dates in local time.
    nonisolated static func plain<T: Encodable>(_ value: T) -> Any {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(MCPTools.local(date))
        }
        guard let data = try? encoder.encode(value),
              let object = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) else { return [String: Any]() }
        return object
    }

    /// Without what only adds length: empty texts and lists, ids inside (kept at the top), logo files.
    nonisolated static func pruned(_ value: Any, depth: Int = 0) -> Any? {
        switch value {
        case let dict as [String: Any]:
            var kept: [String: Any] = [:]
            for (key, item) in dict where !(depth > 0 && key == "id") && key != "logo" {
                if let item = pruned(item, depth: depth + 1) { kept[key] = item }
            }
            return kept.isEmpty ? nil : kept
        case let list as [Any]:
            let kept = list.compactMap { pruned($0, depth: depth + 1) }
            return kept.isEmpty ? nil : kept
        case let text as String:
            return text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : text
        default:
            return value
        }
    }

    /// The most characters one answer holds: Claude Code cuts tool answers past about 25,000 tokens, and JSON with
    /// Turkish text runs about three characters a token.
    static let answerBudget = 48_000

    /// The answer as JSON, cut to fit: long lists keep their first items and end with how many more there are, long
    /// texts keep their start.
    static func fit(_ value: Any, budget: Int = answerBudget) -> String {
        var value = value
        var target = budget
        for _ in 0..<6 {
            let text = json(value)
            if text.count <= budget { return text }
            target = max(target * budget / max(text.count, 1) * 9 / 10, 2_000)
            value = shrink(value, to: target)
        }
        return json(value)
    }

    /// About how many characters the value takes as JSON.
    nonisolated static func size(_ value: Any) -> Int {
        switch value {
        case let dict as [String: Any]: dict.reduce(2) { $0 + $1.key.count + 4 + size($1.value) }
        case let list as [Any]: list.reduce(2) { $0 + size($1) + 1 }
        case let text as String: text.count + 2 + text.reduce(0) { $0 + ($1 == "\n" || $1 == "\"" || $1 == "\\" ? 1 : 0) }
        default: 8
        }
    }

    nonisolated static func shrink(_ value: Any, to target: Int) -> Any {
        let current = size(value)
        guard current > target else { return value }
        switch value {
        case let text as String:
            let keep = max(target - 60, 120)
            guard text.count > keep else { return text }
            return String(text.prefix(keep)) + " …[cut: \(text.count - keep) more characters]"
        case let list as [Any]:
            var kept: [Any] = []
            var used = 90
            for item in list {
                let itemSize = size(item) + 1
                if used + itemSize > target { break }
                kept.append(item)
                used += itemSize
            }
            if kept.isEmpty, let first = list.first { kept = [shrink(first, to: max(target - 90, 200))] }
            let more = list.count - kept.count
            if more > 0 { kept.append("… \(more) more not shown; ask more narrowly (a name, words or dates)") }
            return kept
        case let dict as [String: Any]:
            var kept = dict
            var total = current
            let sizes = dict.mapValues(size)
            for key in dict.keys.sorted(by: { (sizes[$0] ?? 0) > (sizes[$1] ?? 0) }) {
                guard total > target, let item = kept[key] else { break }
                let itemSize = sizes[key] ?? size(item)
                let cut = shrink(item, to: max(itemSize - (total - target), 160))
                total += size(cut) - itemSize
                kept[key] = cut
            }
            return kept
        default:
            return value
        }
    }
}
