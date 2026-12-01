// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import Observation

// MARK: - Snippets

/// Saved text typed from the launcher (or anywhere, with expansion on) by keyword.
/// Placeholders: {date} {time} {clipboard} {selection}, {cursor} for where the cursor ends up, and {argument},
/// {argument Name} or Raycast's {argument name="Name" default="x"} for values the launcher asks for before pasting.
struct Snippet: Codable, Identifiable, Equatable, Sendable {
    var id = UUID()
    var keyword: String
    var name: String
    var text: String

    /// A value asked for before pasting. A named one is asked once, however often it appears; each unnamed one is
    /// asked on its own.
    struct Argument: Equatable, Sendable {
        var name: String?
        var defaultValue: String?
    }

    /// The values to ask for, in the order they first appear. A named one repeated takes the first default given to
    /// any of its copies, so `{argument name="City" default="Ankara"}… {argument name="City"}` fills both.
    var arguments: [Argument] {
        var list: [Argument] = []
        for match in text.matches(of: Self.placeholder) {
            guard let argument = Self.argument(String(match.output.1)) else { continue }
            if let name = argument.name, let index = list.firstIndex(where: { $0.name == name }) {
                if list[index].defaultValue == nil { list[index].defaultValue = argument.defaultValue }
            } else {
                list.append(argument)
            }
        }
        return list
    }

    /// The text with its placeholders filled in (arguments empty or their defaults).
    @MainActor
    var expanded: String { expandedWithCursor.text }

    /// The filled-in text, and how many characters follow {cursor} so the cursor can be moved back there.
    @MainActor
    var expandedWithCursor: (text: String, cursorBack: Int) { expand() }

