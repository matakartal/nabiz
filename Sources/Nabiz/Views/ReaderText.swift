// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import SwiftUI

/// One run of verses on a reading page: a chapter's verses, with its name above them where a page has several.
struct ReaderSection: Equatable {
    /// The chapter's index in `Book.chapters`.
    var chapter: Int
    var title: String?
    var detail: String?
    var verses: [Book.Verse]
}

/// A quote's verses, tinted on the page.
struct ReaderHighlight: Equatable {
    var chapter: Int
    var verses: ClosedRange<Int>
}

/// A verse to bring into view once the page is laid out, this far down the window (0 the top, 0.5 the middle).
struct ReaderScrollTarget: Equatable {
    var chapter: Int
    var verse: Int
    var anchor: CGFloat
    /// How far below the verse's first line the window's top was, to put it back exactly.
    var shift: CGFloat = 0
    /// Told apart from the last time the same verse was asked for, so it is gone to again.
    var nonce = 0
}

/// Where one verse sits in a page's text: its number and words (`range`), and the words alone (`words`). An Arabic
/// verse's `range` starts at the Arabic, above its translation.
struct ReaderVerseSpan: Equatable, Sendable {
    let chapter: Int
    let verse: Int
    let range: NSRange
    let words: NSRange
    /// The verse's Arabic, when it is shown.
    var arabic: NSRange? = nil
}

/// A page's verses as one text, and where each verse is in it.
struct ReaderPageText {
    let text: NSAttributedString
    let spans: [ReaderVerseSpan]
    /// Where each of your marks covers words on the page.
    var marks: [UUID: [NSRange]] = [:]

    static var empty: ReaderPageText { ReaderPageText(text: NSAttributedString(), spans: []) }

    /// Your marks touching a range of the page.
    func marks(touching range: NSRange) -> Set<UUID> {
        Set(marks.filter { $0.value.contains { NSIntersectionRange($0, range).length > 0 || NSLocationInRange(range.location, $0) } }.keys)
    }

    /// The verse a character belongs to; on a heading or a footnote the verse after it, past the end the last one.
    func span(at index: Int) -> ReaderVerseSpan? {
        guard !spans.isEmpty else { return nil }
        var low = 0, high = spans.count
        while low < high {
            let middle = (low + high) / 2
            if NSMaxRange(spans[middle].range) <= index { low = middle + 1 } else { high = middle }
        }
        return spans[min(low, spans.count - 1)]
    }

    func span(chapter: Int, verse: Int) -> ReaderVerseSpan? {
        spans.first { $0.chapter == chapter && $0.verse == verse }
    }

    /// The verse a line stands for: the first one starting on it; else the one it is the middle of (a long verse);
    /// else, on a heading or a footnote, the next one.
    static func top(of line: NSRange, in spans: [ReaderVerseSpan]) -> ReaderVerseSpan? {
        let end = max(NSMaxRange(line), line.location + 1)
        let next = spans.first { $0.range.location >= line.location }
        if let next, next.range.location < end { return next }
        if let current = spans.last(where: { $0.range.location < line.location }), NSMaxRange(current.range) > line.location { return current }
        return next ?? spans.last
    }
}

// MARK: - Laying out the text

/// Lays verses out as the page shows them: flowing paragraphs with small raised numbers, the translator's footnotes
/// under their paragraph behind a thin line, and with the Arabic shown each verse on its own, the Arabic first.
/// Each verse number is a link that selects its verse.
@MainActor
enum ReaderComposer {
    nonisolated static let verseScheme = "nabiz-verse"
    nonisolated static let noteScheme = "nabiz-note"

    static func compose(_ sections: [ReaderSection], size: CGFloat, highlight: ReaderHighlight?, original: Book?,
                        marks: [PlacedMark] = [], bookmarks: Set<ReaderVerse> = [], serif: Bool = false,
                        roomy: Bool = false) -> ReaderPageText {
        var builder = Builder(size: size)
        builder.marks = marks
        builder.bookmarks = bookmarks
        builder.serif = serif
        builder.roomy = roomy
        for section in sections {
            if let title = section.title {
                builder.heading(title, detail: section.detail)
            }
            let tinted = highlight?.chapter == section.chapter ? highlight?.verses : nil
            if let original, original.chapters.indices.contains(section.chapter) {
                let arabic = original.chapters[section.chapter].verses
                for verse in section.verses {
                    builder.arabicVerse(verse, arabic: arabic.first { $0.n == verse.n }?.t, chapter: section.chapter,
                                        tinted: tinted?.contains(verse.n) == true)
                }
            } else {
                for group in paragraphs(section.verses) {
                    builder.paragraph(group, chapter: section.chapter, tinted: tinted)
                }
            }
        }
        return builder.finish()
    }

    /// Verses grouped into paragraphs of about 700 characters, never splitting a verse.
    static func paragraphs(_ verses: [Book.Verse]) -> [[Book.Verse]] {
        var result: [[Book.Verse]] = []
        var current: [Book.Verse] = []
        var length = 0
        for verse in verses {
            current.append(verse)
            length += verse.t.count
            if length >= 700 || current.count >= 6 {
                result.append(current)
                current = []
                length = 0
            }
        }
        if !current.isEmpty { result.append(current) }
        return result
    }

