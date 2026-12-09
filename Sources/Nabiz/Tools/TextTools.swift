// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation

/// The launcher's text tools, computed on this Mac (nothing is sent anywhere): JSON, regular expressions, links and
/// comparing two texts. Pure functions, tested.
enum TextTools {
    // MARK: JSON

    /// Where a JSON text stops making sense, counted from 1.
    struct JSONProblem: Equatable {
        let line: Int
        let column: Int
    }

    /// Starts like an object or a list, so it is worth checking as JSON.
    static func looksLikeJSON(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return (trimmed.hasPrefix("{") && trimmed.hasSuffix("}")) || (trimmed.hasPrefix("[") && trimmed.hasSuffix("]"))
    }

    static func jsonObject(_ text: String) -> Any? {
        try? JSONSerialization.jsonObject(with: Data(text.utf8), options: [.fragmentsAllowed])
    }

    /// nil when the text is valid JSON; else the line and column where it breaks.
    static func jsonProblem(_ text: String) -> JSONProblem? {
        let data = Data(text.utf8)
        do {
            _ = try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
            return nil
        } catch {
            let info = (error as NSError).userInfo
            // Foundation gives the byte where it gave up; older versions only say it in the message.
            if let index = info["NSJSONSerializationErrorIndex"] as? Int {
                return position(ofByte: index, in: data)
            }
            let message = (info[NSDebugDescriptionErrorKey] as? String) ?? ""
            if let match = message.firstMatch(of: /line (\d+), column (\d+)/), let line = Int(match.1), let column = Int(match.2) {
                return JSONProblem(line: line, column: column)
            }
            return JSONProblem(line: 1, column: 1)
        }
    }

    private static func position(ofByte index: Int, in data: Data) -> JSONProblem {
        let before = data.prefix(max(0, min(index, data.count)))
        let text = String(decoding: before, as: UTF8.self)
        // "\r\n" is one Character, so lines are split on any line break, not only "\n".
        let lines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        return JSONProblem(line: lines.count, column: (lines.last?.count ?? 0) + 1)
    }

