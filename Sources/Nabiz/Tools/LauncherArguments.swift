// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit

/// A quicklink, script or snippet waiting for what to search or fill in. The field shows its name as a token and the
/// text typed is the query: "gh" + Tab (or Space) → "GitHub │ nabiz" → ↩ searches GitHub.
struct LauncherArgument {
    enum Target {
        case quicklink(Quicklink)
        case script(Extensions.Script)
        /// A snippet with {argument} placeholders, asked one at a time before it is pasted.
        case snippet(Snippet)
        /// PDFs and pictures handed over (Finder's Services menu, the file shelf, a copied file): the text picks a tool.
        case files([URL])
    }

    let target: Target
    /// A script's or snippet's values filled so far; it asks for them one at a time.
    var values: [String] = []

    var title: String {
        switch target {
        case .quicklink(let link): link.name
        case .script(let script): script.title
        case .snippet(let snippet): snippet.name
        case .files(let urls): FileTools.Selection(urls).title
        }
    }

    /// How many values are asked for in all.
    var count: Int {
        switch target {
        case .quicklink, .files: 1
        case .script(let script): script.arguments.count
        case .snippet(let snippet): snippet.arguments.count
        }
    }

    var placeholder: String {
        switch target {
        case .quicklink(let link): return L("\(link.name) içinde ara…", "Search \(link.name)…")
        case .script(let script):
            let argument = script.arguments.indices.contains(values.count) ? script.arguments[values.count] : nil
            let name = argument?.placeholder ?? L("Değer \(values.count + 1)", "Value \(values.count + 1)")
            return argument?.optional == true ? L("\(name) (isteğe bağlı)", "\(name) (optional)") : name
        case .snippet(let snippet):
            let arguments = snippet.arguments
            let argument = arguments.indices.contains(values.count) ? arguments[values.count] : nil
            let name = argument?.name ?? L("Değer \(values.count + 1)", "Value \(values.count + 1)")
            guard let fallback = argument?.defaultValue, !fallback.isEmpty else { return name }
            return L("\(name) (boşsa \(fallback))", "\(name) (or \(fallback))")
        case .files:
            return L("Ne yapılsın? 1-3 ya da %50 de yazılır", "What to do? Or type 1-3 or 50%")
        }
    }

    /// The value being typed may be left empty: the script marks it optional, or the snippet gives a default.
    var currentIsOptional: Bool {
        switch target {
        case .quicklink: return false
        case .files: return true
        case .script(let script):
            return script.arguments.indices.contains(values.count) && script.arguments[values.count].optional == true
        case .snippet(let snippet):
            let arguments = snippet.arguments
            return arguments.indices.contains(values.count) && arguments[values.count].defaultValue != nil
        }
    }

    /// The value being typed is the last one asked for.
    var isLast: Bool {
        switch target {
        case .quicklink, .files: return true
        default: break
        }
        return values.count + 1 >= count
    }
}

extension LauncherModel {
    /// "gh " with a space typed right after a quicklink's keyword: that quicklink, to type the search after it.
    /// Not for the translate words, which ask AI instead.
    static func quicklink(forSpaceAfter text: String, in links: [Quicklink], translating: Bool) -> Quicklink? {
        guard text.hasSuffix(" ") else { return nil }
        let keyword = String(text.dropLast())
        guard !keyword.isEmpty, !keyword.contains(where: \.isWhitespace) else { return nil }
        if translating && TranslateQuery.text(in: keyword + " x") != nil { return nil }
        // İ/ı fold like i, so "İŞ" and "iş" are one keyword.
        return links.first { Fuzzy.fold($0.keyword) == Fuzzy.fold(keyword) && $0.takesQuery }
    }

    func enterArgument(_ target: LauncherArgument.Target) {
        paletteOpen = false
        argument = LauncherArgument(target: target)
        text = ""
    }

    /// Back to the normal search; Backspace on an empty quicklink query brings its keyword back to keep editing.
    func leaveArgument(keepKeyword: Bool = false) {
        guard let argument else { return }
        self.argument = nil
        if keepKeyword, case .quicklink(let link) = argument.target { text = link.keyword } else { text = "" }
    }

    /// Tab: a quicklink or script with values to ask for takes the field; in a script, the next value.
    /// Always handled in the lists, so Tab never moves the focus out of the field.
    func tab() -> Bool {
        // In the clipboard list, Tab steps through the kinds instead.
        if mode == .clipboard {
            nextClipFilter()
            return true
        }
        guard mode == .all else { return false }
        if let argument {
            if !argument.isLast { advanceArgument() }
            return true
        }
        let query = Fuzzy.fold(text.trimmingCharacters(in: .whitespaces))
        let links = LauncherStore.shared.quicklinks
        if let link = links.first(where: { Fuzzy.fold($0.keyword) == query && $0.takesQuery }) {
            enterArgument(.quicklink(link))
        } else if let item = selected {
            if let link = links.first(where: { "link:\($0.keyword)" == item.id && $0.takesQuery }) {
                enterArgument(.quicklink(link))
            } else if let script = Extensions.shared.scripts.first(where: { "script:\($0.path)" == item.id && !$0.arguments.isEmpty }) {
                enterArgument(.script(script))
            } else if let snippet = LauncherStore.shared.snippets.first(where: { "snippet:\($0.id)" == item.id && !$0.arguments.isEmpty }) {
                enterArgument(.snippet(snippet))
            }
        }
        return true
    }