    /// A verse's words as the page shows them: some published texts carry double spaces, and one is enough.
    nonisolated static func words(_ verse: Book.Verse) -> String {
        verse.t.split(separator: " ", omittingEmptySubsequences: true).joined(separator: " ")
    }

    /// The verse number in Arabic digits inside the end-of-verse marks, as printed in a mushaf: ﴿٢٥٥﴾.
    nonisolated static func arabicNumber(_ number: Int) -> String {
        let digits = String(number).compactMap { digit -> Character? in
            guard let value = digit.wholeNumberValue, let arabic = UnicodeScalar(0x0660 + value) else { return nil }
            return Character(arabic)
        }
        return "\u{FD3F}\(String(digits))\u{FD3E}"
    }

    /// `color` at `alpha`, still following light and dark.
    static func faded(_ color: NSColor, _ alpha: CGFloat) -> NSColor {
        NSColor(name: nil) { appearance in
            var resolved = color
            appearance.performAsCurrentDrawingAppearance { resolved = color.usingColorSpace(.sRGB) ?? color }
            return resolved.withAlphaComponent(alpha)
        }
    }

    /// Builds the text paragraph by paragraph. Each paragraph gets the space above it from what came before, the way
    /// the page's stacks spaced them, so nothing below the last line adds a gap.
    @MainActor private struct Builder {
        let size: CGFloat
        let text = NSMutableAttributedString()
        var spans: [ReaderVerseSpan] = []
        /// What the last paragraph was, for the space above the next.
        var last: Kind?
        var marks: [PlacedMark] = []

        enum Kind { case heading, body, footnote, arabic, translation, note }

        let color = NSColor(Theme.text)
        let muted = NSColor(Theme.textMuted)
        let hairline = NSColor(Theme.hairline)
        let tint = ReaderComposer.faded(NSColor(Theme.accent), 0.16)

        var bookmarks: Set<ReaderVerse> = []
        /// A book's typeface (New York) for the verses instead of the app's.
        var serif = false
        /// More room between lines.
        var roomy = false

        init(size: CGFloat) { self.size = size }

        /// The verses' font: the app's typeface, or the book face.
        func font(_ size: CGFloat, weight: NSFont.Weight = .regular) -> NSFont {
            guard serif else { return Theme.nsFont(size: size, weight: weight) }
            let base = NSFont.systemFont(ofSize: size, weight: weight)
            return base.fontDescriptor.withDesign(.serif).flatMap { NSFont(descriptor: $0, size: size) } ?? base
        }

        /// Line spacing for a size, wider when roomy.
        func spacing(_ factor: CGFloat) -> CGFloat { size * factor * (roomy ? 1.8 : 1) }

        var bodyFont: NSFont { font(size) }

        mutating func heading(_ title: String, detail: String?) {
            let line = NSMutableAttributedString(string: title, attributes: [
                .font: Theme.nsFont(size: Theme.chatText * 1.2, weight: .semibold), .foregroundColor: color,
            ])
            if let detail {
                line.append(NSAttributedString(string: "  " + detail, attributes: [
                    .font: Theme.nsFont(size: Theme.bodySize), .foregroundColor: muted,
                ]))
            }
            append(line, kind: .heading, style: style())
        }

        /// Verses flowing as one paragraph, then their footnotes.
        mutating func paragraph(_ verses: [Book.Verse], chapter: Int, tinted: ClosedRange<Int>?) {
            let line = NSMutableAttributedString()
            var pending: [(verse: Int, range: NSRange, words: NSRange)] = []
            for (index, verse) in verses.enumerated() {
                if index > 0 { line.append(NSAttributedString(string: "  ", attributes: [.font: bodyFont, .foregroundColor: color])) }
                let start = line.length
                line.append(number(verse.n, chapter: chapter))
                let wordsStart = line.length
                var attributes: [NSAttributedString.Key: Any] = [.font: bodyFont, .foregroundColor: color]
                if tinted?.contains(verse.n) == true { attributes[.backgroundColor] = tint }
                line.append(NSAttributedString(string: ReaderComposer.words(verse), attributes: attributes))
                pending.append((verse.n, NSRange(location: start, length: line.length - start),
                                NSRange(location: wordsStart, length: line.length - wordsStart)))
            }
            let offset = append(line, kind: .body, style: style(lineSpacing: spacing(0.3)))
            for item in pending {
                spans.append(ReaderVerseSpan(chapter: chapter, verse: item.verse, range: item.range.shifted(offset),
                                             words: item.words.shifted(offset)))
            }
            footnotes(verses)
            notes(after: verses, chapter: chapter)
        }

