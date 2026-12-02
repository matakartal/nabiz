// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation
import Observation

/// Tokens of Claude Code replies, summed. Cache writes are kept apart by how long they're held (5 minutes or an
/// hour) because each is priced differently.
struct ClaudeTokens: Codable, Equatable, Sendable {
    var input = 0
    var output = 0
    var cacheWrite5m = 0
    var cacheWrite1h = 0
    var cacheRead = 0
    /// How many replies these came from.
    var replies = 0

    // Short keys: the cache holds tens of thousands of these.
    enum CodingKeys: String, CodingKey {
        case input = "i", output = "o", cacheWrite5m = "w", cacheWrite1h = "h", cacheRead = "r", replies = "n"
    }

    var total: Int { input + output + cacheWrite5m + cacheWrite1h + cacheRead }
    /// Everything the model read for a reply: new text, text written to the cache and text read from it.
    var prompt: Int { input + cacheWrite5m + cacheWrite1h + cacheRead }

    static func += (left: inout ClaudeTokens, right: ClaudeTokens) {
        left.input += right.input
        left.output += right.output
        left.cacheWrite5m += right.cacheWrite5m
        left.cacheWrite1h += right.cacheWrite1h
        left.cacheRead += right.cacheRead
        left.replies += right.replies
    }
}

/// The Claude API's list prices in US dollars per million tokens, to say what Claude Code use would cost there.
/// A subscription doesn't pay these; they are the yardstick people hold their plan against.
enum ClaudePricing {
    struct Rates: Equatable, Sendable {
        let input: Double
        let output: Double
        let cacheRead: Double
        /// Cache writes cost 1.25× input when kept 5 minutes, 2× when kept an hour.
        var cacheWrite5m: Double { input * 1.25 }
        var cacheWrite1h: Double { input * 2 }

        func times(_ factor: Double) -> Rates { Rates(input: input * factor, output: output * factor, cacheRead: cacheRead * factor) }
    }

    private struct Model {
        let prefix: String
        let rates: Rates
        /// Longer prompts than this are billed at `long` (Haiku 5.5 above 100K, Sonnet 4.5 and 4 above 200K).
        var longAbove: Int?
        var long: Rates?
    }

    private static func rates(_ input: Double, _ output: Double, read: Double? = nil) -> Rates {
        Rates(input: input, output: output, cacheRead: read ?? input / 10)
    }

    /// Most specific first: "claude-opus-5" would also match "claude-opus-5-5".
    private static let models: [Model] = [
        Model(prefix: "claude-fable-5-2", rates: rates(8, 40, read: 0.20)),
        Model(prefix: "claude-mythos-5-2", rates: rates(8, 40, read: 0.20)),
        Model(prefix: "claude-fable-5-1", rates: rates(10, 50, read: 0.25)),
        Model(prefix: "claude-mythos-5-1", rates: rates(10, 50, read: 0.25)),
        Model(prefix: "claude-fable-5", rates: rates(10, 50, read: 1)),
        Model(prefix: "claude-mythos-5", rates: rates(10, 50, read: 1)),
        Model(prefix: "claude-opus-5-5", rates: rates(4, 20, read: 0.20)),
        Model(prefix: "claude-opus-5", rates: rates(5, 25)),
        Model(prefix: "claude-opus-4-8", rates: rates(5, 25)),
        Model(prefix: "claude-opus-4-7", rates: rates(5, 25)),
        Model(prefix: "claude-opus-4-6", rates: rates(5, 25)),
        Model(prefix: "claude-opus-4-5", rates: rates(5, 25)),
        Model(prefix: "claude-opus-4", rates: rates(15, 75)),
        Model(prefix: "claude-sonnet-5-5", rates: rates(2, 10, read: 0.10)),
        Model(prefix: "claude-sonnet-5", rates: rates(2, 10, read: 0.20)),
        Model(prefix: "claude-sonnet-4-6", rates: rates(3, 15)),
        Model(prefix: "claude-sonnet-4", rates: rates(3, 15), longAbove: 200_000, long: rates(6, 22.5)),
        Model(prefix: "claude-haiku-5-5", rates: rates(0.10, 0.50), longAbove: 100_000, long: rates(0.50, 2.50)),
        Model(prefix: "claude-haiku-4-5", rates: rates(1, 5)),
        Model(prefix: "claude-3-7-sonnet", rates: rates(3, 15)),
        Model(prefix: "claude-3-5-sonnet", rates: rates(3, 15)),
        Model(prefix: "claude-3-5-haiku", rates: rates(0.80, 4)),
        Model(prefix: "claude-3-opus", rates: rates(15, 75)),
        Model(prefix: "claude-3-haiku", rates: rates(0.25, 1.25)),
    ]

