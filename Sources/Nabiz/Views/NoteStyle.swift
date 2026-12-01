// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import UniformTypeIdentifiers

/// What the note editor draws itself, found while styling: character ranges, turned into places at draw time.
struct NoteDecor {
    var rules: [NSRange] = []
    var quotes: [NSRange] = []
    var codeBlocks: [NSRange] = []
    /// A table's hidden |---| row, and the whole table.
    var tableRules: [(separator: NSRange, table: NSRange)] = []
    var images: [(line: NSRange, image: NSImage, size: CGSize)] = []
}

/// The note's Markdown, shown as it reads: the text stays plain (that is what's saved), and only its look changes.
/// Away from the cursor the marks step aside (`**`, `#`, `>`, `[`…`](…)`, fences, a table's |---| row); on the
/// cursor's line they come back so they can be edited. Tables line up in columns, `---` is a rule, ``` blocks sit on
/// a tinted panel, and `![](…)` lines show their picture under them.
extension NoteTextView {
    private enum Pattern {
        static let heading = try? NSRegularExpression(pattern: #"^(#{1,6})( +)\S.*$"#, options: .anchorsMatchLines)
        static let checklist = try? NSRegularExpression(pattern: #"^([ \t]*[-*•] )\[([ xX])\]( .*)?$"#, options: .anchorsMatchLines)
        static let bullet = try? NSRegularExpression(pattern: #"^[ \t]*([-*•+]|\d{1,4}[.)]) (?!\[[ xX]\])"#, options: .anchorsMatchLines)
        static let quote = try? NSRegularExpression(pattern: #"^(> ?)(.*)$"#, options: .anchorsMatchLines)
        static let rule = try? NSRegularExpression(pattern: #"^ {0,3}([-*_])(?: *\1){2,} *$"#, options: .anchorsMatchLines)
        static let fence = try? NSRegularExpression(pattern: #"^ {0,3}(```|~~~).*$"#, options: .anchorsMatchLines)
        static let image = try? NSRegularExpression(pattern: #"^[ \t]*!\[([^\]\n]*)\]\(([^)\s]+)(?:\s+"[^"\n]*")?\)[ \t]*$"#, options: .anchorsMatchLines)
        static let link = try? NSRegularExpression(pattern: #"(?<!!)\[([^\]\n]+)\]\(([^)\s]+)(?:\s+"[^"\n]*")?\)"#)
        static let code = try? NSRegularExpression(pattern: #"`[^`\n]+`"#)
        static let bold = try? NSRegularExpression(pattern: #"(\*\*|__)(?=\S)(.+?)(?<=\S)\1"#)
        static let italic = try? NSRegularExpression(pattern: #"(?<![\w*_])([*_])(?=[^\s*_])([^*_\n]+?)(?<=\S)\1(?![\w*_])"#)
        static let strike = try? NSRegularExpression(pattern: #"~~(?=\S)(.+?)(?<=\S)~~"#)
        static let highlight = try? NSRegularExpression(pattern: #"==(?=\S)(.+?)(?<=\S)=="#)
        static let todoMeta = try? NSRegularExpression(pattern: #"📅\s*\d{4}-\d{2}-\d{2}(?:\s+\d{1,2}:\d{2})?|⏫|🔼"#)
        static let separator = try? NSRegularExpression(pattern: #"^\s*\|?\s*:?-+:?\s*(\|\s*:?-+:?\s*)+\|?\s*$"#)
        static let links = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
    }

    /// Re-applies the look from the text; only attributes change, so undo and the cursor are untouched.
    func restyle() {
        guard let storage = textStorage, !restyling else { return }
        restyling = true
        defer { restyling = false }
        let text = string
        let ns = text as NSString
        let all = NSRange(location: 0, length: ns.length)
        let size = Theme.noteText
        let base = Theme.nsFont(size: size)
        let accent = NSColor(Theme.accent)
        let paragraph = NSMutableParagraphStyle()
        paragraph.paragraphSpacing = Theme.Spacing.xs
        paragraph.lineSpacing = 2
        let baseAttributes: [NSAttributedString.Key: Any] = [.font: base, .foregroundColor: NSColor.labelColor, .paragraphStyle: paragraph]
        let focused = window?.firstResponder === self
        let active: NSRange? = focused ? ns.lineRange(for: selectedRange()) : nil
        activeLines = active
        var decor = NoteDecor()

        /// On the cursor's line (or lines of a selection).
        func isActive(_ range: NSRange) -> Bool {
            guard let active else { return false }
            let line = ns.lineRange(for: range)
            if active.length == 0 { return active.location >= line.location && active.location <= NSMaxRange(line) && line.length > 0 }
            return line.location < NSMaxRange(active) && active.location < NSMaxRange(line)
        }
        /// A mark: quiet on the cursor's line, gone elsewhere.
        func mark(_ range: NSRange, hide: Bool) {
            guard range.length > 0 else { return }
            if hide {
                storage.addAttributes([.font: NSFont.systemFont(ofSize: 0.01), .foregroundColor: NSColor.clear], range: range)
            } else {
                storage.addAttribute(.foregroundColor, value: NSColor.tertiaryLabelColor, range: range)
            }
        }
        /// The line without its newline.
        func content(_ line: NSRange) -> NSRange {
            var range = line
            while range.length > 0, "\n\r".contains(ns.substring(with: NSRange(location: NSMaxRange(range) - 1, length: 1))) { range.length -= 1 }
            return range
        }
        func style(_ line: NSRange, _ change: (NSMutableParagraphStyle) -> Void) {
            let style = (paragraph.mutableCopy() as? NSMutableParagraphStyle) ?? NSMutableParagraphStyle()
            change(style)
            storage.addAttribute(.paragraphStyle, value: style, range: line)
        }

        storage.beginEditing()
        storage.setAttributes(baseAttributes, range: all)

        // Code blocks first: nothing inside them is Markdown.
        var code: [NSRange] = []
        var open: NSRange?
        for match in Pattern.fence?.matches(in: text, range: all) ?? [] {
            let line = ns.lineRange(for: match.range)
            if let start = open {
                code.append(NSRange(location: start.location, length: NSMaxRange(line) - start.location))
                open = nil
            } else {
                open = line
            }
        }
        if let start = open { code.append(NSRange(location: start.location, length: ns.length - start.location)) }
        func inCode(_ range: NSRange) -> Bool { code.contains { NSIntersectionRange($0, range).length > 0 || ($0.location <= range.location && range.location < NSMaxRange($0)) } }
        let mono = NSFont.monospacedSystemFont(ofSize: size - 1, weight: .regular)
        for block in code {
            storage.addAttribute(.font, value: mono, range: block)
            let blockActive = isActive(block) || (active.map { NSIntersectionRange($0, block).length > 0 } ?? false)
            for match in Pattern.fence?.matches(in: text, range: block) ?? [] {
                let line = content(ns.lineRange(for: match.range))
                if blockActive {
                    mark(line, hide: false)
                } else {
                    mark(line, hide: true)
                    style(ns.lineRange(for: match.range)) { $0.minimumLineHeight = 6; $0.maximumLineHeight = 6; $0.paragraphSpacing = 0 }
                }
            }
            decor.codeBlocks.append(content(block))
        }

        func matches(_ pattern: NSRegularExpression?) -> [NSTextCheckingResult] {
            (pattern?.matches(in: text, range: all) ?? []).filter { !inCode($0.range) }
        }

        for match in matches(Pattern.heading) {
            let level = match.range(at: 1).length
            let fontSize = level == 1 ? Theme.noteHeading : level == 2 ? Theme.noteSubheading : size
            storage.addAttribute(.font, value: Theme.nsFont(size: fontSize, weight: level == 1 ? .bold : .semibold), range: match.range)
            if level >= 4 { storage.addAttribute(.foregroundColor, value: NSColor.secondaryLabelColor, range: match.range) }
            mark(NSRange(location: match.range(at: 1).location, length: match.range(at: 1).length + match.range(at: 2).length),
                 hide: !isActive(match.range))
        }
        for match in matches(Pattern.checklist) {
            let box = NSRange(location: match.range(at: 2).location - 1, length: 3)
            let ticked = ns.substring(with: match.range(at: 2)) != " "
            storage.addAttribute(.foregroundColor, value: NSColor.tertiaryLabelColor, range: match.range(at: 1))
            storage.addAttributes([.foregroundColor: ticked ? accent : NSColor.secondaryLabelColor,
                                   .font: Theme.nsFont(size: size, weight: .semibold),
                                   .cursor: NSCursor.pointingHand], range: box)
            if ticked, match.range(at: 3).length > 1 {
                // From the first letter, not the space after the box.
                let item = NSRange(location: match.range(at: 3).location + 1, length: match.range(at: 3).length - 1)
                storage.addAttributes([.strikethroughStyle: NSUnderlineStyle.single.rawValue,
                                       .foregroundColor: NSColor.secondaryLabelColor], range: item)
            }
        }
        for match in matches(Pattern.bullet) {
            storage.addAttribute(.foregroundColor, value: accent, range: match.range(at: 1))
        }
        for match in matches(Pattern.quote) {
            let line = ns.lineRange(for: match.range)
            storage.addAttribute(.foregroundColor, value: NSColor.secondaryLabelColor, range: match.range(at: 2))
            mark(match.range(at: 1), hide: !isActive(match.range))
            style(line) { $0.firstLineHeadIndent = 14; $0.headIndent = 14 }
            decor.quotes.append(content(line))
        }
        for match in matches(Pattern.rule) {
            let line = ns.lineRange(for: match.range)
            // Under a line of text, "---" makes that line a heading in Markdown; a list's "- - -" too: leave those.
            if isActive(match.range) {
                mark(match.range, hide: false)
            } else {
                mark(match.range, hide: true)
                style(line) { $0.minimumLineHeight = size + 8; $0.maximumLineHeight = size + 8 }
                decor.rules.append(match.range)
            }
        }

        // Inline: code spans first, then the rest outside them.
        var spans: [NSRange] = []
        for match in matches(Pattern.code) {
            spans.append(match.range)
            storage.addAttributes([.font: mono, .backgroundColor: NSColor.quaternaryLabelColor], range: match.range)
            let hide = !isActive(match.range)
            mark(NSRange(location: match.range.location, length: 1), hide: hide)
            mark(NSRange(location: NSMaxRange(match.range) - 1, length: 1), hide: hide)
        }
        func inSpan(_ range: NSRange) -> Bool { spans.contains { NSIntersectionRange($0, range).length > 0 } }

        var linked: [NSRange] = []
        for match in matches(Pattern.link) where !inSpan(match.range) {
            linked.append(match.range)
            let label = match.range(at: 1)
            let target = ns.substring(with: match.range(at: 2))
            if let url = NoteImages.url(target) {
                storage.addAttributes([.link: url, .cursor: NSCursor.pointingHand, .toolTip: target], range: label)
            }
            let hide = !isActive(match.range)
            mark(NSRange(location: match.range.location, length: 1), hide: hide)
            mark(NSRange(location: NSMaxRange(label), length: NSMaxRange(match.range) - NSMaxRange(label)), hide: hide)
        }
        for match in matches(Pattern.bold) where !inSpan(match.range) {
            let font = storage.attribute(.font, at: match.range(at: 2).location, effectiveRange: nil) as? NSFont ?? base
            storage.addAttribute(.font, value: NSFontManager.shared.convert(font, toHaveTrait: .boldFontMask), range: match.range(at: 2))
            let hide = !isActive(match.range)
            mark(match.range(at: 1), hide: hide)
            mark(NSRange(location: NSMaxRange(match.range) - 2, length: 2), hide: hide)
        }
        for match in matches(Pattern.italic) where !inSpan(match.range) {
            let font = storage.attribute(.font, at: match.range(at: 2).location, effectiveRange: nil) as? NSFont ?? base
            storage.addAttribute(.font, value: NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask), range: match.range(at: 2))
            let hide = !isActive(match.range)
            mark(match.range(at: 1), hide: hide)
            mark(NSRange(location: NSMaxRange(match.range) - 1, length: 1), hide: hide)
        }
        for match in matches(Pattern.strike) where !inSpan(match.range) {
            storage.addAttributes([.strikethroughStyle: NSUnderlineStyle.single.rawValue, .foregroundColor: NSColor.secondaryLabelColor],
                                  range: match.range(at: 1))
            let hide = !isActive(match.range)
            mark(NSRange(location: match.range.location, length: 2), hide: hide)
            mark(NSRange(location: NSMaxRange(match.range) - 2, length: 2), hide: hide)
        }
        for match in matches(Pattern.highlight) where !inSpan(match.range) {
            storage.addAttribute(.backgroundColor, value: accent.withAlphaComponent(0.22), range: match.range(at: 1))
            let hide = !isActive(match.range)
            mark(NSRange(location: match.range.location, length: 2), hide: hide)
            mark(NSRange(location: NSMaxRange(match.range) - 2, length: 2), hide: hide)
        }
        for match in Pattern.links?.matches(in: text, range: all) ?? [] where !inCode(match.range) && !inSpan(match.range) {
            guard !linked.contains(where: { NSIntersectionRange($0, match.range).length > 0 }), let url = match.url else { continue }
            storage.addAttributes([.link: url, .cursor: NSCursor.pointingHand], range: match.range)
        }
        // A to-do's date and priority (📅 2026-12-01 15:00, ⏫, 🔼): small and quiet, so the words lead.
        for match in matches(Pattern.todoMeta) {
            storage.addAttributes([.font: Theme.nsFont(size: size - 3), .foregroundColor: NSColor.secondaryLabelColor], range: match.range)
        }

        // Pictures on a line of their own, under that line.
        let width = max(min((textContainer?.size.width ?? 480) - 2 * (textContainer?.lineFragmentPadding ?? 5), 480), 80)
        for match in matches(Pattern.image) {
            let line = ns.lineRange(for: match.range)
            let source = ns.substring(with: match.range(at: 2))
            guard let image = NoteImages.image(source, then: { [weak self] in self?.restyle() }) else {
                storage.addAttribute(.foregroundColor, value: NSColor.secondaryLabelColor, range: match.range)
                continue
            }
            let scale = min(1, width / max(image.size.width, 1), 320 / max(image.size.height, 1))
            let fitted = CGSize(width: image.size.width * scale, height: image.size.height * scale)
            let hide = !isActive(match.range)
            if hide {
                mark(content(line), hide: true)
                style(line) { $0.minimumLineHeight = 2; $0.maximumLineHeight = 2; $0.paragraphSpacing = fitted.height + 10 }
            } else {
                storage.addAttribute(.foregroundColor, value: NSColor.tertiaryLabelColor, range: match.range)
                style(line) { $0.paragraphSpacing = fitted.height + 10 }
            }
            decor.images.append((content(line), image, fitted))
        }

        // Tables last, once their cells have their fonts: columns lined up by widening each cell to its column's width.
        tables(storage: storage, ns: ns, code: code, isActive: isActive, mark: mark, style: style, decor: &decor)

        storage.endEditing()
        typingAttributes = baseAttributes
        linkTextAttributes = [.foregroundColor: accent, .underlineStyle: NSUnderlineStyle.single.rawValue]
        self.decor = decor
        needsDisplay = true
    }

    // MARK: Tables

    private func tables(storage: NSTextStorage, ns: NSString, code: [NSRange], isActive: (NSRange) -> Bool,
                        mark: (NSRange, Bool) -> Void, style: (NSRange, (NSMutableParagraphStyle) -> Void) -> Void, decor: inout NoteDecor) {
        // The lines, with where each starts.
        var lines: [NSRange] = []
        var location = 0
        while location < ns.length {
            let line = ns.lineRange(for: NSRange(location: location, length: 0))
            lines.append(line)
            location = NSMaxRange(line)
        }
        func body(_ line: NSRange) -> String { ns.substring(with: line).trimmingCharacters(in: .newlines) }
        func inCode(_ line: NSRange) -> Bool { code.contains { NSIntersectionRange($0, line).length > 0 } }

        var index = 0
        while index + 1 < lines.count {
            let head = body(lines[index]), separator = body(lines[index + 1])
            guard head.contains("|"), !inCode(lines[index]),
                  Pattern.separator?.firstMatch(in: separator, range: NSRange(location: 0, length: (separator as NSString).length)) != nil else {
                index += 1
                continue
            }
            var rows = [lines[index]]
            var next = index + 2
            while next < lines.count, body(lines[next]).contains("|"), !body(lines[next]).trimmingCharacters(in: .whitespaces).isEmpty {
                rows.append(lines[next])
                next += 1
            }
            let table = NSRange(location: lines[index].location, length: NSMaxRange(lines[next - 1]) - lines[index].location)
            let tableActive = (index..<next).contains { isActive(lines[$0]) }
            let separatorLine = lines[index + 1]

            // Each row's cells, between its pipes.
            let cells: [[NSRange]] = rows.map { row in
                let text = body(row) as NSString
                var pipes: [Int] = []
                for offset in 0..<text.length where text.character(at: offset) == 0x7C {
                    if offset > 0 && text.character(at: offset - 1) == 0x5C { continue }
                    pipes.append(row.location + offset)
                }
                let trimmed = (text as String).trimmingCharacters(in: .whitespaces)
                if !trimmed.hasPrefix("|") { pipes.insert(row.location - 1, at: 0) }
                if !trimmed.hasSuffix("|") { pipes.append(row.location + text.length) }
                for pipe in pipes where pipe >= row.location && pipe < row.location + text.length {
                    storage.addAttribute(.foregroundColor, value: NSColor.tertiaryLabelColor, range: NSRange(location: pipe, length: 1))
                }
                return zip(pipes, pipes.dropFirst()).map { NSRange(location: $0 + 1, length: $1 - $0 - 1) }
            }
            // The header in bold.
            for cell in cells.first ?? [] where cell.length > 0 {
                let font = storage.attribute(.font, at: cell.location, effectiveRange: nil) as? NSFont ?? Theme.nsFont(size: Theme.noteText)
                storage.addAttribute(.font, value: NSFontManager.shared.convert(font, toHaveTrait: .boldFontMask), range: cell)
            }
            // Widths, then each cell made as wide as its column.
            let widths = cells.map { $0.map { $0.length > 0 ? storage.attributedSubstring(from: $0).size().width : 0 } }
            let columns = widths.map(\.count).max() ?? 0
            let column = (0..<columns).map { col in widths.compactMap { col < $0.count ? $0[col] : nil }.max() ?? 0 }
            for (row, rowCells) in cells.enumerated() {
                for (col, cell) in rowCells.enumerated() {
                    let extra = column[col] - widths[row][col]
                    guard extra > 0.5 else { continue }
                    // After the cell's last character, or after the pipe before an empty cell.
                    let at = cell.length > 0 ? NSMaxRange(cell) - 1 : cell.location - 1
                    guard at >= 0, at < ns.length else { continue }
                    storage.addAttribute(.kern, value: extra, range: NSRange(location: at, length: 1))
                }
            }
            let separatorText = NSRange(location: separatorLine.location, length: (body(separatorLine) as NSString).length)
            if tableActive {
                mark(separatorText, false)
            } else {
                mark(separatorText, true)
                style(separatorLine) { $0.minimumLineHeight = 8; $0.maximumLineHeight = 8; $0.paragraphSpacing = 0 }
                decor.tableRules.append((separatorText, table))
            }
            index = next
        }
    }

    // MARK: Drawing

    func drawDecor() {
        guard let layout = layoutManager, let container = textContainer, let length = textStorage?.length, length > 0 else { return }
        let origin = textContainerOrigin
        let padding = container.lineFragmentPadding
        let left = origin.x + padding
        let right = origin.x + container.size.width - padding

        func glyphs(_ range: NSRange) -> NSRange? {
            guard range.location < length else { return nil }
            let clipped = NSRange(location: range.location, length: max(min(range.length, length - range.location), 1))
            let glyphs = layout.glyphRange(forCharacterRange: clipped, actualCharacterRange: nil)
            return glyphs.location < layout.numberOfGlyphs ? glyphs : nil
        }
        func used(_ range: NSRange) -> NSRect? {
            guard let glyphs = glyphs(range) else { return nil }
            return layout.lineFragmentUsedRect(forGlyphAt: glyphs.location, effectiveRange: nil).offsetBy(dx: origin.x, dy: origin.y)
        }
        func bounds(_ range: NSRange) -> NSRect? {
            guard let glyphs = glyphs(range) else { return nil }
            return layout.boundingRect(forGlyphRange: glyphs, in: container).offsetBy(dx: origin.x, dy: origin.y)
        }

        for block in decor.codeBlocks {
            guard let rect = bounds(block) else { continue }
            let panel = NSRect(x: left - 6, y: rect.minY - 2, width: right - left + 12, height: rect.height + 4)
            NSColor.labelColor.withAlphaComponent(0.06).setFill()
            NSBezierPath(roundedRect: panel, xRadius: 6, yRadius: 6).fill()
        }
        for quote in decor.quotes {
            guard let rect = used(quote) else { continue }
            NSColor.tertiaryLabelColor.setFill()
            NSBezierPath(roundedRect: NSRect(x: left, y: rect.minY, width: 3, height: rect.height), xRadius: 1.5, yRadius: 1.5).fill()
        }
        NSColor.separatorColor.setFill()
        for rule in decor.rules {
            guard let rect = used(rule) else { continue }
            NSRect(x: left, y: rect.midY.rounded(), width: right - left, height: 1).fill()
        }
        for (separator, table) in decor.tableRules {
            guard let rect = used(separator), let glyphs = glyphs(table) else { continue }
            // As wide as the table's longest row.
            var widest = left + 40
            layout.enumerateLineFragments(forGlyphRange: glyphs) { _, usedRect, _, _, _ in
                widest = max(widest, usedRect.maxX + origin.x)
            }
            NSRect(x: left, y: rect.midY.rounded(), width: widest - left, height: 1).fill()
        }
        for (line, image, size) in decor.images {
            guard let rect = used(line) else { continue }
            let frame = NSRect(x: left, y: rect.maxY + 4, width: size.width, height: size.height)
            NSGraphicsContext.saveGraphicsState()
            NSBezierPath(roundedRect: frame, xRadius: 6, yRadius: 6).addClip()
            image.draw(in: frame, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high.rawValue])
            NSGraphicsContext.restoreGraphicsState()
        }
    }

    // MARK: Images in

    /// Pictures pasted or dropped become files in Nabız's note images folder and a `![](images/…)` line each.
    func pasteImages(from pasteboard: NSPasteboard, at range: NSRange) -> Bool {
        var images: [NSImage] = []
        if let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] {
            images = urls.filter { (UTType(filenameExtension: $0.pathExtension)?.conforms(to: .image)) ?? false }.compactMap { NSImage(contentsOf: $0) }
            // Files that aren't pictures: the usual drop.
            if images.isEmpty && !urls.isEmpty { return false }
        }
        if images.isEmpty, pasteboard.string(forType: .string) == nil,
           pasteboard.canReadItem(withDataConformingToTypes: [UTType.png.identifier, UTType.tiff.identifier, UTType.jpeg.identifier]),
           let image = NSImage(pasteboard: pasteboard) {
            images = [image]
        }
        let lines = images.compactMap(NoteImages.save).map { "![](\($0))" }
        guard !lines.isEmpty else { return false }
        let ns = string as NSString
        let atLineStart = range.location == 0 || ns.substring(with: NSRange(location: range.location - 1, length: 1)) == "\n"
        let insertion = (atLineStart ? "" : "\n") + lines.joined(separator: "\n") + "\n"
        insertText(insertion, replacementRange: range)
        return true
    }
}

/// Pictures in notes: kept in Application Support/Nabiz/NoteImages and written as `images/<name>.png`; files by path
/// and pictures on the web load too, off the main thread, no bigger than a note shows them, and a limited number are
/// kept in memory.
@MainActor
enum NoteImages {
    private static let cache: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.totalCostLimit = 96 << 20
        return cache
    }()
    private static var loading: Set<String> = []
    private static var failed: Set<String> = []

    static var folder: URL {
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Nabiz/NoteImages", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    /// Where a link or picture in a note points.
    static func url(_ source: String) -> URL? {
        let source = source.removingPercentEncoding ?? source
        if source.hasPrefix("images/") { return folder.appendingPathComponent(String(source.dropFirst(7))) }
        if source.hasPrefix("/") { return URL(fileURLWithPath: source) }
        if source.hasPrefix("~/") { return URL(fileURLWithPath: (source as NSString).expandingTildeInPath) }
        if let url = URL(string: source), url.scheme != nil { return url }
        // "example.com/page": the web.
        if source.contains("."), !source.contains(" ") { return URL(string: "https://" + source) }
        return nil
    }

    /// The picture, now if it's at hand; a web picture is fetched once and `then` runs when it's here.
    static func image(_ source: String, then: @escaping @MainActor () -> Void) -> NSImage? {
        if let image = cache.object(forKey: source as NSString) { return image }
        guard !failed.contains(source), let url = url(source), !loading.contains(source) else { return nil }
        guard url.isFileURL || ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { return nil }
        loading.insert(source)
        Task {
            let data: Data? = url.isFileURL
                ? await Task.detached(priority: .userInitiated) { try? Data(contentsOf: url) }.value
                : try? await URLSession.shared.data(from: url).0
            let picture = await Task.detached(priority: .userInitiated) { data.flatMap(Self.fitted) }.value
            loading.remove(source)
            guard let picture else { failed.insert(source); return }
            let image = NSImage(cgImage: picture.image, size: picture.size)
            cache.setObject(image, forKey: source as NSString, cost: picture.image.bytesPerRow * picture.image.height)
            then()
        }
        return nil
    }

    /// The picture at most 1,200 pixels across (a note shows it 480 points wide at most), with its size in points.
    nonisolated private static func fitted(_ data: Data) -> (image: CGImage, size: CGSize)? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              var width = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.doubleValue,
              var height = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.doubleValue, width > 0, height > 0 else { return nil }
        if (properties[kCGImagePropertyOrientation] as? NSNumber).map({ $0.intValue >= 5 }) == true { swap(&width, &height) }
        let dpi = (properties[kCGImagePropertyDPIWidth] as? NSNumber)?.doubleValue ?? 72
        let points = 72 / max(dpi, 1)
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: Int(min(max(width, height), 1200)),
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return (image, CGSize(width: width * points, height: height * points))
    }

    /// Saves a picture as PNG and returns how a note refers to it.
    static func save(_ image: NSImage) -> String? {
        guard let tiff = image.tiffRepresentation, let bitmap = NSBitmapImageRep(data: tiff),
              let png = bitmap.representation(using: .png, properties: [:]) else { return nil }
        let name = UUID().uuidString.prefix(8).lowercased() + ".png"
        do {
            try png.write(to: folder.appendingPathComponent(name), options: .atomic)
        } catch {
            return nil
        }
        return "images/" + name
    }
}