        /// With the Arabic shown: the Arabic right to left, its translation under it, then its footnote.
        mutating func arabicVerse(_ verse: Book.Verse, arabic: String?, chapter: Int, tinted: Bool) {
            var start: Int?
            var arabicLength = 0
            if let arabic {
                let rtl = style(lineSpacing: spacing(0.5))
                rtl.alignment = .right
                rtl.baseWritingDirection = .rightToLeft
                var attributes: [NSAttributedString.Key: Any] = [.font: Theme.nsFont(size: size + 8), .foregroundColor: color]
                if tinted { attributes[.backgroundColor] = tint }
                let line = "\(arabic) \(ReaderComposer.arabicNumber(verse.n))"
                arabicLength = (line as NSString).length
                start = append(NSAttributedString(string: line, attributes: attributes), kind: .arabic, style: rtl)
            }
            let line = NSMutableAttributedString(attributedString: number(verse.n, chapter: chapter))
            let wordsStart = line.length
            var attributes: [NSAttributedString.Key: Any] = [.font: bodyFont, .foregroundColor: color]
            if tinted { attributes[.backgroundColor] = tint }
            line.append(NSAttributedString(string: ReaderComposer.words(verse), attributes: attributes))
            let offset = append(line, kind: .translation, style: style(lineSpacing: spacing(0.3)))
            let from = start ?? offset
            spans.append(ReaderVerseSpan(chapter: chapter, verse: verse.n,
                                         range: NSRange(location: from, length: offset + line.length - from),
                                         words: NSRange(location: offset + wordsStart, length: line.length - wordsStart),
                                         arabic: start.map { NSRange(location: $0, length: arabicLength) }))
            footnotes([verse])
            notes(after: [verse], chapter: chapter)
        }

        /// Your notes on marks ending in these verses, under them behind a line in the accent; a click edits one.
        private mutating func notes(after verses: [Book.Verse], chapter: Int) {
            let numbers = Set(verses.map(\.n))
            for mark in marks where mark.end.chapter == chapter && numbers.contains(mark.end.verse) {
                let note = mark.note.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !note.isEmpty else { continue }
                let block = NSTextBlock()
                block.setWidth(2, type: .absoluteValueType, for: .border, edge: .minX)
                block.setBorderColor(NSColor(Theme.accent), for: .minX)
                block.setWidth(Theme.Spacing.m, type: .absoluteValueType, for: .padding, edge: .minX)
                let paragraph = style(lineSpacing: 3)
                paragraph.textBlocks = [block]
                var attributes: [NSAttributedString.Key: Any] = [
                    .font: Theme.nsFont(size: max(Theme.bodySize, size - 2)), .foregroundColor: color,
                    .cursor: NSCursor.pointingHand, .toolTip: L("Notu düzenle", "Edit the note"),
                ]
                if let link = URL(string: "\(ReaderComposer.noteScheme):\(mark.id.uuidString)") { attributes[.link] = link }
                append(NSAttributedString(string: "✎  " + note, attributes: attributes), kind: .note, style: paragraph)
            }
        }

        /// The translator's notes in small type behind a 2 pt line, one paragraph each.
        private mutating func footnotes(_ verses: [Book.Verse]) {
            let notes = verses.compactMap { verse in verse.f.flatMap { $0.isEmpty ? nil : "\(verse.n). \($0)" } }
            guard !notes.isEmpty else { return }
            // One block for all of them, so the line runs down beside every note.
            let block = NSTextBlock()
            block.setWidth(2, type: .absoluteValueType, for: .border, edge: .minX)
            block.setBorderColor(hairline, for: .minX)
            block.setWidth(Theme.Spacing.m, type: .absoluteValueType, for: .padding, edge: .minX)
            for note in notes {
                let paragraph = style(lineSpacing: 2)
                paragraph.textBlocks = [block]
                append(NSAttributedString(string: note, attributes: [.font: Theme.nsFont(size: Theme.smallSize), .foregroundColor: muted]),
                       kind: .footnote, style: paragraph)
            }
        }