    private static func model(_ id: String) -> Model? { models.first { id.hasPrefix($0.prefix) } }

    /// The prompt size above which a reply is billed at the model's long-prompt rate, if it has one.
    static func longAbove(_ model: String) -> Int? { self.model(model)?.longAbove }

    /// The rates for a model id as Nabız stores it: "claude-opus-5-5", with "#long" for a long prompt and "#fast"
    /// for fast mode (twice the price). nil for a model whose price isn't known yet.
    static func rates(_ model: String) -> Rates? {
        let parts = model.split(separator: "#").map(String.init)
        guard let base = parts.first, let found = self.model(base) else { return nil }
        var rates = parts.contains("long") ? (found.long ?? found.rates) : found.rates
        if parts.contains("fast") { rates = rates.times(2) }
        return rates
    }

    static func cost(_ tokens: ClaudeTokens, model: String) -> Double? {
        guard let rates = rates(model) else { return nil }
        let dollars = Double(tokens.input) * rates.input + Double(tokens.output) * rates.output
            + Double(tokens.cacheWrite5m) * rates.cacheWrite5m + Double(tokens.cacheWrite1h) * rates.cacheWrite1h
            + Double(tokens.cacheRead) * rates.cacheRead
        return dollars / 1_000_000
    }
}

/// One reply's usage, read from a line of a Claude Code transcript.
struct ClaudeUsageEntry: Equatable, Sendable {
    /// The reply's message and request id: Claude Code writes a reply in several lines, each with the same usage.
    var key: String?
    var date: Date
    /// "claude-opus-5-5", with "#long" / "#fast" when the reply is priced differently.
    var model: String
    var tokens: ClaudeTokens
    var sessionID: String
    var cwd: String?
}

/// One transcript, as far as it has been read.
struct ClaudeUsageFile: Codable, Equatable, Sendable {
    var size: UInt64 = 0
    /// Where reading stopped: the end of the last whole line.
    var offset: UInt64 = 0
    var sessionID = ""
    var cwd: String?
    /// Tokens by 10-minute slot (seconds since 1970 / 600) and model.
    var slots: [Int: [String: ClaudeTokens]] = [:]
    /// The last replies counted, so one split across two readings is counted once.
    var recent: [String] = []
    /// Every reply counted from this transcript, as 8-byte hashes (`ClaudeUsage.keyHash`), packed. A subagent that
    /// repeats its parent's replies, or a session moved to another project folder, writes the same reply into a
    /// second transcript of the same session; it is counted once across all of them.
    var keys = Data()

    var keyHashes: [UInt64] {
        keys.withUnsafeBytes { raw in (0..<raw.count / 8).map { raw.loadUnaligned(fromByteOffset: $0 * 8, as: UInt64.self) } }
    }

    mutating func remember(_ hash: UInt64) {
        withUnsafeBytes(of: hash) { keys.append(contentsOf: $0) }
    }
}

/// What a group of replies used and would cost.
struct ClaudeUsageTotal: Equatable, Sendable {
    var tokens = ClaudeTokens()
    var cost = 0.0
    /// Tokens of models without a known price (left out of `cost`).
    var unpriced = 0

    static func += (left: inout ClaudeUsageTotal, right: ClaudeUsageTotal) {
        left.tokens += right.tokens
        left.cost += right.cost
        left.unpriced += right.unpriced
    }
}

/// One 10-minute slot of one model in one transcript, ready to add up.
struct ClaudeUsageRecord: Sendable {
    let start: Date
    let model: String
    let total: ClaudeUsageTotal
    let sessionID: String
    let project: String
    /// The account folder ("~/.claude" for the default account).
    let folder: String
}

/// Reading Claude Code's transcripts (`<config dir>/projects/**/*.jsonl`) for token use, and adding it up. Only the
/// usage numbers are read; what was said is never kept. Parsing and adding up are pure so they can be tested.
enum ClaudeUsage {
    /// How far back usage is kept.
    static let days = 30
    static let slot: TimeInterval = 600

    // MARK: Parsing

