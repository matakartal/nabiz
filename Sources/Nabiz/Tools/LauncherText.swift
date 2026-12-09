// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit

/// The launcher's text tools: JSON, regular expressions, links and comparing the last two copied texts.
/// Each works on what is typed after its word, else on the copied text.
extension LauncherModel {
    func textToolSections(_ query: String) -> [LauncherSection] {
        let words = query.split(separator: " ", maxSplits: 1).map(String.init)
        let head = Fuzzy.fold(words.first ?? "")
        let rest = words.count > 1 ? words[1].trimmingCharacters(in: .whitespaces) : ""
        var sections: [LauncherSection] = []

        // "json", "json {…}", "json $.user.name", or JSON pasted on its own.
        if head == "json" {
            if rest.hasPrefix("$") || rest.hasPrefix(".") {
                sections.append(jsonPathSection(rest))
            } else {
                sections.append(jsonSection(rest.isEmpty ? copiedText : rest, fromClipboard: rest.isEmpty))
            }
        } else if TextTools.looksLikeJSON(query) {
            sections.append(jsonSection(query, fromClipboard: false))
        }

        // "regex \d+", "regex /\d+/gi text", "regex s/foo/bar/g".
        if ["regex", "regexp", "rx"].contains(head), !rest.isEmpty, let regex = TextTools.regexQuery(rest) {
            sections.append(regexSection(regex))
        }

        // A link with parameters, "url https://…", or "url" alone for the copied link.
        if head == "url" || head == "link" || head == "baglanti" {
            if let link = rest.isEmpty ? copiedText.flatMap({ TextTools.webURL($0) == nil ? nil : $0 }) : (TextTools.webURL(rest) == nil ? nil : rest) {
                sections.append(linkSection(link))
            }
        } else if let parts = TextTools.urlParts(query), !parts.query.isEmpty {
            sections.append(linkSection(query))
        }

        // "diff", "compare", "karşılaştır", "fark": the last two copied texts.
        if rest.isEmpty, ["diff", "compare", "karsilastir", "fark"].contains(head) {
            sections.append(diffSection())
        }
        return sections
    }