        /// A verse's number, small and raised, which selects the verse when clicked; a bookmarked one in the accent
        /// with a bookmark before it.
        private func number(_ verse: Int, chapter: Int) -> NSAttributedString {
            let marked = bookmarks.contains(ReaderVerse(chapter: chapter, verse: verse))
            var attributes: [NSAttributedString.Key: Any] = [
                .font: Theme.nsFont(size: size * 0.66, weight: .semibold), .foregroundColor: marked ? NSColor(Theme.accent) : muted,
                .baselineOffset: size * 0.3, .cursor: NSCursor.pointingHand,
                .toolTip: marked ? L("Yer imli ayet · seçmek için tıkla", "Bookmarked · click to select")
                    : L("Ayeti seç (⇧ ile aralık)", "Select the verse (⇧ for a range)"),
            ]
            if let link = URL(string: "\(ReaderComposer.verseScheme):\(chapter)/\(verse)") { attributes[.link] = link }
            let result = NSMutableAttributedString()
            if marked, let image = NSImage(systemSymbolName: "bookmark.fill", accessibilityDescription: L("Yer imi", "Bookmark"))?
                .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: size * 0.7, weight: .semibold)
                    .applying(NSImage.SymbolConfiguration(paletteColors: [NSColor(Theme.accent)]))) {
                let attachment = NSTextAttachment()
                attachment.image = image
                let mark = NSMutableAttributedString(attachment: attachment)
                mark.addAttributes(attributes, range: NSRange(location: 0, length: mark.length))
                result.append(mark)
                result.append(NSAttributedString(string: "\u{2009}", attributes: attributes))
            }
            result.append(NSAttributedString(string: "\(verse)\u{202F}", attributes: attributes))
            return result
        }

        private func style(lineSpacing: CGFloat = 0) -> NSMutableParagraphStyle {
            let style = NSMutableParagraphStyle()
            style.lineSpacing = lineSpacing
            return style
        }

        /// The space above a paragraph of this kind after the one before it.
        private func gap(before kind: Kind) -> CGFloat {
            guard let last else { return 0 }
            switch (last, kind) {
            case (_, .heading): return Theme.Spacing.xl + 4
            case (.heading, .arabic), (.heading, .translation): return Theme.Spacing.m * 2
            case (.heading, _): return Theme.Spacing.m
            case (_, .note): return Theme.Spacing.s
            case (.body, .footnote): return Theme.Spacing.xs
            case (.footnote, .footnote): return Theme.Spacing.xs
            case (.arabic, .translation), (.translation, .footnote): return Theme.Spacing.s
            case (_, .arabic), (.translation, .translation), (.footnote, .translation): return Theme.Spacing.l + Theme.Spacing.m * 2
            default: return size * 0.8
            }
        }

        /// Adds a paragraph and gives where it starts.
        @discardableResult
        private mutating func append(_ line: NSAttributedString, kind: Kind, style: NSMutableParagraphStyle) -> Int {
            style.paragraphSpacingBefore = gap(before: kind)
            if text.length > 0 {
                // The line break ends the paragraph before, so it takes that paragraph's font and spacing.
                let before = text.attributes(at: text.length - 1, effectiveRange: nil)
                text.append(NSAttributedString(string: "\n", attributes: before.filter { $0.key == .font || $0.key == .paragraphStyle }))
            }
            let start = text.length
            text.append(line)
            text.addAttribute(.paragraphStyle, value: style, range: NSRange(location: start, length: line.length))
            last = kind
            return start
        }

        /// Paints the marks over the verses they cover, and says where each one is.
        func finish() -> ReaderPageText {
            var covered: [UUID: [NSRange]] = [:]
            for mark in marks {
                for span in spans where mark.contains(chapter: span.chapter, verse: span.verse) {
                    var from = span.words.location, to = NSMaxRange(span.words)
                    if (span.chapter, span.verse) == (mark.start.chapter, mark.start.verse), let offset = mark.start.offset {
                        from = min(to, span.words.location + max(0, offset))
                    }
                    if (span.chapter, span.verse) == (mark.end.chapter, mark.end.verse), let offset = mark.end.offset {
                        to = max(from, min(to, span.words.location + max(0, offset)))
                    }
                    guard to > from else { continue }
                    var ranges = [NSRange(location: from, length: to - from)]
                    // A whole verse is marked in its Arabic too.
                    if from == span.words.location, to == NSMaxRange(span.words), let arabic = span.arabic { ranges.append(arabic) }
                    for range in ranges {
                        covered[mark.id, default: []].append(range)
                        switch mark.style {
                        case .highlight: text.addAttribute(.backgroundColor, value: Theme.markerNS(mark.color), range: range)
                        case .underline:
                            text.addAttributes([.underlineStyle: NSUnderlineStyle.thick.rawValue, .underlineColor: NSColor(Theme.accent)], range: range)
                        case nil: break
                        }
                    }
                }
            }
            return ReaderPageText(text: text, spans: spans, marks: covered)
        }
    }
}

private extension NSRange {
    func shifted(_ offset: Int) -> NSRange { NSRange(location: location + offset, length: length) }
}

// MARK: - The view

/// A page's verses in an AppKit text view, so they can be selected word by word or verse by verse (click a number,
/// ⇧-click another for a range). It sizes itself to its text and scrolls with the heading and buttons around it;
/// it brings a verse into view when asked and says which verse is at the top of the window as you read.
struct ReaderTextView: NSViewRepresentable {
    let sections: [ReaderSection]
    var highlight: ReaderHighlight?
    /// The Arabic, shown above each verse's translation.
    var original: Book?
    let size: CGFloat
    /// A verse to show whenever this changes (a quote's verse).
    var jump: ReaderScrollTarget?
    /// Where you left off, shown once when the page opens.
    var resume: ReaderScrollTarget?
    /// The verse at the top of the window, a moment after it changes while scrolling.
    var onTopVerse: (@MainActor (ReaderVerseSpan) -> Void)?
    /// The verses in the window, top to bottom, as soon as they change (nil when the text is out of sight).
    var onVisible: (@MainActor (ClosedRange<ReaderVerse>?) -> Void)?
    /// Your marks on these verses.
    var marks: [PlacedMark] = []
    /// What is selected, each time it changes (nil when nothing is).
    var onSelect: (@MainActor (ReaderSelection?) -> Void)?
    /// Something asked for from the right-click menu or a shortcut, on the selection.
    var onAction: (@MainActor (ReaderAction) -> Void)?
    /// A note under a verse was clicked.
    var onNote: (@MainActor (UUID) -> Void)?
    /// Bookmarked verses, shown at their numbers.
    var bookmarks: Set<ReaderVerse> = []
    /// Whether the page has a selection; when it goes, the text lets go of it too (the bar's ×, a mark made).
    var selected = false
    /// Bumped when the text has laid itself out at a new width, so SwiftUI takes its new height.
    @State private var relayout = 0

    /// What the text is made from: when this changes it is laid out again.
    struct Input: Equatable {
        var sections: [ReaderSection]
        var highlight: ReaderHighlight?
        var original: String?
        var size: CGFloat
        var chatText: CGFloat
        var design: String?
        var marks: [PlacedMark]
        var bookmarks: [ReaderVerse]
        var serif: Bool
        var roomy: Bool
    }