    /// The reply in one transcript line, or nil when the line is something else (a prompt, a tool result, a
    /// synthetic reply, a broken line).
    static func entry(_ line: Data) -> ClaudeUsageEntry? {
        guard let object = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
              object["type"] as? String == "assistant",
              let message = object["message"] as? [String: Any],
              let usage = message["usage"] as? [String: Any],
              let model = message["model"] as? String, model.hasPrefix("claude"),
              let stamp = object["timestamp"] as? String, let date = date(stamp)
        else { return nil }
        var tokens = ClaudeTokens(replies: 1)
        tokens.input = int(usage["input_tokens"])
        tokens.output = int(usage["output_tokens"])
        tokens.cacheRead = int(usage["cache_read_input_tokens"])
        let written = int(usage["cache_creation_input_tokens"])
        if let split = usage["cache_creation"] as? [String: Any] {
            tokens.cacheWrite1h = min(int(split["ephemeral_1h_input_tokens"]), written)
            tokens.cacheWrite5m = written - tokens.cacheWrite1h
        } else {
            tokens.cacheWrite5m = written
        }
        guard tokens.total > 0 else { return nil }
        var id = model
        if let above = ClaudePricing.longAbove(model), tokens.prompt > above { id += "#long" }
        if usage["speed"] as? String == "fast" { id += "#fast" }
        let parts = [message["id"] as? String, object["requestId"] as? String].compactMap { $0 }
        return ClaudeUsageEntry(key: parts.isEmpty ? nil : parts.joined(separator: ":"), date: date, model: id, tokens: tokens,
                                sessionID: object["sessionId"] as? String ?? "", cwd: object["cwd"] as? String)
    }

    private static func int(_ value: Any?) -> Int { max((value as? NSNumber)?.intValue ?? 0, 0) }

    private static let fractional = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
    private static let whole = Date.ISO8601FormatStyle()

    private static func date(_ text: String) -> Date? {
        (try? fractional.parse(text)) ?? (try? whole.parse(text))
    }

    /// Adds one reply to a transcript's slots. False when it was already counted.
    @discardableResult
    static func add(_ entry: ClaudeUsageEntry, to file: inout ClaudeUsageFile, seen: inout Set<String>) -> Bool {
        if let key = entry.key {
            guard seen.insert(key).inserted else { return false }
            file.recent.append(key)
            if file.recent.count > 64 { file.recent.removeFirst(file.recent.count - 64) }
        }
        if file.sessionID.isEmpty { file.sessionID = entry.sessionID }
        if let cwd = entry.cwd, !cwd.isEmpty { file.cwd = cwd }
        let slot = Int((entry.date.timeIntervalSince1970 / Self.slot).rounded(.down))
        file.slots[slot, default: [:]][entry.model, default: ClaudeTokens()] += entry.tokens
        return true
    }

    // MARK: Reading

    /// The default folder and every other Claude account folder with transcripts.
    static func configDirs(extra: [String]) -> [String] {
        ([ClaudeSessions.defaultDir] + AIAccounts.candidates(.claude, extra: extra)).filter {
            FileManager.default.fileExists(atPath: $0 + "/projects")
        }
    }

    /// Brings `files` up to date with the transcripts in those folders: only what was added since the last reading
    /// is read, transcripts untouched for longer than `days` are dropped. With `changedSince`, older transcripts are
    /// left for a later reading (a quick first look: today's replies are all in transcripts changed today). True when
    /// anything changed.
    static func update(_ files: inout [String: ClaudeUsageFile], dirs: [String], now: Date = Date(), changedSince: Date? = nil) -> Bool {
        let oldest = now.addingTimeInterval(-Double(days) * 86_400)
        let firstSlot = Int((oldest.timeIntervalSince1970 / slot).rounded(.down))
        var changed = false
        var found = Set<String>()
        // Replies already counted in any transcript, so a copy in another one is skipped. Gathered only once a
        // transcript has something new: most readings find nothing to read.
        var known: Set<UInt64>?
        for dir in dirs {
            let root = dir + "/projects"
            // The path-based walk hands out each file's attributes as it goes: no extra look at the disk per file.
            guard let walker = FileManager.default.enumerator(atPath: root) else { continue }
            while let relative = walker.nextObject() as? String {
                guard relative.hasSuffix(".jsonl"), let attributes = walker.fileAttributes,
                      attributes[.type] as? FileAttributeType == .typeRegular,
                      let modified = attributes[.modificationDate] as? Date, modified >= oldest else { continue }
                let path = root + "/" + relative
                found.insert(path)
                if let changedSince, modified < changedSince { continue }
                let size = (attributes[.size] as? NSNumber)?.uint64Value ?? 0
                var file = files[path] ?? ClaudeUsageFile()
                guard size != file.size || file.offset > size else { continue }
                var seen = known ?? Set(files.values.flatMap(\.keyHashes))
                if size < file.offset {
                    // Rewritten from the start: its own replies count again, so they're no longer "already seen".
                    seen.subtract(file.keyHashes)
                    file = ClaudeUsageFile()
                }
                read(path, into: &file, firstSlot: firstSlot, known: &seen)
                known = seen
                file.size = size
                files[path] = file
                changed = true
            }
        }
        for path in files.keys where !found.contains(path) {
            files[path] = nil
            changed = true
        }
        // Slots that fell out of the window.
        for (path, file) in files where file.slots.keys.contains(where: { $0 < firstSlot }) {
            files[path]?.slots = file.slots.filter { $0.key >= firstSlot }
            changed = true
        }
        return changed
    }