    /// The last text copied, from Nabız's history when it keeps one, else the clipboard itself.
    private var copiedText: String? {
        let text = ClipboardHistory.shared.items.first { ($0.kind == .text || $0.kind == .link) && $0.text != nil }?.text
            ?? NSPasteboard.general.string(forType: .string)
        return text.flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 }
    }

    /// A row that only explains what to do.
    private func hintItem(_ id: String, _ symbol: String, _ title: String, subtitle: String? = nil) -> LauncherItem {
        LauncherItem(id: "dev:\(id)", icon: .symbol(symbol), title: title, subtitle: subtitle,
                     primaryTitle: L("Tamam", "OK"), primary: { Monitor.panelActions.flash(title) }, remember: false)
    }

    private func withPreview(_ item: LauncherItem, _ text: String, _ info: [(title: String, value: String)] = []) -> LauncherItem {
        var item = item
        item.preview = .text(text, info: info)
        return item
    }

    // MARK: JSON

    private func jsonSection(_ text: String?, fromClipboard: Bool) -> LauncherSection {
        let title = "JSON"
        guard let text else {
            return LauncherSection(id: "json", title: title, items: [
                hintItem("json-none", "curlybraces", L("Önce bir JSON kopyala", "Copy some JSON first"),
                         subtitle: L("ya da \"json\" yazıp devamına yapıştır", "or paste it after \"json\"")),
            ])
        }
        let source = fromClipboard ? L("Panodaki JSON", "Copied JSON") : "JSON"
        guard let object = TextTools.jsonObject(text) else {
            let problem = TextTools.jsonProblem(text) ?? TextTools.JSONProblem(line: 1, column: 1)
            var item = hintItem("json-bad", "exclamationmark.triangle",
                                L("Geçerli JSON değil: satır \(problem.line), sütun \(problem.column)",
                                  "Not valid JSON: line \(problem.line), column \(problem.column)"), subtitle: source)
            item = withPreview(item, Self.around(problem, in: text), [(L("Satır", "Line"), "\(problem.line)"), (L("Sütun", "Column"), "\(problem.column)")])
            return LauncherSection(id: "json", title: title, items: [item])
        }
        let shape = TextTools.jsonShape(object)
        let info = [(L("Anahtar", "Keys"), "\(shape.keys)"), (L("Derinlik", "Depth"), "\(shape.depth)")]
        var items: [LauncherItem] = []
        if let pretty = TextTools.prettyJSON(object) {
            var item = copyItem("json-pretty", "curlybraces", L("Düzenlenmiş JSON", "Formatted JSON"),
                                subtitle: L("\(source) geçerli · \(shape.keys) anahtar", "\(source) is valid · \(shape.keys) keys"))
            item = copying(item, pretty)
            items.append(withPreview(item, pretty, info))
        }
        if let minified = TextTools.minifiedJSON(object) {
            items.append(withPreview(copyItem("json-min", "text.alignleft", minified, subtitle: L("Tek satır", "Minified")), minified, info))
        }
        if object is [String: Any] || object is [Any] {
            let flat = TextTools.flattenJSON(object)
            items.append(withPreview(copying(copyItem("json-flat", "list.bullet", L("Düz liste (yol = değer)", "Flattened (path = value)"),
                                                           subtitle: L("\(flat.split(separator: "\n").count) değer", "\(flat.split(separator: "\n").count) values")), flat),
                                     flat, info))
            let typescript = TextTools.typescript(object)
            items.append(withPreview(copying(copyItem("json-ts", "chevron.left.forwardslash.chevron.right", L("TypeScript tipi", "TypeScript type"),
                                                           subtitle: "interface Root"), typescript),
                                     typescript, info))
        }
        return LauncherSection(id: "json", title: title, items: items)
    }

    private func jsonPathSection(_ path: String) -> LauncherSection {
        guard let text = copiedText, let object = TextTools.jsonObject(text) else {
            return LauncherSection(id: "json", title: "JSON", items: [
                hintItem("json-none", "curlybraces", L("Önce bir JSON kopyala", "Copy some JSON first"), subtitle: path),
            ])
        }
        guard let value = TextTools.jsonValue(at: path, in: object) else {
            return LauncherSection(id: "json", title: "JSON", items: [
                hintItem("json-path-none", "questionmark.circle", L("Bu yolda değer yok", "Nothing at this path"), subtitle: path),
            ])
        }
        // A string is copied as it is, without its quotes.
        let shown = (value as? String) ?? TextTools.prettyJSON(value) ?? ""
        let item = copyItem("json-path", "arrow.turn.down.right", shown, subtitle: L("Panodaki JSON · \(path)", "Copied JSON · \(path)"))
        return LauncherSection(id: "json", title: "JSON", items: [withPreview(item, shown, [(L("Yol", "Path"), path)])])
    }

    /// The broken line with a caret under the spot, and a line either side.
    nonisolated static func around(_ problem: TextTools.JSONProblem, in text: String) -> String {
        let lines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map(String.init)
        guard lines.indices.contains(problem.line - 1) else { return text }
        var out: [String] = []
        for number in max(1, problem.line - 1)...min(lines.count, problem.line + 1) {
            let line = lines[number - 1]
            out.append(line.count > 200 ? String(line.prefix(200)) + "…" : line)
            if number == problem.line, problem.column <= 201 {
                out.append(String(repeating: " ", count: max(0, problem.column - 1)) + "^")
            }
        }
        return out.joined(separator: "\n")
    }

    /// The row shows a label, but copies and pastes the full text.
    private func copying(_ item: LauncherItem, _ value: String) -> LauncherItem {
        var item = item
        item.primary = { [weak self] in
            ClipboardHistory.shared.writeOwn(value)
            self?.close()
            Monitor.panelActions.flash(L("Kopyalandı", "Copied"))
        }
        if item.secondary != nil {
            item.secondary = { [weak self] in self?.paste(text: value) }
        }
        return item
    }

    // MARK: Regex

    private func regexSection(_ query: TextTools.RegexQuery) -> LauncherSection {
        let title = "Regex"
        guard let subject = query.subject ?? copiedText else {
            return LauncherSection(id: "regex", title: title, items: [
                hintItem("regex-none", "text.magnifyingglass", L("Denemek için bir metin kopyala", "Copy some text to test it on"),
                         subtitle: L("ya da /desen/ yazıp devamına metni yaz", "or type /pattern/ and the text after it")),
            ])
        }
        let source = query.subject == nil ? L("panodaki metinde", "in the copied text") : L("yazılan metinde", "in the typed text")
        switch TextTools.runRegex(query, on: subject) {
        case .invalid:
            return LauncherSection(id: "regex", title: title, items: [
                hintItem("regex-bad", "exclamationmark.triangle", L("Bu desen geçersiz", "This pattern isn't valid"), subtitle: query.pattern),
            ])
        case .tooSlow:
            return LauncherSection(id: "regex", title: title, items: [
                hintItem("regex-slow", "tortoise", L("Bu desen çok yavaş; durduruldu", "This pattern is too slow; stopped"), subtitle: query.pattern),
            ])
        case .matches(let matches, let total, let replaced):
            var items: [LauncherItem] = []
            if let replaced {
                let item = copying(copyItem("regex-replaced", "arrow.2.squarepath", L("Değiştirilmiş metin", "Replaced text"),
                                                 subtitle: L("\(total) yer değişti, \(source)", "\(total) replaced, \(source)")), replaced)
                items.append(withPreview(item, replaced, [(L("Değişen", "Replaced"), "\(total)")]))
            }
            guard total > 0 else {
                items.append(hintItem("regex-zero", "text.magnifyingglass", L("Eşleşme yok", "No matches"), subtitle: source))
                return LauncherSection(id: "regex", title: title, items: items)
            }
            let all = matches.map(\.text).joined(separator: "\n")
            let listing = matches.map { match in
                let groups = match.groups.enumerated().map { "  $\($0 + 1) = \($1 ?? "—")" }
                return ([L("satır \(match.line): ", "line \(match.line): ") + match.text] + groups).joined(separator: "\n")
            }.joined(separator: "\n")
            if replaced == nil {
                let summary = copying(copyItem("regex-all", "text.magnifyingglass", L("\(total) eşleşme", "\(total) matches"),
                                                    subtitle: L("hepsini kopyala · \(source)", "copy them all · \(source)")), all)
                items.append(withPreview(summary, listing, [(L("Eşleşme", "Matches"), "\(total)")]))
            }
            for (index, match) in matches.prefix(8).enumerated() {
                let groups = match.groups.compactMap { $0 }.joined(separator: " · ")
                let subtitle = L("satır \(match.line)", "line \(match.line)") + (groups.isEmpty ? "" : " · " + groups)
                items.append(copyItem("regex-\(index)", "chevron.right", match.text.isEmpty ? L("(boş eşleşme)", "(empty match)") : match.text, subtitle: subtitle))
            }
            return LauncherSection(id: "regex", title: title, items: items)
        }
    }

    // MARK: Links

    private func linkSection(_ link: String) -> LauncherSection {
        guard let parts = TextTools.urlParts(link) else { return LauncherSection(id: "link", title: L("Bağlantı", "Link"), items: []) }
        var items: [LauncherItem] = []
        if let clean = TextTools.cleanURL(link) {
            let removed = parts.query.count - (TextTools.urlParts(clean)?.query.count ?? 0)
            items.append(copyItem("link-clean", "wand.and.stars", clean,
                                  subtitle: L("Takip parametreleri olmadan · \(removed) silindi", "Without tracking · \(removed) removed")))
        }
        items.append(copyItem("link-host", "globe", parts.host, subtitle: L("Alan adı", "Domain")))
        if parts.path != "/" { items.append(copyItem("link-path", "folder", parts.path, subtitle: L("Yol", "Path"))) }
        for (index, pair) in parts.query.prefix(12).enumerated() {
            var item = copyItem("link-q\(index)", "equal", pair.value.isEmpty ? pair.name : "\(pair.name) = \(pair.value)",
                                subtitle: L("Parametre", "Parameter"))
            item = copying(item, pair.value.isEmpty ? pair.name : pair.value)
            items.append(item)
        }
        if let fragment = parts.fragment, !fragment.isEmpty { items.append(copyItem("link-fragment", "number", "#" + fragment, subtitle: L("Bölüm", "Fragment"))) }
        if let decoded = link.removingPercentEncoding, decoded != link {
            items.append(copyItem("link-decoded", "link", decoded, subtitle: L("Okunur hali", "Decoded")))
        }
        return LauncherSection(id: "link", title: L("Bağlantı", "Link"), items: items)
    }

    // MARK: Comparing

    private func diffSection() -> LauncherSection {
        let title = L("Karşılaştır", "Compare")
        var texts: [String] = []
        for clip in ClipboardHistory.shared.items where clip.kind == .text || clip.kind == .link {
            guard let text = clip.text, !texts.contains(text) else { continue }
            texts.append(text)
            if texts.count == 2 { break }
        }
        guard texts.count == 2 else {
            let history = Prefs.bool(Prefs.clipboardEnabled)
            return LauncherSection(id: "diff", title: title, items: [
                hintItem("diff-none", "doc.on.doc", L("İki metni art arda kopyala", "Copy two texts, one after the other"),
                         subtitle: history ? L("son kopyalanan ikisi karşılaştırılır", "the last two copies are compared")
                                           : L("bunun için pano geçmişi açık olmalı", "this needs the clipboard history on")),
            ])
        }
        var (new, old) = (texts[0], texts[1])
        // Two JSONs are compared by content, so a different key order or spacing isn't a change.
        var note: String?
        if let a = TextTools.jsonObject(old), let b = TextTools.jsonObject(new), a is [String: Any] || a is [Any],
           let prettyA = TextTools.prettyJSON(a), let prettyB = TextTools.prettyJSON(b) {
            (old, new) = (prettyA, prettyB)
            note = L("JSON olarak; anahtar sırası önemsiz", "as JSON; key order ignored")
        }
        if old == new {
            return LauncherSection(id: "diff", title: title, items: [
                hintItem("diff-same", "equal.circle", L("İkisi aynı", "They're the same"), subtitle: note ?? L("son kopyalanan iki metin", "the last two copies")),
            ])
        }
        // One-line texts (hashes, tokens, ids): where they part ways is the answer.
        if !old.contains("\n"), !new.contains("\n"), let at = TextTools.firstDifference(old, new) {
            let item = hintItem("diff-char", "arrow.left.arrow.right", L("\(at). karakterde ayrılıyor", "They differ at character \(at)"),
                                subtitle: L("\(old.count) ve \(new.count) karakter", "\(old.count) and \(new.count) characters"))
            let marker = String(repeating: " ", count: min(at - 1, 400)) + "^"
            return LauncherSection(id: "diff", title: title, items: [withPreview(item, "\(old)\n\(new)\n\(marker)")])
        }
        guard let lines = TextTools.diff(old, new) else {
            return LauncherSection(id: "diff", title: title, items: [
                hintItem("diff-long", "doc.on.doc", L("Metinler burada karşılaştırmak için çok uzun", "Too long to compare here")),
            ])
        }
        let added = lines.filter { $0.kind == .added }.count
        let removed = lines.filter { $0.kind == .removed }.count
        let unified = TextTools.unified(lines)
        let info = [(L("Eklenen", "Added"), "\(added)"), (L("Silinen", "Removed"), "\(removed)")]
        var items = [withPreview(copying(copyItem("diff-all", "arrow.left.arrow.right", L("+\(added) −\(removed) satır", "+\(added) −\(removed) lines"),
                                                       subtitle: note ?? L("eskiden yeniye · farkı kopyala", "older to newer · copy the diff")), unified),
                                 unified, info)]
        for (index, line) in lines.filter({ $0.kind != .same }).prefix(10).enumerated() {
            let item = copyItem("diff-\(index)", line.kind == .added ? "plus" : "minus", line.text.isEmpty ? L("(boş satır)", "(empty line)") : line.text,
                                subtitle: line.kind == .added ? L("eklendi · satır \(line.number)", "added · line \(line.number)")
                                                              : L("silindi · satır \(line.number)", "removed · line \(line.number)"))
            items.append(withPreview(item, unified, info))
        }
        return LauncherSection(id: "diff", title: title, items: items)
    }
}