    private var input: Input {
        Input(sections: sections, highlight: highlight, original: original?.id, size: size, chatText: Theme.chatText,
              design: UserDefaults.standard.string(forKey: "fontDesign"), marks: marks, bookmarks: bookmarks.sorted(),
              serif: Prefs.string(Prefs.readingFont) == "serif", roomy: Prefs.bool(Prefs.readingRoomy))
    }

    final class Coordinator {
        var input: Input?
        var jump: ReaderScrollTarget?
        var selected = false
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> ReaderNSTextView {
        let view = ReaderNSTextView(usingTextLayoutManager: false)
        view.isEditable = false
        view.isSelectable = true
        view.isRichText = true
        view.importsGraphics = false
        view.allowsUndo = false
        view.drawsBackground = false
        view.focusRingType = .none
        view.isVerticallyResizable = false
        view.isHorizontallyResizable = false
        view.textContainerInset = .zero
        view.textContainer?.lineFragmentPadding = 0
        view.textContainer?.widthTracksTextView = true
        view.textContainer?.heightTracksTextView = false
        view.textContainer?.containerSize = NSSize(width: 600, height: CGFloat.greatestFiniteMagnitude)
        // Only what's on screen is laid out while drawing, so a long sura rewraps quickly.
        view.layoutManager?.allowsNonContiguousLayout = true
        // Verse numbers keep their own look; only the pointer says they can be clicked.
        view.linkTextAttributes = [.cursor: NSCursor.pointingHand]
        // What is selected shows clearly in the accent, not the system's faint grey-blue.
        view.selectedTextAttributes = [.backgroundColor: NSColor(Theme.accent).withAlphaComponent(0.3)]
        view.pendingTarget = jump ?? resume
        return view
    }

    func updateNSView(_ view: ReaderNSTextView, context: Context) {
        view.onTopVerse = onTopVerse
        view.onVisible = onVisible
        view.onSelect = onSelect
        view.onAction = onAction
        view.onNote = onNote
        _ = relayout
        view.onResized = { relayout += 1 }
        let input = input
        let coordinator = context.coordinator
        if input != coordinator.input {
            // The same verses in another size, or with the Arabic: stay on the verse being read, or the one just
            // gone to if you haven't scrolled since.
            // With the text's top still in sight nothing above moves, so there is nothing to keep.
            // A colour added or taken off moves nothing, so the page stays exactly where it is.
            var before = coordinator.input
            before?.marks = input.marks
            before?.bookmarks = input.bookmarks
            // Only notes under verses take room; a mark without one, a colour or a bookmark moves nothing.
            let notes = { (marks: [PlacedMark]) in marks.filter { !$0.note.isEmpty }.map { "\($0.id)\($0.end.chapter):\($0.end.verse)\($0.note)" } }
            let marksOnly = before == input
            let paintOnly = marksOnly && notes(coordinator.input?.marks ?? []) == notes(input.marks)
            let keep: ReaderScrollTarget? = if coordinator.input?.sections == input.sections, !paintOnly {
                // A note added or taken off: the page stays exactly where it was on the verse at the top.
                marksOnly ? view.exactTop() : view.settled ?? (view.visibleRect.minY > 1 ? view.topSpan() : nil)
                    .map { ReaderScrollTarget(chapter: $0.chapter, verse: $0.verse, anchor: 0) }
            } else { nil }
            let scroll = paintOnly ? view.enclosingScrollView?.contentView.bounds.origin : nil
            coordinator.input = input
            let sections = sections, highlight = highlight, original = original, size = size, marks = marks
            let bookmarks = bookmarks, serif = input.serif, roomy = input.roomy
            view.compose = {
                ReaderComposer.compose(sections, size: size, highlight: highlight, original: original, marks: marks,
                                       bookmarks: bookmarks, serif: serif, roomy: roomy)
            }
            view.show(view.compose?() ?? .empty)
            if let scroll, let clip = view.enclosingScrollView?.contentView {
                clip.scroll(to: scroll)
                view.enclosingScrollView?.reflectScrolledClipView(clip)
                // SwiftUI places the page again after this; it stays where it was then too.
                DispatchQueue.main.async { [weak clip, weak view] in
                    guard let clip, clip.bounds.origin != scroll else { return }
                    clip.scroll(to: scroll)
                    view?.enclosingScrollView?.reflectScrolledClipView(clip)
                }
            }
            if let keep, view.pendingTarget == nil { view.pendingTarget = keep }
        }
        if coordinator.selected, !selected, view.selectedRange().length > 0 {
            view.setSelectedRange(NSRange(location: view.selectedRange().location, length: 0))
        }
        coordinator.selected = selected
        if jump != coordinator.jump {
            coordinator.jump = jump
            if let jump { view.pendingTarget = jump }
        }
        view.scrollToPendingTarget()
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: ReaderNSTextView, context: Context) -> CGSize? {
        let width = proposal.width.flatMap { $0.isFinite && $0 > 0 ? $0 : nil } ?? 320
        return CGSize(width: width, height: nsView.height(for: width))
    }
}

/// The text view behind `ReaderTextView`.
final class ReaderNSTextView: NSTextView {
    private(set) var page = ReaderPageText.empty
    /// Makes the text again (when the appearance changes).
    var compose: (@MainActor () -> ReaderPageText)?
    var onTopVerse: (@MainActor (ReaderVerseSpan) -> Void)?
    var onVisible: (@MainActor (ClosedRange<ReaderVerse>?) -> Void)?
    private var lastVisible: ClosedRange<ReaderVerse>?
    var onSelect: (@MainActor (ReaderSelection?) -> Void)?
    var onAction: (@MainActor (ReaderAction) -> Void)?
    var onNote: (@MainActor (UUID) -> Void)?
    private var lastSelection: ReaderSelection?
    /// A verse to scroll to once the view has its size and sits in a scroll view.
    var pendingTarget: ReaderScrollTarget?
    private var scrollQueued = false
    /// How many times a scroll has waited for the frame to catch up with the text.
    private var waits = 0
    private var measured: (width: CGFloat, height: CGFloat)?
    private var lastTop: ReaderVerseSpan?
    /// The verse last scrolled to, until you scroll yourself.
    private(set) var settled: ReaderScrollTarget?
    private var report: Task<Void, Never>?
    private weak var observedClip: NSClipView?
    private var settle: Task<Void, Never>?
    private var resizeAnchor: ReaderVerse?
    /// The text has its real height at a new width: SwiftUI should ask for its size again.
    var onResized: (@MainActor () -> Void)?