    /// The one row shown while a quicklink or script waits for its values.
    func argumentSections(_ argument: LauncherArgument) -> [LauncherSection] {
        let value = text.trimmingCharacters(in: .whitespaces)
        switch argument.target {
        case .quicklink(let link):
            let row = value.isEmpty
                ? LauncherItem(id: "arg:empty", icon: .symbol("magnifyingglass"), title: L("Aranacak şeyi yaz", "Type what to search for"),
                               subtitle: link.name, primaryTitle: L("Ara", "Search"), primary: {}, remember: false)
                : searchItem(link, value)
            return [LauncherSection(id: "argument", title: link.name, items: [row])]
        case .script(let script):
            let filled = (argument.values + [value]).filter { !$0.isEmpty }.joined(separator: " · ")
            let row = LauncherItem(id: "arg:script", icon: script.icon.map { .emoji($0) } ?? .symbol("terminal"), title: script.title,
                                   subtitle: filled.isEmpty ? nil : filled,
                                   accessory: "\(argument.values.count + 1)/\(script.arguments.count)",
                                   primaryTitle: argument.isLast ? L("Çalıştır", "Run") : L("Sonraki", "Next"),
                                   primary: { [weak self] in self?.advanceArgument() }, remember: false)
            return [LauncherSection(id: "argument", title: L("Betik", "Script"), items: [row])]
        case .snippet(let snippet):
            let typed = argument.values + [value]
            // What will be pasted, filled in as far as typed, on one line.
            let preview = snippet.expand(values: typed, selection: selectedText).text
                .split(whereSeparator: \.isNewline).joined(separator: " ")
            var row = LauncherItem(id: "arg:snippet", icon: .symbol("text.quote"), title: snippet.name,
                                   subtitle: preview.isEmpty ? nil : preview,
                                   accessory: "\(argument.values.count + 1)/\(argument.count)",
                                   primaryTitle: argument.isLast ? (Paster.canPaste ? L("Yapıştır", "Paste") : L("Kopyala", "Copy")) : L("Sonraki", "Next"),
                                   primary: { [weak self] in self?.advanceArgument() }, remember: false)
            if argument.isLast {
                row.secondaryTitle = L("Kopyala", "Copy")
                row.secondary = { [weak self] in self?.advanceArgument(copy: true) }
            }
            return [LauncherSection(id: "argument", title: L("Parçacık", "Snippet"), items: [row])]
        case .files(let urls):
            return fileToolSections(FileTools.Selection(urls), query: value)
        }
    }

    /// ↩ in a script's or snippet's value: keep it and ask for the next, or run or paste with all of them.
    /// `copy` (⌘↩ on a snippet's last value) copies instead of pasting.
    func advanceArgument(copy: Bool = false) {
        guard var argument else { return }
        switch argument.target {
        case .quicklink, .files: return
        default: break
        }
        // A value typed for a snippet keeps its spaces; a script's is trimmed, as before.
        let value: String
        if case .snippet = argument.target { value = text } else { value = text.trimmingCharacters(in: .whitespaces) }
        if value.trimmingCharacters(in: .whitespaces).isEmpty, !argument.currentIsOptional {
            NSSound.beep()
            return
        }
        argument.values.append(value)
        guard argument.values.count >= argument.count else {
            self.argument = argument
            text = ""
            return
        }
        switch argument.target {
        case .script(let script): runScript(script, arguments: argument.values)
        case .snippet(let snippet): pasteSnippet(snippet, values: argument.values, copy: copy)
        case .quicklink, .files: break
        }
    }

    /// Fills a snippet in (with the text selected when the launcher opened) and pastes or copies it.
    func pasteSnippet(_ snippet: Snippet, values: [String] = [], copy: Bool = false) {
        let (filled, back) = snippet.expand(values: values, selection: selectedText)
        argument = nil
        if copy {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(filled, forType: .string)
            close()
            Monitor.panelActions.flash(L("Kopyalandı", "Copied"))
        } else {
            paste(text: filled, cursorBack: back)
        }
    }

    /// The launcher stays open with a busy line while the script runs (Esc stops it). Then, by the script's mode:
    /// its output in full inside the launcher, its last line, or (no mode) copied with its first line shown.
    func runScript(_ script: Extensions.Script, arguments: [String] = []) {
        // Silent: out of the way at once; the last line still shows when it ends.
        if script.mode == .silent {
            argument = nil
            close()
        }
        Extensions.shared.run(script, arguments: arguments) { [weak self] status, output in
            guard let self else { return }
            argument = nil
            switch script.mode {
            case .fullOutput:
                // Run from its own shortcut, the launcher may be closed: open it to show the output.
                if !LauncherPanel.shared.isVisible { LauncherPanel.shared.show(.all) }
                text = ""
                scriptOutput = ScriptOutput(title: script.title, text: output, status: status)
            case .compact, .silent:
                close()
                Extensions.reportLastLine(script, status: status, output: output)
            case .inline, nil:
                close()
                Extensions.report(script, status: status, output: output)
            }
        }
    }

    /// ↩ or the Copy button on a script's output: copied, and the launcher closes.
    func copyScriptOutput() {
        guard let scriptOutput else { return }
        ClipboardHistory.shared.writeOwn(scriptOutput.text)
        self.scriptOutput = nil
        close()
        Monitor.panelActions.flash(L("Kopyalandı", "Copied"))
    }
}