    /// Fills every placeholder in one pass, so text that comes in (the clipboard, a value typed) is never read as a
    /// placeholder itself. `values` answer `arguments` in order; an empty one takes its default.
    @MainActor
    func expand(values: [String] = [], selection: String? = nil, now: Date = Date()) -> (text: String, cursorBack: Int) {
        let asked = arguments
        let unnamed = asked.indices.filter { asked[$0].name == nil }
        var unnamedSeen = 0
        var result = ""
        var cursor: Int?
        var position = text.startIndex
        for match in text.matches(of: Self.placeholder) {
            result += text[position..<match.range.lowerBound]
            position = match.range.upperBound
            let body = String(match.output.1)
            switch body {
            case "date": result += now.formatted(Date.FormatStyle(date: .numeric, time: .omitted).locale(Format.locale))
            case "time": result += now.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(Format.locale))
            case "clipboard": result += NSPasteboard.general.string(forType: .string) ?? ""
            case "selection": result += selection ?? ""
            // The first {cursor} wins; any others just go away.
            case "cursor": if cursor == nil { cursor = result.count }
            default:
                guard let argument = Self.argument(body) else { continue }
                let index: Int?
                if let name = argument.name {
                    index = asked.firstIndex { $0.name == name }
                } else {
                    index = unnamed.indices.contains(unnamedSeen) ? unnamed[unnamedSeen] : nil
                    unnamedSeen += 1
                }
                let value = index.flatMap { values.indices.contains($0) ? values[$0] : nil } ?? ""
                // A named one uses its shared default (see `arguments`), whichever copy this is.
                let fallback = index.map { asked[$0].defaultValue } ?? argument.defaultValue
                result += value.isEmpty ? fallback ?? "" : value
            }
        }
        result += text[position...]
        return (result, cursor.map { result.count - $0 } ?? 0)
    }

    /// {date}, {argument Name} and the rest; anything else in braces is left as it is.
    private static var placeholder: Regex<(Substring, Substring)> { #/\{(date|time|clipboard|selection|cursor|argument(?:\s+[^{}]*)?)\}/# }

    /// "argument" → unnamed; "argument City" → "City"; `argument name="City" default="Ankara"` → both.
    static func argument(_ body: String) -> Argument? {
        guard body.hasPrefix("argument") else { return nil }
        let rest = body.dropFirst("argument".count).trimmingCharacters(in: .whitespaces)
        guard !rest.isEmpty else { return Argument() }
        let pairs = rest.matches(of: #/(\w+)\s*=\s*"([^"]*)"/#)
        guard !pairs.isEmpty else { return Argument(name: rest) }
        var argument = Argument()
        for pair in pairs {
            let value = String(pair.output.2)
            switch pair.output.1 {
            case "name": argument.name = value.isEmpty ? nil : value
            case "default": argument.defaultValue = value
            default: break
            }
        }
        return argument
    }
}

/// "gh nabiz" → GitHub search; {query} is replaced with what follows the keyword.
struct Quicklink: Codable, Identifiable, Equatable, Sendable {
    var id = UUID()
    var keyword: String
    var name: String
    var url: String

    /// The address has a place for a search ("{query}"); without one the link just opens.
    var takesQuery: Bool { url.contains("{query}") }

    private static let queryValue = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")

    func url(for query: String) -> URL? {
        // Only ASCII letters, digits and "-._~" stay as they are: "c++" or "a&b" would otherwise change the address itself.
        let encoded = query.addingPercentEncoding(withAllowedCharacters: Self.queryValue) ?? query
        return URL(string: url.replacingOccurrences(of: "{query}", with: encoded))
    }
}

@MainActor
@Observable
final class LauncherStore {
    static let shared = LauncherStore()

    private(set) var snippets: [Snippet] = []
    private(set) var quicklinks: [Quicklink] = []

    static let defaultQuicklinks = [
        Quicklink(keyword: "g", name: "Google", url: "https://www.google.com/search?q={query}"),
        Quicklink(keyword: "gh", name: "GitHub", url: "https://github.com/search?q={query}"),
        Quicklink(keyword: "yt", name: "YouTube", url: "https://www.youtube.com/results?search_query={query}"),
        Quicklink(keyword: "w", name: "Wikipedia", url: "https://wikipedia.org/w/index.php?search={query}"),
        Quicklink(keyword: "hl", name: "Hyperliquid", url: "https://app.hyperliquid.xyz/trade/{query}?ref=\(Hyperliquid.referral)"),
        Quicklink(keyword: "cl", name: "Claude", url: "https://claude.ai/new?q={query}"),
        Quicklink(keyword: "gpt", name: "ChatGPT", url: "https://chatgpt.com/?q={query}"),
        Quicklink(keyword: "çevir", name: L("Çeviri", "Translate"), url: "https://translate.google.com/?sl=auto&tl=tr&text={query}"),
        Quicklink(keyword: "harita", name: L("Haritalar", "Maps"), url: "maps://?q={query}"),
    ]

    /// Searches the web when nothing else matches: the quicklink picked in Settings, else the first that can search.
    var webSearch: Quicklink? {
        let keyword = Prefs.string(Prefs.launcherSearch)
        return quicklinks.first { $0.keyword == keyword && $0.takesQuery } ?? quicklinks.first(where: \.takesQuery)
    }

    init() {
        let defaults = UserDefaults.standard
        snippets = defaults.data(forKey: "snippets").flatMap { SavedList.decode(Snippet.self, from: $0, key: "snippets") } ?? [
            Snippet(keyword: "tarih", name: L("Bugünün tarihi", "Today's date"), text: "{date}"),
        ]
        quicklinks = defaults.data(forKey: "quicklinks").flatMap { SavedList.decode(Quicklink.self, from: $0, key: "quicklinks") } ?? Self.defaultQuicklinks
        // The built-in Hyperliquid link as first saved, before it carried the referral: bring it up to date.
        let oldHyperliquid = "https://app.hyperliquid.xyz/trade/{query}"
        if let index = quicklinks.firstIndex(where: { $0.url == oldHyperliquid }) {
            quicklinks[index].url = oldHyperliquid + "?ref=\(Hyperliquid.referral)"
        }
    }

    func save(snippet: Snippet) {
        if let index = snippets.firstIndex(where: { $0.id == snippet.id }) { snippets[index] = snippet } else { snippets.append(snippet) }
        persist()
    }

    func remove(snippet: Snippet) {
        snippets.removeAll { $0.id == snippet.id }
        persist()
    }

    func save(quicklink: Quicklink) {
        if let index = quicklinks.firstIndex(where: { $0.id == quicklink.id }) { quicklinks[index] = quicklink } else { quicklinks.append(quicklink) }
        persist()
    }

    func remove(quicklink: Quicklink) {
        quicklinks.removeAll { $0.id == quicklink.id }
        persist()
    }

    private func persist() {
        UserDefaults.standard.set(try? JSONEncoder().encode(snippets), forKey: "snippets")
        UserDefaults.standard.set(try? JSONEncoder().encode(quicklinks), forKey: "quicklinks")
    }
}

// MARK: - System commands

enum SystemCommand: String, CaseIterable, Identifiable {
    case lock, sleep, displayOff, hideOthers, quitAll, emptyTrash, restart, shutDown, logOut

    var id: String { rawValue }

    var title: String {
        switch self {
        case .lock: L("Ekranı kilitle", "Lock screen")
        case .sleep: L("Mac'i uyut", "Sleep the Mac")
        case .displayOff: L("Ekranı kapat", "Turn display off")
        case .hideOthers: L("Diğer uygulamaları gizle", "Hide other apps")
        case .quitAll: L("Tüm uygulamalardan çık", "Quit all apps")
        case .emptyTrash: L("Çöp Sepeti'ni boşalt", "Empty Trash")
        case .restart: L("Mac'i yeniden başlat", "Restart the Mac")
        case .shutDown: L("Mac'i kapat", "Shut down the Mac")
        case .logOut: L("Oturumu kapat", "Log out")
        }
    }

    var symbol: String {
        switch self {
        case .lock: "lock"
        case .sleep: "powersleep"
        case .displayOff: "moon.zzz"
        case .hideOthers: "eye.slash"
        case .quitAll: "xmark.square"
        case .emptyTrash: "trash"
        case .restart: "restart"
        case .shutDown: "power"
        case .logOut: "rectangle.portrait.and.arrow.right"
        }
    }

    /// Commands that end work or delete things ask first.
    var confirmation: String? {
        switch self {
        case .quitAll: L("Finder, Claude ve Nabız dışındaki tüm uygulamalar kapatılsın mı? Kaydedilmemiş belgeler için uygulamalar soracaktır.",
                         "Quit every app except Finder, Claude and Nabız? Apps will ask about unsaved documents.")
        case .emptyTrash: L("Çöp Sepeti'ndeki her şey kalıcı olarak silinecek. Bu geri alınamaz.", "Everything in the Trash is deleted for good. This can't be undone.")
        case .restart: L("Mac yeniden başlatılsın mı?", "Restart the Mac?")
        case .shutDown: L("Mac kapatılsın mı?", "Shut down the Mac?")
        case .logOut: L("Oturum kapatılsın mı?", "Log out?")
        default: nil
        }
    }

    @MainActor
    func run() {
        if let confirmation {
            let alert = NSAlert()
            alert.messageText = title
            alert.informativeText = confirmation
            alert.addButton(withTitle: title)
            alert.addButton(withTitle: L("Vazgeç", "Cancel"))
            alert.buttons.first?.hasDestructiveAction = true
            NSApp.activate()
            guard alert.runModal() == .alertFirstButtonReturn else { return }
        }
        switch self {
        case .lock: Self.lockScreen()
        case .sleep: Task { _ = await Toolbox.run("/usr/bin/pmset", ["sleepnow"]) }
        case .displayOff: Task { _ = await Toolbox.run("/usr/bin/pmset", ["displaysleepnow"]) }
        case .hideOthers:
            let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
            for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular && app.processIdentifier != front
                && app.processIdentifier != ProcessInfo.processInfo.processIdentifier {
                app.hide()
            }
        case .quitAll:
            let keep: Set<String> = ["com.apple.finder", "com.anthropic.claudefordesktop", Bundle.main.bundleIdentifier ?? ""]
            for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular && !keep.contains(app.bundleIdentifier ?? "") {
                app.terminate()
            }
        case .emptyTrash: Self.appleScript("tell application \"Finder\" to empty trash")
        case .restart: Self.appleScript("tell application \"System Events\" to restart")
        case .shutDown: Self.appleScript("tell application \"System Events\" to shut down")
        case .logOut: Self.appleScript("tell application \"System Events\" to log out")
        }
    }

    /// Off the main thread: emptying a full Trash can take Finder minutes, and Nabız mustn't stop meanwhile.
    private static func appleScript(_ source: String) {
        Task {
            if await Toolbox.run("/usr/bin/osascript", ["-e", source], timeout: 600) == nil { NSSound.beep() }
        }
    }

    /// The same lock as Control Center's "Lock Screen" (login.framework), falling back to display sleep.
    private static func lockScreen() {
        typealias Lock = @convention(c) () -> Void
        if let handle = dlopen("/System/Library/PrivateFrameworks/login.framework/Versions/Current/login", RTLD_LAZY),
           let symbol = dlsym(handle, "SACLockScreenImmediate") {
            unsafeBitCast(symbol, to: Lock.self)()
        } else {
            Task { _ = await Toolbox.run("/usr/bin/pmset", ["displaysleepnow"]) }
        }
    }
}

// MARK: - Sleep timer and microphone

/// Puts the Mac to sleep after a while ("sleep in 30 minutes"), for a film or music at night.
@MainActor
@Observable
final class SleepTimer {
    static let shared = SleepTimer()
    private(set) var at: Date?
    @ObservationIgnored private var task: Task<Void, Never>?

    func start(minutes: Int) {
        cancel()
        at = Date().addingTimeInterval(Double(minutes) * 60)
        task = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Double(minutes) * 60))
            guard !Task.isCancelled else { return }
            self?.at = nil
            _ = await Toolbox.run("/usr/bin/pmset", ["sleepnow"])
        }
        Monitor.panelActions.flash(L("\(minutes) dk sonra uyuyacak", "Sleeping in \(minutes) min"))
    }

    func cancel() {
        task?.cancel()
        task = nil
        at = nil
    }
}

/// Mutes and unmutes the microphone (input volume 0 and back), for calls.
@MainActor
enum Microphone {
    static var isMuted: Bool { (volume() ?? 1) == 0 }

    static func toggle() {
        if isMuted {
            let saved = UserDefaults.standard.integer(forKey: "micVolume")
            set(saved > 0 ? saved : 75)
            Monitor.panelActions.flash(L("Mikrofon açık", "Mic on"))
        } else {
            if let current = volume(), current > 0 { UserDefaults.standard.set(current, forKey: "micVolume") }
            set(0)
            Monitor.panelActions.flash(L("Mikrofon kapalı", "Mic muted"))
        }
    }

    private static func volume() -> Int? {
        var error: NSDictionary?
        let result = NSAppleScript(source: "input volume of (get volume settings)")?.executeAndReturnError(&error)
        return error == nil ? result.map { Int($0.int32Value) } : nil
    }

    private static func set(_ value: Int) {
        var error: NSDictionary?
        NSAppleScript(source: "set volume input volume \(value)")?.executeAndReturnError(&error)
    }
}