    func show(_ text: ReaderPageText) {
        page = text
        textStorage?.setAttributedString(text.text)
        measured = nil
        lastTop = nil
        lastVisible = nil
        settle?.cancel()
        if lastSelection != nil {
            lastSelection = nil
            DispatchQueue.main.async { [weak self] in self?.onSelect?(nil) }
        }
    }

    /// The height the text needs at this width. Laying out a whole sura takes a while, so while the width keeps
    /// changing (a window being resized, a panel sliding in) the height is worked out from the last one, and laid out
    /// for real once the width settles.
    func height(for width: CGFloat) -> CGFloat {
        if let measured, abs(measured.width - width) < 0.5 { return measured.height }
        if let measured, measured.width > 0 {
            settleSoon()
            return ceil(measured.height * measured.width / max(width, 1))
        }
        return exactHeight(for: width)
    }

    private func exactHeight(for width: CGFloat) -> CGFloat {
        guard let layoutManager, let textContainer else { return 0 }
        textContainer.containerSize = NSSize(width: width, height: CGFloat.greatestFiniteMagnitude)
        layoutManager.ensureLayout(for: textContainer)
        let height = ceil(layoutManager.usedRect(for: textContainer).height)
        // SwiftUI may ask about other widths before settling; the text keeps wrapping at the view's own width.
        if frame.width > 0, abs(frame.width - width) >= 0.5 {
            textContainer.containerSize = NSSize(width: frame.width, height: CGFloat.greatestFiniteMagnitude)
        }
        measured = (width, height)
        return height
    }

    /// Lays the text out at its width once the width has stopped changing, keeping the verse at the top in place.
    private func settleSoon() {
        settle?.cancel()
        settle = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled, let self, self.frame.width > 0 else { return }
            if self.window?.inLiveResize == true { self.settleSoon(); return }
            let height = self.exactHeight(for: self.frame.width)
            if let anchor = self.resizeAnchor, self.pendingTarget == nil {
                self.pendingTarget = ReaderScrollTarget(chapter: anchor.chapter, verse: anchor.verse, anchor: 0)
            }
            self.resizeAnchor = nil
            if abs(height - self.frame.height) >= 1 {
                self.invalidateIntrinsicContentSize()
                self.onResized?()
            } else {
                self.scrollToPendingTarget()
            }
        }
    }

    override func setFrameSize(_ newSize: NSSize) {
        // The verse at the top before the width changes, to come back to once the text has rewrapped.
        if abs(newSize.width - frame.width) >= 0.5, frame.width > 0, resizeAnchor == nil, pendingTarget == nil,
           visibleRect.minY > 1 {
            resizeAnchor = settled.map { ReaderVerse(chapter: $0.chapter, verse: $0.verse) }
                ?? topSpan().map { ReaderVerse(chapter: $0.chapter, verse: $0.verse) }
        }
        super.setFrameSize(newSize)
        scrollToPendingTarget()
    }

    /// A read-only page never scrolls itself to its selection (replacing the text after a mark would jump to it).
    override func scrollRangeToVisible(_ range: NSRange) {}