    static func prettyJSON(_ object: Any) -> String? {
        (try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes, .fragmentsAllowed]))
            .flatMap { String(data: $0, encoding: .utf8) }
    }

    static func minifiedJSON(_ object: Any) -> String? {
        (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .withoutEscapingSlashes, .fragmentsAllowed]))
            .flatMap { String(data: $0, encoding: .utf8) }
    }

    /// How many keys and how deep, for a one-line summary.
    static func jsonShape(_ object: Any) -> (keys: Int, depth: Int) {
        if let dictionary = object as? [String: Any] {
            let inner = dictionary.values.map(jsonShape)
            return (dictionary.count + inner.map(\.keys).reduce(0, +), 1 + (inner.map(\.depth).max() ?? 0))
        }
        if let array = object as? [Any] {
            let inner = array.map(jsonShape)
            return (inner.map(\.keys).reduce(0, +), 1 + (inner.map(\.depth).max() ?? 0))
        }
        return (0, 0)
    }

    /// One line per value: `user.tags[0] = "a"`.
    static func flattenJSON(_ object: Any) -> String {
        var lines: [String] = []
        func walk(_ value: Any, _ path: String) {
            if let dictionary = value as? [String: Any], !dictionary.isEmpty {
                for key in dictionary.keys.sorted() {
                    let name = isIdentifier(key) ? key : "[\(quoted(key))]"
                    walk(dictionary[key] as Any, path.isEmpty ? name : (name.hasPrefix("[") ? path + name : "\(path).\(name)"))
                }
            } else if let array = value as? [Any], !array.isEmpty {
                for (index, element) in array.enumerated() { walk(element, "\(path)[\(index)]") }
            } else {
                lines.append("\(path.isEmpty ? "$" : path) = \(minifiedJSON(value) ?? "null")")
            }
        }
        walk(object, "")
        return lines.joined(separator: "\n")
    }

    /// `$.user.tags[0]`, `user.tags.0` or `.user["first name"]`; nil when the path leads nowhere.
    static func jsonValue(at path: String, in object: Any) -> Any? {
        guard let steps = pathSteps(path) else { return nil }
        var current: Any? = object
        for step in steps {
            switch step {
            case .key(let key): current = (current as? [String: Any])?[key]
            case .index(let index):
                guard let array = current as? [Any] else { return nil }
                let resolved = index < 0 ? array.count + index : index
                current = array.indices.contains(resolved) ? array[resolved] : nil
            }
            if current == nil { return nil }
        }
        return current
    }

    private enum PathStep { case key(String), index(Int) }

    private static func pathSteps(_ path: String) -> [PathStep]? {
        var rest = Substring(path.trimmingCharacters(in: .whitespaces))
        if rest.hasPrefix("$") { rest = rest.dropFirst() }
        var steps: [PathStep] = []
        while !rest.isEmpty {
            if rest.hasPrefix(".") { rest = rest.dropFirst(); continue }
            if rest.hasPrefix("[") {
                guard let close = rest.firstIndex(of: "]") else { return nil }
                let inside = rest[rest.index(after: rest.startIndex)..<close].trimmingCharacters(in: .whitespaces)
                rest = rest[rest.index(after: close)...]
                if let index = Int(inside) {
                    steps.append(.index(index))
                } else if inside.count >= 2, let first = inside.first, first == inside.last, first == "\"" || first == "'" {
                    steps.append(.key(String(inside.dropFirst().dropLast())))
                } else {
                    return nil
                }
                continue
            }
            let end = rest.firstIndex { $0 == "." || $0 == "[" } ?? rest.endIndex
            let name = String(rest[..<end])
            rest = rest[end...]
            steps.append(Int(name).map(PathStep.index) ?? .key(name))
        }
        return steps
    }

    /// A TypeScript type for the JSON, nested objects written in place.
    static func typescript(_ object: Any, name: String = "Root") -> String {
        if object is [String: Any] { return "interface \(name) \(tsType(object, indent: 0))" }
        return "type \(name) = \(tsType(object, indent: 0));"
    }

    private static func tsType(_ value: Any, indent: Int) -> String {
        if let dictionary = value as? [String: Any] {
            guard !dictionary.isEmpty else { return "Record<string, unknown>" }
            let pad = String(repeating: "  ", count: indent + 1)
            let fields = dictionary.keys.sorted().map { key in
                "\(pad)\(isIdentifier(key) ? key : quoted(key)): \(tsType(dictionary[key] as Any, indent: indent + 1));"
            }
            return "{\n" + fields.joined(separator: "\n") + "\n" + String(repeating: "  ", count: indent) + "}"
        }
        if let array = value as? [Any] {
            var seen: [String] = []
            for element in array {
                let type = tsType(element, indent: indent)
                if !seen.contains(type) { seen.append(type) }
            }
            if seen.isEmpty { return "unknown[]" }
            return seen.count == 1 ? "\(seen[0])[]" : "(\(seen.joined(separator: " | ")))[]"
        }
        if let number = value as? NSNumber {
            return CFGetTypeID(number) == CFBooleanGetTypeID() ? "boolean" : "number"
        }
        if value is String { return "string" }
        return "null"
    }

    private static func isIdentifier(_ key: String) -> Bool {
        guard let first = key.unicodeScalars.first, CharacterSet.letters.union(CharacterSet(charactersIn: "_$")).contains(first) else { return false }
        return key.unicodeScalars.allSatisfy { CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "_$")).contains($0) }
    }

    private static func quoted(_ key: String) -> String { minifiedJSON(key) ?? "\"\(key)\"" }

    // MARK: Regular expressions

    struct RegexQuery: Equatable {
        let pattern: String
        let flags: String
        /// For `s/find/replace/`.
        let replacement: String?
        /// Text typed after the pattern, else the copied text is used.
        let subject: String?
    }

    /// `/\d+/g text`, `s/foo/bar/gi text` or a bare pattern (tested on the copied text).
    static func regexQuery(_ text: String) -> RegexQuery? {
        let text = text.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return nil }
        if text.hasPrefix("s/"), let parts = slashParts(text.dropFirst(2), count: 2) {
            return RegexQuery(pattern: parts.values[0], flags: parts.flags, replacement: parts.values[1], subject: parts.rest)
        }
        if text.hasPrefix("/"), let parts = slashParts(text.dropFirst(), count: 1) {
            return RegexQuery(pattern: parts.values[0], flags: parts.flags, replacement: nil, subject: parts.rest)
        }
        return RegexQuery(pattern: text, flags: "", replacement: nil, subject: nil)
    }

    /// Splits `a/b/flags rest` at unescaped slashes.
    private static func slashParts(_ text: Substring, count: Int) -> (values: [String], flags: String, rest: String?)? {
        var values: [String] = []
        var current = ""
        var index = text.startIndex
        while index < text.endIndex, values.count < count {
            let character = text[index]
            if character == "\\", text.index(after: index) < text.endIndex {
                let next = text[text.index(after: index)]
                // "\/" is just a slash; other escapes belong to the pattern.
                current += next == "/" ? "/" : "\\\(next)"
                index = text.index(index, offsetBy: 2)
                continue
            }
            if character == "/" { values.append(current); current = "" } else { current.append(character) }
            index = text.index(after: index)
        }
        guard values.count == count, !values[0].isEmpty else { return nil }
        let tail = text[index...]
        let flags = String(tail.prefix { "gimsx".contains($0) })
        let after = tail.dropFirst(flags.count)
        guard after.isEmpty || after.first == " " else { return nil }
        let rest = after.trimmingCharacters(in: .whitespaces)
        return (values, flags, rest.isEmpty ? nil : rest)
    }

    struct RegexMatch: Equatable {
        let text: String
        let groups: [String?]
        let line: Int
    }

    enum RegexOutcome: Equatable {
        case invalid
        case matches([RegexMatch], total: Int, replaced: String?)
        /// It took too long (a pattern that backtracks forever); stopped so the launcher doesn't freeze.
        case tooSlow
    }

    static func runRegex(_ query: RegexQuery, on subject: String, limit: Int = 50, deadline: TimeInterval = 0.25) -> RegexOutcome {
        var options: NSRegularExpression.Options = []
        if query.flags.contains("i") { options.insert(.caseInsensitive) }
        if query.flags.contains("m") { options.insert(.anchorsMatchLines) }
        if query.flags.contains("s") { options.insert(.dotMatchesLineSeparators) }
        if query.flags.contains("x") { options.insert(.allowCommentsAndWhitespace) }
        guard let regex = try? NSRegularExpression(pattern: query.pattern, options: options) else { return .invalid }
        let ns = subject as NSString
        let start = Date()
        var found: [RegexMatch] = []
        var total = 0
        var slow = false
        var ranges: [NSTextCheckingResult] = []
        // .reportProgress calls back during a long match too, so a runaway pattern can be stopped.
        regex.enumerateMatches(in: subject, options: [.reportProgress], range: NSRange(location: 0, length: ns.length)) { result, _, stop in
            if Date().timeIntervalSince(start) > deadline { slow = true; stop.pointee = true; return }
            guard let result else { return }
            total += 1
            ranges.append(result)
            if found.count < limit {
                let groups = (1..<max(1, result.numberOfRanges)).map { index -> String? in
                    let range = result.range(at: index)
                    return range.location == NSNotFound ? nil : ns.substring(with: range)
                }
                let line = ns.substring(to: result.range.location).filter(\.isNewline).count + 1
                found.append(RegexMatch(text: ns.substring(with: result.range), groups: groups, line: line))
            }
            // Without "g" a replacement only touches the first match, like sed; a search still lists all.
            if query.replacement != nil && !query.flags.contains("g") { stop.pointee = true }
        }
        if slow { return .tooSlow }
        var replaced: String?
        if let replacement = query.replacement {
            // "$1" and "\1" both mean the first group.
            let template = replacement.replacingOccurrences(of: #"\\(\d)"#, with: "\\$$1", options: .regularExpression)
            let output = NSMutableString(string: subject)
            for result in ranges.reversed() {
                output.replaceCharacters(in: result.range, with: regex.replacementString(for: result, in: subject, offset: 0, template: template))
            }
            replaced = output as String
        }
        return .matches(found, total: total, replaced: replaced)
    }

    // MARK: Links

    struct URLParts: Equatable {
        let host: String
        let path: String
        let query: [Pair]
        let fragment: String?

        struct Pair: Equatable {
            let name: String
            let value: String
        }
    }

    /// A web link with a host; nil for anything else.
    static func webURL(_ text: String) -> URLComponents? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.contains(" "), !trimmed.contains("\n"), let components = URLComponents(string: trimmed),
              let scheme = components.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = components.host, !host.isEmpty else { return nil }
        return components
    }

    static func urlParts(_ text: String) -> URLParts? {
        guard let components = webURL(text), let host = components.host else { return nil }
        let pairs = (components.queryItems ?? []).map { URLParts.Pair(name: $0.name, value: $0.value ?? "") }
        return URLParts(host: host, path: components.path.isEmpty ? "/" : components.path, query: pairs, fragment: components.fragment)
    }

    /// Parameters that only say where a click came from.
    private static let tracking: Set<String> = [
        "fbclid", "gclid", "dclid", "gbraid", "wbraid", "msclkid", "yclid", "twclid", "ttclid", "li_fat_id", "igshid", "igsh",
        "mc_cid", "mc_eid", "_hsenc", "_hsmi", "mkt_tok", "ref_src", "ref_url", "spm", "vero_id", "oly_enc_id", "oly_anon_id",
    ]

    /// Sites whose share buttons add a parameter of their own.
    private static let trackingBySite: [String: Set<String>] = [
        "youtube.com": ["si", "feature", "pp"], "youtu.be": ["si", "feature"], "open.spotify.com": ["si", "context"],
        "x.com": ["s", "t"], "twitter.com": ["s", "t"], "instagram.com": ["utm_source", "igsh"], "linkedin.com": ["trk", "trackingId", "lipi"],
        "amazon.com": ["ref", "ref_", "pf_rd_p", "pf_rd_r", "pd_rd_w", "pd_rd_r", "pd_rd_wg", "content-id", "psc"],
    ]

    /// The link without its tracking parameters; nil when there was nothing to take out.
    static func cleanURL(_ text: String) -> String? {
        // Still encoded, so a "%2B" or "%26" in a value isn't written back as a bare "+" (a space) or "&".
        guard var components = webURL(text), let items = components.percentEncodedQueryItems, !items.isEmpty else { return nil }
        let host = (components.host ?? "").lowercased()
        let site = trackingBySite.first { host == $0.key || host.hasSuffix("." + $0.key) }?.value ?? []
        let kept = items.filter { item in
            let name = item.name.lowercased()
            return !(name.hasPrefix("utm_") || tracking.contains(name) || site.contains(item.name))
        }
        guard kept.count < items.count else { return nil }
        components.percentEncodedQueryItems = kept.isEmpty ? nil : kept
        return components.string
    }

    // MARK: Comparing two texts

    struct DiffLine: Equatable {
        enum Kind: Equatable { case same, added, removed }
        let kind: Kind
        let text: String
        /// Line number in the old text (same, removed) or the new one (added).
        let number: Int
    }

    /// Line by line, the old text first. nil when either is too long to compare while typing.
    static func diff(_ old: String, _ new: String, maxLines: Int = 5000) -> [DiffLine]? {
        let a = old.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map(String.init)
        let b = new.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map(String.init)
        guard a.count <= maxLines, b.count <= maxLines else { return nil }
        let difference = b.difference(from: a)
        var removed = Set<Int>()
        var inserted = Set<Int>()
        for change in difference {
            switch change {
            case .remove(let offset, _, _): removed.insert(offset)
            case .insert(let offset, _, _): inserted.insert(offset)
            }
        }
        var lines: [DiffLine] = []
        var i = 0, j = 0
        while i < a.count || j < b.count {
            if i < a.count, removed.contains(i) {
                lines.append(DiffLine(kind: .removed, text: a[i], number: i + 1)); i += 1
            } else if j < b.count, inserted.contains(j) {
                lines.append(DiffLine(kind: .added, text: b[j], number: j + 1)); j += 1
            } else if i < a.count, j < b.count {
                lines.append(DiffLine(kind: .same, text: a[i], number: i + 1)); i += 1; j += 1
            } else {
                break
            }
        }
        return lines
    }

    /// `diff -u` style, with three lines around each change.
    static func unified(_ lines: [DiffLine], context: Int = 3) -> String {
        let changed = lines.indices.filter { lines[$0].kind != .same }
        guard !changed.isEmpty else { return "" }
        // Group changes whose surrounding lines touch into one hunk.
        var hunks: [ClosedRange<Int>] = []
        for index in changed {
            let range = max(0, index - context)...min(lines.count - 1, index + context)
            if let last = hunks.last, range.lowerBound <= last.upperBound + 1 {
                hunks[hunks.count - 1] = last.lowerBound...max(last.upperBound, range.upperBound)
            } else {
                hunks.append(range)
            }
        }
        // Each line's position in the old and the new text, for the @@ headers.
        var oldLine = 1, newLine = 1
        var positions: [(old: Int, new: Int)] = []
        for line in lines {
            positions.append((oldLine, newLine))
            if line.kind != .added { oldLine += 1 }
            if line.kind != .removed { newLine += 1 }
        }
        var out = ["--- old", "+++ new"]
        for hunk in hunks {
            let slice = lines[hunk]
            let oldCount = slice.filter { $0.kind != .added }.count
            let newCount = slice.filter { $0.kind != .removed }.count
            out.append("@@ -\(positions[hunk.lowerBound].old),\(oldCount) +\(positions[hunk.lowerBound].new),\(newCount) @@")
            for line in slice {
                out.append((line.kind == .added ? "+" : line.kind == .removed ? "-" : " ") + line.text)
            }
        }
        return out.joined(separator: "\n")
    }

    /// Where two one-line texts first differ, counted from 1; nil when they are the same.
    static func firstDifference(_ a: String, _ b: String) -> Int? {
        guard a != b else { return nil }
        let common = zip(a, b).prefix { $0 == $1 }.count
        return common + 1
    }
}