    private static let usageMark = Array(#""usage":{"#.utf8)
    private static let assistantMark = Array(#""type":"assistant""#.utf8)

    /// Reads whole lines from where the last reading stopped. Only lines that carry a reply's usage are parsed; the
    /// others (prompts, tool output, pictures) are skipped by a quick byte search.
    static func read(_ path: String, into file: inout ClaudeUsageFile, firstSlot: Int, known: inout Set<UInt64>) {
        guard let handle = FileHandle(forReadingAtPath: path) else { return }
        defer { try? handle.close() }
        do { try handle.seek(toOffset: file.offset) } catch { return }
        var seen = Set(file.recent)
        let session = ownSession(path)
        var pending = Data()
        while let chunk = try? handle.read(upToCount: 4 << 20), !chunk.isEmpty {
            pending.append(chunk)
            var used = 0
            pending.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
                guard let base = raw.baseAddress else { return }
                var start = 0
                while start < raw.count, let newline = memchr(base + start, 0x0A, raw.count - start) {
                    let end = base.distance(to: UnsafeRawPointer(newline))
                    let length = end - start
                    if length > 0, let line = usageLine(base + start, length),
                       !(quickKey(base + start, length).map(seen.contains) ?? false),
                       let entry = entry(line), !isCopy(entry, session: session),
                       Int((entry.date.timeIntervalSince1970 / slot).rounded(.down)) >= firstSlot {
                        let hash = entry.key.map(keyHash)
                        if hash.map({ !known.contains($0) }) ?? true, add(entry, to: &file, seen: &seen), let hash {
                            known.insert(hash)
                            file.remember(hash)
                        }
                    }
                    start = end + 1
                }
                used = start
            }
            if used > 0 {
                file.offset += UInt64(used)
                pending = pending.subdata(in: used..<pending.count)
            }
        }
    }

    /// FNV-1a: the same for a reply's key on every launch (Swift's own hash changes each run), 8 bytes in the cache.
    static func keyHash(_ key: String) -> UInt64 {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in key.utf8 { hash = (hash ^ UInt64(byte)) &* 0x100_0000_01b3 }
        return hash
    }

    /// The session a top-level transcript (`<session id>.jsonl`) belongs to; nil for a subagent's (`agent-….jsonl`),
    /// whose lines carry the parent session's id.
    static func ownSession(_ path: String) -> String? {
        let name = ((path as NSString).lastPathComponent as NSString).deletingPathExtension
        return UUID(uuidString: name) != nil ? name.lowercased() : nil
    }

    /// A reply copied from another session: resuming or forking a session starts a new transcript that repeats the
    /// earlier one's lines under their old session id. Those replies are counted in their own transcript.
    static func isCopy(_ entry: ClaudeUsageEntry, session: String?) -> Bool {
        guard let session, !entry.sessionID.isEmpty else { return false }
        return entry.sessionID.lowercased() != session
    }

    private static let replyStart = Array(#""message":{"model":""#.utf8)
    private static let promptStart = Array(#""message":{"role":"user""#.utf8)

    private static let contentMark = Array(#""content":"#.utf8)
    private static let typeStart = Array(#"{"type":""#.utf8)
    private static let assistantStart = Array(#"{"type":"assistant""#.utf8)

    /// The part of a line worth parsing for a reply's usage, or nil when it holds none. Told mostly from the first
    /// bytes: a reply's message starts with the model, a prompt's with the role (prompts carry the big tool output, so
    /// most bytes are never searched). A reply's content is left out ("content":[]): it is most of the line and none
    /// of the usage. A line laid out some other way is searched and parsed whole.
    static func usageLine(_ bytes: UnsafeRawPointer, _ count: Int) -> Data? {
        let head = min(count, 1024)
        if let reply = find(replyStart, bytes, head) {
            guard let content = find(contentMark, bytes + reply, head - reply).map({ reply + $0 + contentMark.count }),
                  let end = skipValue(bytes, from: content, count: count) else {
                return contains(bytes, count, usageMark) ? Data(bytes: bytes, count: count) : nil
            }
            guard contains(bytes + end, count - end, usageMark) else { return nil }
            var line = Data(capacity: content + 2 + count - end)
            line.append(bytes.assumingMemoryBound(to: UInt8.self), count: content)
            line.append(contentsOf: [0x5B, 0x5D])
            line.append((bytes + end).assumingMemoryBound(to: UInt8.self), count: count - end)
            return line
        }
        if contains(bytes, head, promptStart) { return nil }
        // Claude Code's own records ("api-request", "custom-title"…) start with their type.
        if count > typeStart.count, memcmp(bytes, typeStart, typeStart.count) == 0,
           !(count > assistantStart.count && memcmp(bytes, assistantStart, assistantStart.count) == 0) { return nil }
        guard contains(bytes, count, usageMark), contains(bytes, count, assistantMark) else { return nil }
        return Data(bytes: bytes, count: count)
    }

    /// Where the JSON value starting at `from` ends (just after it), honouring strings and their escapes.
    static func skipValue(_ raw: UnsafeRawPointer, from: Int, count: Int) -> Int? {
        let bytes = raw.assumingMemoryBound(to: UInt8.self)
        var index = from
        while index < count, bytes[index] == 0x20 { index += 1 }
        var depth = 0
        var inString = false
        while index < count {
            let byte = bytes[index]
            if inString {
                if byte == 0x5C {
                    index += 2
                    continue
                }
                if byte == 0x22 {
                    inString = false
                    if depth == 0 { return index + 1 }
                }
            } else {
                switch byte {
                case 0x22: inString = true
                case 0x5B, 0x7B: depth += 1
                case 0x5D, 0x7D:
                    depth -= 1
                    if depth == 0 { return index + 1 }
                    if depth < 0 { return index }
                case 0x2C where depth == 0: return index
                default: break
                }
            }
            index += 1
        }
        return nil
    }

    private static func find(_ needle: [UInt8], _ bytes: UnsafeRawPointer, _ count: Int) -> Int? {
        guard count > 0, let found = needle.withUnsafeBytes({ memmem(bytes, count, $0.baseAddress, needle.count) }) else { return nil }
        return bytes.distance(to: UnsafeRawPointer(found))
    }

    private static let messageMark = Array(#""id":"msg_"#.utf8)
    private static let requestMark = Array(#""requestId":"req_"#.utf8)

    /// The reply's key found without parsing the line, so the copies Claude Code writes of a reply (one per part of
    /// it, each with the same usage) are skipped cheaply. Only used to skip: a line it can't read is parsed.
    static func quickKey(_ bytes: UnsafeRawPointer, _ count: Int) -> String? {
        guard let message = value(after: messageMark, keep: 4, bytes, count),
              let request = value(after: requestMark, keep: 4, bytes, count) else { return nil }
        return message + ":" + request
    }

    /// The string value that starts with the needle's last `keep` bytes ("msg_…").
    private static func value(after needle: [UInt8], keep: Int, _ bytes: UnsafeRawPointer, _ count: Int) -> String? {
        guard let found = needle.withUnsafeBytes({ memmem(bytes, count, $0.baseAddress, needle.count) }) else { return nil }
        let start = bytes.distance(to: UnsafeRawPointer(found)) + needle.count - keep
        let rest = count - start
        guard rest > 0, let quote = memchr(bytes + start, 0x22, min(rest, 200)) else { return nil }
        let length = (bytes + start).distance(to: UnsafeRawPointer(quote))
        return String(decoding: UnsafeRawBufferPointer(start: bytes + start, count: length), as: UTF8.self)
    }

    private static func contains(_ bytes: UnsafeRawPointer, _ count: Int, _ needle: [UInt8]) -> Bool {
        needle.withUnsafeBytes { memmem(bytes, count, $0.baseAddress, needle.count) != nil }
    }

    // MARK: Adding up

    /// Every slot of every transcript, priced.
    static func records(_ files: [String: ClaudeUsageFile], dirs: [String]) -> [ClaudeUsageRecord] {
        var result: [ClaudeUsageRecord] = []
        for (path, file) in files {
            let folder = dirs.first { path.hasPrefix($0 + "/projects/") } ?? ClaudeSessions.defaultDir
            let project = self.project(file.cwd)
            for (slot, models) in file.slots {
                let start = Date(timeIntervalSince1970: Double(slot) * Self.slot)
                for (model, tokens) in models {
                    var total = ClaudeUsageTotal(tokens: tokens)
                    if let cost = ClaudePricing.cost(tokens, model: model) { total.cost = cost } else { total.unpriced = tokens.total }
                    result.append(ClaudeUsageRecord(start: start, model: model, total: total, sessionID: file.sessionID,
                                                    project: project, folder: folder))
                }
            }
        }
        return result
    }

    static func total(_ records: [ClaudeUsageRecord], from: Date, to: Date = .distantFuture) -> ClaudeUsageTotal {
        var total = ClaudeUsageTotal()
        for record in records where record.start >= from && record.start < to { total += record.total }
        return total
    }

    /// Totals by a name (project, model, session…), the largest first.
    static func grouped(_ records: [ClaudeUsageRecord], from: Date, by name: (ClaudeUsageRecord) -> String)
        -> [(name: String, total: ClaudeUsageTotal)] {
        var groups: [String: ClaudeUsageTotal] = [:]
        for record in records where record.start >= from { groups[name(record), default: ClaudeUsageTotal()] += record.total }
        return groups.map { ($0.key, $0.value) }.sorted {
            if $0.total.cost != $1.total.cost { return $0.total.cost > $1.total.cost }
            if $0.total.tokens.total != $1.total.tokens.total { return $0.total.tokens.total > $1.total.tokens.total }
            return $0.name < $1.name
        }
    }

    /// The last `count` days, oldest first, each from local midnight.
    static func byDay(_ records: [ClaudeUsageRecord], count: Int, now: Date = Date(), calendar: Calendar = .current)
        -> [(day: Date, total: ClaudeUsageTotal)] {
        let today = calendar.startOfDay(for: now)
        return (0..<count).reversed().compactMap { back in
            guard let day = calendar.date(byAdding: .day, value: -back, to: today),
                  let next = calendar.date(byAdding: .day, value: 1, to: day) else { return nil }
            return (day, total(records, from: day, to: next))
        }
    }

    /// One day's use for the history chart, with each model's share, the most expensive first.
    struct Day: Identifiable, Sendable {
        let day: Date
        var total = ClaudeUsageTotal()
        var models: [(name: String, total: ClaudeUsageTotal)] = []
        var id: Date { day }
    }

    /// The last `count` days, oldest first, each split by model; one pass over the records.
    static func daily(_ records: [ClaudeUsageRecord], count: Int, now: Date = Date(), calendar: Calendar = .current) -> [Day] {
        let today = calendar.startOfDay(for: now)
        let starts = (0..<max(count, 0)).reversed().compactMap { calendar.date(byAdding: .day, value: -$0, to: today) }
        var index: [Date: Int] = [:]
        for (position, start) in starts.enumerated() { index[start] = position }
        var totals = starts.map { Day(day: $0) }
        var byModel = Array(repeating: [String: ClaudeUsageTotal](), count: starts.count)
        for record in records {
            guard let position = index[calendar.startOfDay(for: record.start)] else { continue }
            totals[position].total += record.total
            byModel[position][modelName(record.model), default: ClaudeUsageTotal()] += record.total
        }
        for position in totals.indices {
            totals[position].models = byModel[position].map { ($0.key, $0.value) }.sorted {
                $0.total.cost != $1.total.cost ? $0.total.cost > $1.total.cost : $0.name < $1.name
            }
        }
        return totals
    }

    // MARK: Names

    /// The project a transcript belongs to: the repository for its worktrees, "~" for the home folder.
    static func project(_ cwd: String?) -> String {
        guard let cwd, !cwd.isEmpty else { return L("Klasörsüz", "No folder") }
        let path = (cwd as NSString).standardizingPath
        if path.contains("/scratch-workspaces/") { return L("Geçici", "Scratch") }
        if path == NSHomeDirectory() { return "~" }
        let parts = path.split(separator: "/").map(String.init)
        if let index = parts.lastIndex(of: "worktrees"), index >= 2, parts[index - 1] == ".claude" { return parts[index - 2] }
        return parts.last ?? path
    }

    /// "claude-opus-5-5" → "Opus 5.5", "claude-3-5-haiku-20241022" → "Haiku 3.5", "#fast" → "Opus 5.5 fast".
    static func modelName(_ model: String) -> String {
        let parts = model.split(separator: "#").map(String.init)
        // Spelled out in steps: as one chain it was too much for the compiler on CI to type-check in time.
        let pieces: [String] = (parts.first ?? model).split(separator: "-").map(String.init)
        let words: [String] = pieces.filter { (word: String) -> Bool in
            let isDate = word.count == 8 && Int(word) != nil
            return word != "claude" && !isDate
        }
        guard let family = words.first(where: { Int($0) == nil }) else { return model }
        let version = words.filter { Int($0) != nil }.joined(separator: ".")
        var name = family.prefix(1).uppercased() + family.dropFirst()
        if !version.isEmpty { name += " " + version }
        if parts.contains("fast") { name += " fast" }
        return name
    }

    /// The model family a limit is only for ("fable" for Anthropic's Fable weekly cap), nil for an overall window.
    static func family(of limit: AILimit) -> String? {
        // Only the limit's own part of the id: a second account's id starts with its folder or e-mail
        // ("claude:/Users/me/.claude-opus|claude.five_hour"), which says nothing about the limit.
        let own = limit.id.split(separator: "|").last.map(String.init) ?? limit.id
        let text = (own + " " + limit.label).lowercased()
        return ["fable", "mythos", "opus", "sonnet", "haiku"].first { text.contains($0) }
    }

    /// "18,4 M token" / "18.4M tokens".
    static func tokensText(_ count: Int) -> String {
        let value = Double(count)
        let number: String
        switch value {
        case 1_000_000_000...: number = Format.number(value / 1_000_000_000, maxDigits: 1) + L(" Mr", "B")
        case 1_000_000...: number = Format.number(value / 1_000_000, maxDigits: value >= 100_000_000 ? 0 : 1) + L(" M", "M")
        case 1_000...: number = Format.number(value / 1_000, maxDigits: 0) + L(" bin", "K")
        default: number = "\(count)"
        }
        return number + L(" token", count == 1 ? " token" : " tokens")
    }

    /// "42,10 $" / "$42.10"; whole dollars from 1,000.
    static func dollars(_ value: Double) -> String {
        if value > 0 && value < 0.01 { return L("<0,01 $", "<$0.01") }
        let digits = value >= 1000 ? 0 : 2
        let number = Format.number(value, maxDigits: digits, minDigits: digits)
        return L("\(number) $", "$\(number)")
    }

    // MARK: Cache

    struct Cache: Codable {
        /// 2: copies of other sessions' replies are no longer counted, so totals kept by version 1 are read again.
        /// 3: a reply repeated in a second transcript of the same session is counted once.
        static let version = 3
        var version = Cache.version
        var files: [String: ClaudeUsageFile] = [:]
    }

    static var cacheURL: URL {
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Nabiz")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent("claude-usage.json")
    }

    static func loadCache() -> [String: ClaudeUsageFile] {
        guard let data = try? Data(contentsOf: cacheURL), let cache = try? JSONDecoder().decode(Cache.self, from: data),
              cache.version == Cache.version else { return [:] }
        return cache.files
    }

    static func saveCache(_ files: [String: ClaudeUsageFile]) {
        guard let data = try? JSONEncoder().encode(Cache(files: files)) else { return }
        try? data.write(to: cacheURL, options: .atomic)
    }
}

/// Claude Code's token use and what it would cost at API prices, kept up to date while the panel is open (and
/// when an AI app asks through MCP). The first reading goes through a month of transcripts once; later ones read
/// only what was added.
@MainActor
@Observable
final class ClaudeUsageStore {
    static let shared = ClaudeUsageStore()

    private(set) var records: [ClaudeUsageRecord] = [] {
        didSet { revision += 1 }
    }
    /// Bumped with every new reading, so today's total is added up once per reading, not on every menu bar redraw.
    @ObservationIgnored private var revision = 0
    @ObservationIgnored private var todayMemo: (day: Date, revision: Int, total: ClaudeUsageTotal)?
    /// True once the first reading is in.
    private(set) var hasRead = false
    /// False while the first reading has only the last two days.
    private(set) var complete = false
    private(set) var reading = false
    @ObservationIgnored private var files: [String: ClaudeUsageFile]?
    @ObservationIgnored private var readAt: Date?
    @ObservationIgnored private var savedAt: Date?
    @ObservationIgnored private var unsaved = false
    @ObservationIgnored private var waiters: [CheckedContinuation<Void, Never>] = []

    static var isOn: Bool { Prefs.bool(Prefs.claudeUsage) }

    /// On, and the panel shows it somewhere: the Claude Code section or Claude's limits.
    static var wanted: Bool { isOn && (Prefs.bool(Prefs.showClaudeSessions) || Prefs.bool(AIProvider.claude.prefKey)) }

    /// On, and something outside the panel shows it (the menu bar's "today" value, Claude Code's status line):
    /// read in the background too.
    static var wantedInBackground: Bool { isOn && (Prefs.bool(Prefs.barClaudeCost) || Statusline.inUse) }

    /// Reads again when the last reading is older than `maxAge` seconds.
    func refresh(maxAge: TimeInterval = 30) {
        guard Self.isOn, !reading, readAt.map({ Date().timeIntervalSince($0) >= maxAge }) ?? true else { return }
        reading = true
        let extra = AILimitsStore.shared.folders[AIProvider.claude.rawValue] ?? []
        let known = files
        Task {
            // The very first reading goes through a month of transcripts. The last two days come first, so today's
            // numbers show in a moment; `complete` waits for the rest.
            var (updated, changed, list, partial) = await Self.read(known, extra: extra, quick: known == nil)
            if partial {
                records = list
                hasRead = true
                (updated, _, list, _) = await Self.read(updated, extra: extra, quick: false)
                changed = true
            }
            files = updated
            if changed { records = list }
            hasRead = true
            complete = true
            reading = false
            readAt = Date()
            if changed { unsaved = true }
            save()
            let waiting = waiters
            waiters.removeAll()
            for waiter in waiting { waiter.resume() }
        }
    }

    /// One reading off the main thread. `quick` reads only transcripts changed in the last two days, and only when
    /// nothing was read before (no cache either).
    private nonisolated static func read(_ known: [String: ClaudeUsageFile]?, extra: [String], quick: Bool) async
        -> ([String: ClaudeUsageFile], Bool, [ClaudeUsageRecord], Bool) {
        await Task.detached(priority: .utility) {
            var files = known ?? ClaudeUsage.loadCache()
            let dirs = ClaudeUsage.configDirs(extra: extra)
            let since = quick && files.isEmpty ? Calendar.current.startOfDay(for: Date()).addingTimeInterval(-86_400) : nil
            let changed = ClaudeUsage.update(&files, dirs: dirs, changedSince: since)
            return (files, changed || known == nil, ClaudeUsage.records(files, dirs: dirs), since != nil)
        }.value
    }

    /// Made-up records for tests and snapshots; no reading replaces them for a minute.
    func showDemo(_ demo: [ClaudeUsageRecord]) {
        records = demo
        hasRead = true
        complete = true
        readAt = Date()
    }

    /// A fresh reading, for MCP: waits for it (the first one can take a while on a busy month).
    func current(maxAge: TimeInterval = 10) async -> [ClaudeUsageRecord] {
        refresh(maxAge: maxAge)
        if reading { await withCheckedContinuation { waiters.append($0) } }
        return records
    }

    /// The cache is written at most every two minutes: it can be a few megabytes.
    private func save() {
        guard unsaved, savedAt.map({ Date().timeIntervalSince($0) > 120 }) ?? true, let files else { return }
        unsaved = false
        savedAt = Date()
        Task.detached(priority: .background) { ClaudeUsage.saveCache(files) }
    }

    // MARK: For the panel

    var today: ClaudeUsageTotal {
        let day = Calendar.current.startOfDay(for: Date())
        if let memo = todayMemo, memo.day == day, memo.revision == revision { return memo.total }
        let total = ClaudeUsage.total(records, from: day)
        todayMemo = (day, revision, total)
        return total
    }

    @ObservationIgnored private var daysMemo: (day: Date, revision: Int, days: [ClaudeUsage.Day])?

    /// The last 30 days by model, for the history chart; added up once per reading.
    var lastDays: [ClaudeUsage.Day] {
        let day = Calendar.current.startOfDay(for: Date())
        if let memo = daysMemo, memo.day == day, memo.revision == revision { return memo.days }
        let days = ClaudeUsage.daily(records, count: ClaudeUsage.days)
        daysMemo = (day, revision, days)
        return days
    }

    /// Today's use, when Claude Code was used at all this week (the section shows then, even with no session open).
    var shownToday: ClaudeUsageTotal? {
        guard Self.isOn, hasRead, records.contains(where: { $0.start >= Self.daysAgo(6) }) else { return nil }
        return today
    }

    var week: ClaudeUsageTotal { ClaudeUsage.total(records, from: Self.daysAgo(6)) }

    static func daysAgo(_ days: Int) -> Date {
        let today = Calendar.current.startOfDay(for: Date())
        return Calendar.current.date(byAdding: .day, value: -days, to: today) ?? today
    }

    /// One session's use, its subagents included.
    func session(_ id: String) -> ClaudeUsageTotal? {
        guard !id.isEmpty else { return nil }
        var total = ClaudeUsageTotal()
        for record in records where record.sessionID == id { total += record.total }
        return total.tokens.total > 0 ? total : nil
    }

    /// Claude Code's use in one account's limit window; a model's own limit ("Fable") counts only that model.
    func windowTotal(folder: String?, limit: AILimit) -> ClaudeUsageTotal? {
        guard Self.isOn, hasRead, let resetsAt = limit.resetsAt, let period = limit.period else { return nil }
        let dir = folder ?? ClaudeSessions.defaultDir
        let family = ClaudeUsage.family(of: limit)
        let list = records.filter { record in
            record.folder == dir && (family.map { ClaudeUsage.modelName(record.model).lowercased().hasPrefix($0) } ?? true)
        }
        let total = ClaudeUsage.total(list, from: resetsAt.addingTimeInterval(-period))
        return total.tokens.total > 0 ? total : nil
    }

    /// "Claude Code in this window: 4.2M tokens · $12.30 (at API prices)", for the limit's tooltip.
    func windowText(folder: String?, limit: AILimit) -> String? {
        guard let total = windowTotal(folder: folder, limit: limit) else { return nil }
        let text = "\(ClaudeUsage.tokensText(total.tokens.total)) · \(ClaudeUsage.dollars(total.cost))"
        return L("Bu pencerede Claude Code: \(text) (API fiyatıyla)", "Claude Code in this window: \(text) (at API prices)")
    }
}