    /// Posted by the reading page whenever SwiftUI scrolls it: its scroll view doesn't tell its clip view's moves.
    static let pageScrolled = Notification.Name("NabizReaderPageScrolled")

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        let center = NotificationCenter.default
        for name in [NSView.boundsDidChangeNotification, NSScrollView.didLiveScrollNotification, Self.pageScrolled] {
            center.removeObserver(self, name: name, object: nil)
        }
        observedClip = nil
        guard window != nil, let scroller = enclosingScrollView else { return }
        let clip = scroller.contentView
        clip.postsBoundsChangedNotifications = true
        center.addObserver(self, selector: #selector(clipMoved), name: NSView.boundsDidChangeNotification, object: clip)
        center.addObserver(self, selector: #selector(clipMoved), name: NSScrollView.didLiveScrollNotification, object: scroller)
        center.addObserver(self, selector: #selector(clipMoved), name: Self.pageScrolled, object: nil)
        observedClip = clip
        scrollToPendingTarget()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        guard let compose, !page.spans.isEmpty else { return }
        let range = selectedRange()
        show(compose())
        if NSMaxRange(range) <= (string as NSString).length { setSelectedRange(range) }
    }

    /// A verse number: selects that verse, ⇧ adds it to the selection, and a selected verse's number lets go of it.
    /// A note: opens it to edit.
    override func clicked(onLink link: Any, at charIndex: Int) {
        if let url = link as? URL, url.scheme == ReaderComposer.noteScheme {
            if let id = UUID(uuidString: url.absoluteString.replacingOccurrences(of: "\(ReaderComposer.noteScheme):", with: "")) { onNote?(id) }
            return
        }
        guard (link as? URL)?.scheme == ReaderComposer.verseScheme, let span = page.span(at: charIndex) else {
            super.clicked(onLink: link, at: charIndex)
            return
        }
        window?.makeFirstResponder(self)
        let current = selectedRange()
        if NSEqualRanges(current, span.range) {
            setSelectedRange(NSRange(location: span.range.location, length: 0))
        } else if NSEvent.modifierFlags.contains(.shift), current.length > 0 {
            setSelectedRange(NSUnionRange(current, span.range))
        } else {
            setSelectedRange(span.range)
        }
    }

    // MARK: Selection

    /// What is selected now, read off the page.
    var selection: ReaderSelection? { ReaderSelection.make(selectedRange(), in: page) }

    override func setSelectedRanges(_ ranges: [NSValue], affinity: NSSelectionAffinity, stillSelecting: Bool) {
        super.setSelectedRanges(ranges, affinity: affinity, stillSelecting: stillSelecting)
        guard !stillSelecting else { return }
        let now = selection
        guard now != lastSelection else { return }
        lastSelection = now
        // Not while SwiftUI is drawing (new text resets the selection then).
        DispatchQueue.main.async { [weak self] in self?.onSelect?(now) }
    }

    /// ⌘U underlines, ⌘Y paints in the last colour, ⌘D bookmarks; Escape lets go of the selection.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if flags == .command, selection != nil, window?.firstResponder === self {
            switch event.charactersIgnoringModifiers {
            case "u": onAction?(.underline); return true
            case "y": onAction?(.highlight(MarkerColor.last)); return true
            case "d": onAction?(.bookmark); return true
            default: break
            }
        }
        return super.performKeyEquivalent(with: event)
    }

    override func cancelOperation(_ sender: Any?) {
        setSelectedRange(NSRange(location: selectedRange().location, length: 0))
    }

    /// The right-click menu starts with what you can do with the selection, then the usual Copy and Look Up.
    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = super.menu(for: event) ?? NSMenu()
        guard selection != nil else { return menu }
        let marked = !page.marks(touching: selectedRange()).isEmpty
        let colours = NSMenu()
        for colour in MarkerColor.allCases {
            colours.addItem(ReaderMenuItem(colour.title, symbol: "circle.fill") { [weak self] in self?.onAction?(.highlight(colour)) })
        }
        let paint = NSMenuItem(title: L("Renkle işaretle", "Highlight"), action: nil, keyEquivalent: "")
        paint.image = NSImage(systemSymbolName: "highlighter", accessibilityDescription: nil)
        paint.submenu = colours
        var items: [NSMenuItem] = [
            paint,
            ReaderMenuItem(L("Altını çiz", "Underline"), symbol: "underline") { [weak self] in self?.onAction?(.underline) },
            ReaderMenuItem(L("Not ekle…", "Add a note…"), symbol: "square.and.pencil") { [weak self] in self?.onAction?(.note) },
            ReaderMenuItem(L("Yer imi ekle ya da kaldır", "Add or remove a bookmark"), symbol: "bookmark") { [weak self] in self?.onAction?(.bookmark) },
        ]
        if marked {
            items.append(ReaderMenuItem(L("İşareti kaldır", "Remove the mark"), symbol: "eraser") { [weak self] in self?.onAction?(.clear) })
        }
        items.append(.separator())
        for task in ReaderAITask.forSelection {
            items.append(ReaderMenuItem(task.title, symbol: task.symbol) { [weak self] in self?.onAction?(.ask(task)) })
        }
        items.append(ReaderMenuItem(L("Yeriyle kopyala", "Copy with its place"), symbol: "doc.on.doc") { [weak self] in self?.onAction?(.copy) })
        items.append(.separator())
        for (index, item) in items.enumerated() { menu.insertItem(item, at: index) }
        return menu
    }

    // MARK: Where you are

    /// The verse at the top of the window: the one that starts on the top line, or the one that line is part of.
    /// Scrolling to it puts the line where it starts at the top, which gives this same verse again, so going back
    /// and forth never creeps. Nil while the text is scrolled out of sight.
    func topSpan() -> ReaderVerseSpan? {
        let visible = visibleRect
        guard visible.height > 0 else { return nil }
        return span(atY: visible.minY + min(Self.probe, visible.height / 2))
    }

    /// The verse whose line is at this height in the view.
    func span(atY y: CGFloat) -> ReaderVerseSpan? {
        guard let layoutManager, let textContainer, !page.spans.isEmpty, layoutManager.numberOfGlyphs > 0,
              visibleRect.height > 0 else { return nil }
        let point = NSPoint(x: 0, y: y - textContainerOrigin.y)
        let glyph = layoutManager.glyphIndex(for: point, in: textContainer)
        var lineGlyphs = NSRange()
        layoutManager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: &lineGlyphs)
        let line = layoutManager.characterRange(forGlyphRange: lineGlyphs, actualGlyphRange: nil)
        return ReaderPageText.top(of: line, in: page.spans)
    }

    /// The verse at the top and how far into it the window is, to come back to the very same spot.
    func exactTop() -> ReaderScrollTarget? {
        guard visibleRect.minY > 1, let span = topSpan(), let layoutManager, let textContainer else { return nil }
        let glyphs = layoutManager.glyphRange(forCharacterRange: NSRange(location: span.range.location, length: 1), actualCharacterRange: nil)
        let top = layoutManager.boundingRect(forGlyphRange: glyphs, in: textContainer).minY + textContainerOrigin.y
        return ReaderScrollTarget(chapter: span.chapter, verse: span.verse, anchor: 0, shift: visibleRect.minY - top)
    }

    /// Where the top line is looked for, a little below the window's edge so a sliver of a line there doesn't count.
    /// A verse scrolled to has its line's top right at the edge, so this always lands in that line.
    static let probe = Theme.Spacing.s

    @objc private func clipMoved(_ note: Notification) {
        tellVisible()
        // Until the page has gone to its verse, scrolling is SwiftUI's or ours, not the reader's.
        guard pendingTarget == nil, !scrollQueued, let span = topSpan(), span != lastTop else { return }
        lastTop = span
        settled = nil
        report?.cancel()
        report = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            self?.onTopVerse?(span)
        }
    }

    /// The verses in the window, for the rail; told after SwiftUI has placed the page, as scrolling can happen then.
    private func tellVisible() {
        var visible: ClosedRange<ReaderVerse>?
        if let top = topSpan(), let bottom = span(atY: max(visibleRect.minY, visibleRect.maxY - Self.probe)) {
            let first = ReaderVerse(chapter: top.chapter, verse: top.verse), last = ReaderVerse(chapter: bottom.chapter, verse: bottom.verse)
            visible = first...max(first, last)
        }
        guard visible != lastVisible else { return }
        lastVisible = visible
        DispatchQueue.main.async { [weak self] in self?.onVisible?(visible) }
    }

    /// Scrolls the window so the pending verse sits at its anchor, once there is a size and a scroll view to move.
    func scrollToPendingTarget() {
        guard pendingTarget != nil, !scrollQueued, window != nil, bounds.width > 1, enclosingScrollView != nil else { return }
        scrollQueued = true
        // After SwiftUI has finished placing the page, or its own scrolling would undo this.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.scrollQueued = false
            guard let target = self.pendingTarget, let layoutManager = self.layoutManager, let container = self.textContainer,
                  let clip = self.enclosingScrollView?.contentView else { return }
            // New text (the Arabic arriving, a larger size) is taller than the frame SwiftUI gave the old one: scrolling
            // now would stop at the old end. Setting the new frame calls this again; if it never comes, go anyway.
            if abs(self.frame.height - self.height(for: self.frame.width)) >= 1, self.waits < 5 {
                self.waits += 1
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in self?.scrollToPendingTarget() }
                return
            }
            self.waits = 0
            self.pendingTarget = nil
            guard let span = self.page.span(chapter: target.chapter, verse: target.verse) else { return }
            layoutManager.ensureLayout(for: container)
            // The first letters' own line, without the paragraph's space above it.
            let glyphs = layoutManager.glyphRange(forCharacterRange: NSRange(location: span.range.location, length: 1), actualCharacterRange: nil)
            let top = layoutManager.boundingRect(forGlyphRange: glyphs, in: container).minY + self.textContainerOrigin.y
            let height = clip.bounds.height
            // A rect as tall as the window: the only way to show all of it is to put its top at the window's top.
            // Our own scrolling isn't the reader moving on, so it isn't reported.
            self.scrollQueued = true
            _ = self.scrollToVisible(NSRect(x: 0, y: top - height * target.anchor + target.shift, width: 1, height: height))
            self.scrollQueued = false
            self.lastTop = self.topSpan()
            self.tellVisible()
            self.settled = target
        }
    }
}

/// What you can do with what is selected on a reading page.
enum ReaderAction: Equatable {
    case underline, note, clear, copy, bookmark, deselect
    case highlight(MarkerColor)
    /// Takes the highlight (false) or the underline (true) off what is selected.
    case unmark(underline: Bool)
    case ask(ReaderAITask)
}

/// A menu item that runs a closure.
@MainActor
final class ReaderMenuItem: NSMenuItem {
    private let handler: @MainActor () -> Void

    init(_ title: String, symbol: String, handler: @escaping @MainActor () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(run), keyEquivalent: "")
        target = self
        image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
    }

    required init(coder: NSCoder) { fatalError("not used") }

    @objc private func run() { handler() }
}
