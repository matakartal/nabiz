// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import PDFKit
import SwiftUI

/// The page view of the PDF editor: PDFKit shows the pages (and fills in forms, follows links, selects text);
/// the mouse does what the chosen tool says.
@MainActor
final class EditorCanvas: PDFView, NSTextFieldDelegate {
    weak var model: EditorModel?
    let overlay = EditorOverlay()

    private enum Drag {
        case move(PDFAnnotation, EditorModel.Snapshot, CGPoint)
        case resize(PDFAnnotation, EditorModel.Snapshot, CGPoint)
        case shape(PDFAnnotation, PDFPage, CGPoint)
        case ink(PDFAnnotation, PDFPage, [CGPoint])
    }

    private var drag: Drag?
    /// The press went to PDFKit (selecting text, filling a form, following a link), so the release goes there too.
    private var passedDown = false
    /// A click that opens a typing box: opened when the mouse is let go, so nothing takes the keys away from it.
    private var pendingEdit: (annotation: PDFAnnotation, page: PDFPage, new: Bool, caret: Int?)?
    private var field: NSTextField?
    private var editing: (annotation: PDFAnnotation, page: PDFPage, before: EditorModel.Snapshot, new: Bool)?
    private var watching: [NSObjectProtocol] = []

    override init(frame: NSRect) {
        super.init(frame: frame)
        autoScales = true
        displayMode = .singlePageContinuous
        displaysPageBreaks = true
        pageShadowsEnabled = true
        // Room around the pages, as the screenshot editor leaves around its image.
        pageBreakMargins = NSEdgeInsets(top: 20, left: 28, bottom: 20, right: 28)
        backgroundColor = .clear
        overlay.canvas = self
        overlay.autoresizingMask = [.width, .height]
        addSubview(overlay)
        let center = NotificationCenter.default
        for name in [Notification.Name.PDFViewScaleChanged, .PDFViewPageChanged] {
            watching.append(center.addObserver(forName: name, object: self, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.viewMoved() }
            })
        }
    }

    required init?(coder: NSCoder) { nil }

    convenience init() {
        self.init(frame: .zero)
    }

    override func layout() {
        super.layout()
        overlay.frame = bounds
        // PDFKit adds its own views later; the overlay stays on top, and no scroll bars anywhere.
        if subviews.last !== overlay { addSubview(overlay, positioned: .above, relativeTo: nil) }
        for scroll in Self.scrollViews(in: self) where scroll.hasVerticalScroller || scroll.hasHorizontalScroller {
            scroll.hasVerticalScroller = false
            scroll.hasHorizontalScroller = false
            scroll.contentView.postsBoundsChangedNotifications = true
            watching.append(NotificationCenter.default.addObserver(forName: NSView.boundsDidChangeNotification, object: scroll.contentView,
                                                                   queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.viewMoved() }
            })
        }
    }

    static func scrollViews(in view: NSView) -> [NSScrollView] {
        view.subviews.flatMap { ($0 as? NSScrollView).map { [$0] } ?? [] + scrollViews(in: $0) }
    }

    private func viewMoved() {
        overlay.needsDisplay = true
        placeField()
        if let page = currentPage, let document { model?.pageIndex = document.index(for: page) }
        model?.zoom = scaleFactor
    }

    func toolChanged() {
        endEditing(commit: true)
        clearSelection()
        if model?.tool != .select { model?.select(nil) }
        window?.invalidateCursorRects(for: self)
    }

    // MARK: Mouse

    private func spot(_ event: NSEvent) -> (page: PDFPage, point: CGPoint)? {
        let point = convert(event.locationInWindow, from: nil)
        guard let page = page(for: point, nearest: true) else { return nil }
        return (page, convert(point, to: page))
    }

    /// While saving, the pages can be scrolled and zoomed but not changed (forms included).
    private var locked: Bool { model?.isSaving == true }

    override func mouseDown(with event: NSEvent) {
        guard !locked else { return }
        if field != nil { endEditing(commit: true) }
        passedDown = false
        pendingEdit = nil
        guard let model, let (page, point) = spot(event) else {
            passedDown = true
            return super.mouseDown(with: event)
        }
        switch model.tool {
        case .select:
            if let selected = model.selected, selected.page == page, Self.resizable(selected),
               handle(of: selected, on: page).insetBy(dx: -4, dy: -4).contains(convert(event.locationInWindow, from: nil)) {
                drag = .resize(selected, .init(selected), point)
                return
            }
            if let hit = movable(at: point, on: page) {
                model.select(hit)
                if event.clickCount == 2 {
                    if hit is TextEditMark || hit.type == "FreeText" { pendingEdit = (hit, page, false, nil) }
                    if hit.type == "Text" { editNote(hit) }
                    return
                }
                drag = .move(hit, .init(hit), point)
                return
            }
            if let markup = page.annotation(at: point), ["Highlight", "Underline", "StrikeOut"].contains(markup.type ?? "") {
                model.select(markup)
                return
            }
            model.select(nil)
            window?.makeFirstResponder(self)
            passedDown = true
            super.mouseDown(with: event)
        case .editText:
            if let hit = typed(at: point, on: page) {
                model.select(nil)
                pendingEdit = (hit, page, false, nil)
                return
            }
            guard let (mark, caret) = textLine(at: point, on: page) else {
                model.say(L("Burada değiştirilecek metin yok: bir satırın üstüne tıkla", "No text to change here: click on a line"))
                return
            }
            page.addAnnotation(mark)
            pendingEdit = (mark, page, true, caret)
        case .addText:
            if let hit = typed(at: point, on: page), hit.type == "FreeText" {
                pendingEdit = (hit, page, false, nil)
                return
            }
            let font = NSFont(name: "Helvetica", size: model.fontSize) ?? .systemFont(ofSize: model.fontSize)
            let height = ceil(font.ascender - font.descender + font.leading) + 4
            let box = PDFAnnotation(bounds: CGRect(x: point.x, y: point.y - height / 2, width: 60, height: height), forType: .freeText, withProperties: nil)
            box.font = font
            box.fontColor = model.textColor
            box.color = .clear
            let border = PDFBorder()
            border.lineWidth = 0
            box.border = border
            box.contents = ""
            box.alignment = .left
            page.addAnnotation(box)
            pendingEdit = (box, page, true, nil)
        case .highlight, .underline, .strike:
            window?.makeFirstResponder(self)
            passedDown = true
            super.mouseDown(with: event)
            // PDFKit may follow the mouse to its release itself.
            if NSEvent.pressedMouseButtons & 1 == 0 { markSelection() }
        case .draw:
            let ink = PDFAnnotation(bounds: page.bounds(for: .mediaBox), forType: .ink, withProperties: nil)
            style(ink)
            page.addAnnotation(ink)
            drag = .ink(ink, page, [point])
        case .rectangle, .oval, .arrow, .redact:
            let shape = makeShape(at: point)
            page.addAnnotation(shape)
            drag = .shape(shape, page, point)
        case .note:
            let note = PDFAnnotation(bounds: CGRect(x: point.x - 10, y: point.y - 10, width: 20, height: 20), forType: .text, withProperties: nil)
            note.color = model.markerColor
            guard let text = askNote(""), !text.isEmpty else { return }
            note.contents = text
            model.add(note, to: page)
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard !locked else { return }
        guard let drag else {
            if passedDown { super.mouseDragged(with: event) }
            return
        }
        let shift = event.modifierFlags.contains(.shift)
        switch drag {
        case .move(let annotation, let before, let start):
            guard let page = annotation.page else { return }
            let point = convert(convert(event.locationInWindow, from: nil), to: page)
            annotation.bounds = before.bounds.offsetBy(dx: point.x - start.x, dy: point.y - start.y)
            annotationsChanged(on: page)
        case .resize(let annotation, let before, let start):
            guard let page = annotation.page else { return }
            let point = convert(convert(event.locationInWindow, from: nil), to: page)
            let old = before.bounds
            // The bottom right corner moves; the top left stays.
            let width = max(8, old.width + point.x - start.x)
            var height = max(8, old.height - (point.y - start.y))
            if (annotation as? PageMark)?.keepsAspect == true || shift { height = width * old.height / max(old.width, 1) }
            annotation.bounds = CGRect(x: old.minX, y: old.maxY - height, width: width, height: height)
            annotationsChanged(on: page)
        case .shape(let shape, let page, let start):
            var end = convert(convert(event.locationInWindow, from: nil), to: page)
            if shift {
                let dx = end.x - start.x, dy = end.y - start.y
                if shape.type == "Line" {
                    // Straight across, straight down, or at 45°.
                    let angle = (atan2(dy, dx) / (.pi / 4)).rounded() * (.pi / 4)
                    let length = hypot(dx, dy)
                    end = CGPoint(x: start.x + cos(angle) * length, y: start.y + sin(angle) * length)
                } else {
                    let side = max(abs(dx), abs(dy))
                    end = CGPoint(x: start.x + (dx < 0 ? -side : side), y: start.y + (dy < 0 ? -side : side))
                }
            }
            let rect = CGRect(x: min(start.x, end.x), y: min(start.y, end.y), width: abs(end.x - start.x), height: abs(end.y - start.y))
            if shape.type == "Line" {
                let pad = max(6, (model?.lineWidth ?? 2) * 4)
                shape.bounds = rect.insetBy(dx: -pad, dy: -pad)
                shape.startPoint = CGPoint(x: start.x - shape.bounds.minX, y: start.y - shape.bounds.minY)
                shape.endPoint = CGPoint(x: end.x - shape.bounds.minX, y: end.y - shape.bounds.minY)
            } else {
                shape.bounds = rect
            }
            annotationsChanged(on: page)
        case .ink(let ink, let page, var points):
            points.append(convert(convert(event.locationInWindow, from: nil), to: page))
            self.drag = .ink(ink, page, points)
            for path in ink.paths ?? [] { ink.remove(path) }
            ink.add(Self.path(through: points, from: .zero))
            annotationsChanged(on: page)
        }
        overlay.needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        guard !locked else {
            // Saving started with the button still down (⌘S mid-drag): what was being dragged is already in.
            passedDown = false
            pendingEdit = nil
            return
        }
        if let pending = pendingEdit {
            pendingEdit = nil
            beginEditing(pending.annotation, on: pending.page, new: pending.new, caret: pending.caret)
            return
        }
        guard drag != nil else {
            if passedDown {
                super.mouseUp(with: event)
                if [.highlight, .underline, .strike].contains(model?.tool) { markSelection() }
            }
            passedDown = false
            return
        }
        finishDrag()
    }

    /// Ends a move, resize or drawing under way as if the mouse were let go: on mouse up, and before saving.
    func finishDrag() {
        guard let model, let current = drag else { return }
        drag = nil
        switch current {
        case .move(let annotation, let before, _), .resize(let annotation, let before, _):
            model.changed(annotation, from: before)
        case .shape(let shape, let page, _):
            page.removeAnnotation(shape)
            let big = shape.type == "Line" ? hypot(shape.endPoint.x - shape.startPoint.x, shape.endPoint.y - shape.startPoint.y) > 4
                : shape.bounds.width > 3 && shape.bounds.height > 3
            if big {
                model.add(shape, to: page)
            } else {
                annotationsChanged(on: page)
            }
        case .ink(let ink, let page, let points):
            page.removeAnnotation(ink)
            guard points.count > 1 else {
                annotationsChanged(on: page)
                return
            }
            // Only as big as the drawing, so clicking next to it doesn't pick it.
            let width = model.lineWidth
            let rect = points.reduce(CGRect.null) { $0.union(CGRect(origin: $1, size: .zero)) }.insetBy(dx: -width * 2, dy: -width * 2)
            let tight = PDFAnnotation(bounds: rect, forType: .ink, withProperties: nil)
            style(tight)
            tight.add(Self.path(through: points, from: rect.origin))
            model.add(tight, to: page)
        }
    }

    override func mouseMoved(with event: NSEvent) {
        super.mouseMoved(with: event)
        switch model?.tool {
        case .draw, .rectangle, .oval, .arrow, .redact: NSCursor.crosshair.set()
        case .editText, .addText: NSCursor.iBeam.set()
        default: break
        }
    }

    override func keyDown(with event: NSEvent) {
        guard !locked else { return }
        guard let model, field == nil else { return super.keyDown(with: event) }
        switch event.keyCode {
        // A `where` belongs to the one key before it only, so each key has its own.
        case 51 where model.selected != nil, 117 where model.selected != nil:
            model.deleteSelected()
        case 53:
            model.select(nil)
            clearSelection()
            model.tool = .select
        case _ where event.modifierFlags.intersection([.command, .control, .option]).isEmpty && !(123...126).contains(event.keyCode):
            // One letter picks a tool, a number a colour, [ and ] the size: as in the screenshot editor.
            let typed = event.charactersIgnoringModifiers?.lowercased().first
            if let typed, model.tool != .editText, model.tool != .addText, let tool = EditTool.allCases.first(where: { $0.key == typed }) {
                model.tool = tool
            } else if let typed, let digit = typed.wholeNumberValue, (1...EditorModel.colors.count).contains(digit),
                      let palette = model.activePalette {
                model.setColor(EditorModel.colors[digit - 1], for: palette)
            } else if typed == "[" {
                model.setSize(ShotSize(rawValue: max(1, model.size.rawValue - 1)) ?? .small)
            } else if typed == "]" {
                model.setSize(ShotSize(rawValue: min(3, model.size.rawValue + 1)) ?? .large)
            } else {
                super.keyDown(with: event)
            }
        case 123...126 where model.selected.map { movable($0) } == true:
            // Arrows nudge the selected mark by a point (ten with ⇧).
            guard let selected = model.selected else { return }
            let step: CGFloat = event.modifierFlags.contains(.shift) ? 10 : 1
            let move: CGPoint = switch event.keyCode {
            case 123: CGPoint(x: -step, y: 0)
            case 124: CGPoint(x: step, y: 0)
            case 125: CGPoint(x: 0, y: -step)
            default: CGPoint(x: 0, y: step)
            }
            model.change(selected) { $0.bounds = $0.bounds.offsetBy(dx: move.x, dy: move.y) }
        default:
            super.keyDown(with: event)
        }
    }

    // MARK: Making marks

    private func style(_ annotation: PDFAnnotation) {
        let border = PDFBorder()
        border.lineWidth = model?.lineWidth ?? 2
        annotation.border = border
        annotation.color = model?.inkColor ?? .red
    }

    private func makeShape(at point: CGPoint) -> PDFAnnotation {
        let rect = CGRect(origin: point, size: .zero)
        switch model?.tool {
        case .redact:
            return RedactMark(bounds: rect)
        case .oval:
            let oval = PDFAnnotation(bounds: rect, forType: .circle, withProperties: nil)
            style(oval)
            return oval
        case .arrow:
            let arrow = PDFAnnotation(bounds: rect, forType: .line, withProperties: nil)
            style(arrow)
            arrow.endLineStyle = .openArrow
            arrow.startPoint = .zero
            arrow.endPoint = .zero
            return arrow
        default:
            let box = PDFAnnotation(bounds: rect, forType: .square, withProperties: nil)
            style(box)
            return box
        }
    }

    /// A smooth line through the points, relative to `origin` (an ink mark's corner).
    static func path(through points: [CGPoint], from origin: CGPoint) -> NSBezierPath {
        let path = NSBezierPath()
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        let moved = points.map { CGPoint(x: $0.x - origin.x, y: $0.y - origin.y) }
        guard let first = moved.first else { return path }
        path.move(to: first)
        if moved.count < 3 {
            moved.dropFirst().forEach { path.line(to: $0) }
            return path
        }
        // Through the middle of each step, bending at the points: no corners.
        for index in 1..<(moved.count - 1) {
            let mid = CGPoint(x: (moved[index].x + moved[index + 1].x) / 2, y: (moved[index].y + moved[index + 1].y) / 2)
            path.curve(to: mid, controlPoint1: moved[index], controlPoint2: moved[index])
        }
        path.line(to: moved[moved.count - 1])
        return path
    }

    /// Highlights, underlines or strikes out what was just selected, line by line.
    private func markSelection() {
        guard let model, let selection = currentSelection else { return }
        let kind: PDFAnnotationSubtype = switch model.tool {
        case .underline: .underline
        case .strike: .strikeOut
        default: .highlight
        }
        var made: [(PDFAnnotation, PDFPage)] = []
        for line in selection.selectionsByLine() {
            for page in line.pages {
                let bounds = line.bounds(for: page)
                guard bounds.width > 1, bounds.height > 1 else { continue }
                let mark = PDFAnnotation(bounds: bounds, forType: kind, withProperties: nil)
                mark.color = kind == .highlight ? model.markerColor.withAlphaComponent(0.45) : model.inkColor
                mark.quadrilateralPoints = [CGPoint(x: 0, y: bounds.height), CGPoint(x: bounds.width, y: bounds.height),
                                            CGPoint(x: 0, y: 0), CGPoint(x: bounds.width, y: 0)].map { NSValue(point: $0) }
                made.append((mark, page))
            }
        }
        clearSelection()
        model.add(made)
    }

    /// The line of the page's text under the point, ready to rewrite, and where in it the click was.
    private func textLine(at point: CGPoint, on page: PDFPage) -> (TextEditMark, Int)? {
        guard let line = page.selectionForLine(at: point) else { return nil }
        let bounds = line.bounds(for: page)
        guard bounds.insetBy(dx: -3, dy: -3).contains(point), let raw = line.string else { return nil }
        let text = raw.trimmingCharacters(in: .newlines)
        guard !text.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        // The letters' own font and colour, from the middle of the line.
        var font: NSFont?
        var color = NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 1)
        if let attributed = line.attributedString, attributed.length > 0 {
            let attributes = attributed.attributes(at: attributed.length / 2, effectiveRange: nil)
            font = attributes[.font] as? NSFont
            if let found = attributes[.foregroundColor] as? NSColor { color = found }
        }
        var size = font?.pointSize ?? bounds.height * 0.8
        // PDFKit names a stand-in font ("Helvetica") for most files: the file itself tells the real one, its size and
        // where the line's first letter sits.
        var typeface: NSFont?
        var origin: CGPoint?
        var angle: CGFloat = 0
        var fileFont = ""
        if let index = document?.index(for: page), index != NSNotFound, let (raw, runs) = model?.fileText(onPage: index),
           let first = runs.filter({ $0.size > 0.5 && $0.origin.y >= bounds.minY - 2 && $0.origin.y <= bounds.maxY + 1
                                     && $0.origin.x >= bounds.minX - 3 && $0.origin.x <= bounds.maxX - 1 }).min(by: { Self.along($0) < Self.along($1) }) {
            origin = first.origin
            angle = first.angle
            size = first.size
            typeface = first.font.map { PDFTools.pdfFont($0, in: raw, size: size, letters: text) }
            fileFont = PDFTools.plainName(first.font?["BaseFont"]?.name ?? "")
        }
        let mark = TextEditMark(line: bounds, before: text, font: typeface ?? PDFTools.matchingFont(font, size: size), textColor: color,
                                fill: PDFTools.paperColor(around: bounds, on: page), origin: origin,
                                sameFont: !fileFont.isEmpty && typeface?.fontName == fileFont, angle: angle)
        let range = line.range(at: 0, on: page)
        let clicked = page.characterIndex(at: point)
        let caret = range.location != NSNotFound && clicked >= range.location ? min(clicked - range.location, text.count) : text.count
        return (mark, caret)
    }

    /// How far along its own direction a piece of text starts: the leftmost on a level line, the lowest on a line
    /// running up a turned page.
    private static func along(_ run: PDFRaw.TextRun) -> CGFloat {
        run.origin.x * cos(run.angle) + run.origin.y * sin(run.angle)
    }

    private func askNote(_ text: String) -> String? {
        let alert = NSAlert()
        alert.messageText = L("Not", "Note")
        let scroll = NSTextView.scrollableTextView()
        scroll.frame = NSRect(x: 0, y: 0, width: 300, height: 110)
        scroll.hasVerticalScroller = false
        let view = scroll.documentView as? NSTextView
        view?.string = text
        view?.font = .systemFont(ofSize: NSFont.systemFontSize)
        alert.accessoryView = scroll
        alert.addButton(withTitle: L("Tamam", "OK"))
        alert.addButton(withTitle: L("Vazgeç", "Cancel"))
        alert.window.initialFirstResponder = view
        guard alert.runModal() == .alertFirstButtonReturn else { return nil }
        return view?.string.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func editNote(_ note: PDFAnnotation) {
        guard let text = askNote(note.contents ?? ""), text != note.contents else { return }
        model?.change(note) { $0.contents = text }
    }

    // MARK: Which marks can be picked

    static func resizable(_ annotation: PDFAnnotation) -> Bool {
        (annotation as? PageMark)?.resizable ?? ["Square", "Circle", "FreeText"].contains(annotation.type ?? "")
    }

    private func movable(_ annotation: PDFAnnotation) -> Bool {
        annotation is PageMark || ["FreeText", "Square", "Circle", "Line", "Ink", "Text", "Stamp"].contains(annotation.type ?? "")
    }

    private func movable(at point: CGPoint, on page: PDFPage) -> PDFAnnotation? {
        page.annotations.reversed().first { $0.bounds.insetBy(dx: -3, dy: -3).contains(point) && movable($0) }
    }

    /// The square at the selected mark's bottom right corner that resizes it, in this view's coordinates.
    func handle(of annotation: PDFAnnotation, on page: PDFPage) -> CGRect {
        let rect = convert(annotation.bounds, from: page)
        return CGRect(x: rect.maxX - 4, y: rect.minY - 4, width: 9, height: 9)
    }

    var isEditingText: Bool { field != nil }
    /// The mark under the typing box, which the overlay leaves out while it is typed in.
    var editingAnnotation: PDFAnnotation? { editing?.annotation }

    /// A changed line or a text box under the point.
    private func typed(at point: CGPoint, on page: PDFPage) -> PDFAnnotation? {
        page.annotations.reversed().first { ($0 is TextEditMark || $0.type == "FreeText") && $0.bounds.insetBy(dx: -2, dy: -2).contains(point) }
    }

    override func annotationsChanged(on page: PDFPage) {
        super.annotationsChanged(on: page)
        overlay.needsDisplay = true
    }

    // MARK: Typing

    private func beginEditing(_ annotation: PDFAnnotation, on page: PDFPage, new: Bool, caret: Int? = nil) {
        let mark = annotation as? TextEditMark
        let text = mark?.text ?? annotation.contents ?? ""
        let font = mark?.typeface ?? annotation.font ?? .systemFont(ofSize: 14)
        let field = NSTextField(string: text)
        field.isBordered = false
        field.isBezeled = false
        field.focusRingType = .none
        field.drawsBackground = true
        field.backgroundColor = mark?.fill ?? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.92)
        field.textColor = mark?.textColor ?? annotation.fontColor ?? .black
        field.font = PDFTools.resized(font, to: font.pointSize * scaleFactor)
        field.cell?.wraps = false
        field.cell?.isScrollable = true
        field.lineBreakMode = .byClipping
        field.delegate = self
        if !(annotation is PageMark) { annotation.shouldDisplay = false }
        annotationsChanged(on: page)
        editing = (annotation, page, .init(annotation), new)
        self.field = field
        addSubview(field, positioned: .below, relativeTo: overlay)
        placeField()
        let caretAt = NSRange(location: min(caret ?? text.utf16.count, text.utf16.count), length: 0)
        window?.makeFirstResponder(field)
        field.currentEditor()?.selectedRange = caretAt
        // Should anything take the keys back as the click ends, they come back to the box (with the caret kept).
        DispatchQueue.main.async { [weak self, weak field] in
            guard let self, let field, self.field === field, let window = self.window else { return }
            if (window.firstResponder as? NSTextView)?.delegate as? NSTextField !== field {
                window.makeFirstResponder(field)
                field.currentEditor()?.selectedRange = caretAt
            }
        }
        overlay.needsDisplay = true
    }

    /// Keeps the typing box over its line while the page scrolls or zooms.
    private func placeField() {
        guard let field, let (annotation, page, _, _) = editing else { return }
        let scale = scaleFactor
        let font = field.font ?? .systemFont(ofSize: 14)
        let textWidth = (field.stringValue as NSString).size(withAttributes: [.font: font]).width
        let lineHeight = ceil(font.ascender - font.descender + font.leading) + 4
        if let mark = annotation as? TextEditMark {
            let rect = convert(mark.line.offsetBy(dx: mark.shift.dx, dy: mark.shift.dy), from: page)
            let width = max(rect.width, textWidth) + 12 * scale
            field.frame = CGRect(x: rect.minX - 2, y: rect.midY - lineHeight / 2, width: width + 4, height: lineHeight)
        } else {
            let rect = convert(annotation.bounds, from: page)
            field.frame = CGRect(x: rect.minX, y: rect.midY - lineHeight / 2, width: max(120 * scale, textWidth + 24), height: lineHeight)
        }
    }

    func controlTextDidChange(_ notification: Notification) {
        placeField()
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        if selector == #selector(NSResponder.insertNewline(_:)) {
            endEditing(commit: true)
            return true
        }
        if selector == #selector(NSResponder.cancelOperation(_:)) {
            endEditing(commit: false)
            return true
        }
        return false
    }

    func controlTextDidEndEditing(_ notification: Notification) {
        endEditing(commit: true)
    }

    func endEditing(commit: Bool) {
        guard let field, let (annotation, page, before, new) = editing else { return }
        editing = nil
        self.field = nil
        let text = field.stringValue
        field.delegate = nil
        field.removeFromSuperview()
        if !(annotation is PageMark) { annotation.shouldDisplay = true }
        if window?.firstResponder == nil || window?.firstResponder is NSText { window?.makeFirstResponder(self) }
        defer {
            annotationsChanged(on: page)
            overlay.needsDisplay = true
        }
        guard let model else { return }
        if let mark = annotation as? TextEditMark {
            if new {
                page.removeAnnotation(mark)
                guard commit, text != mark.before else { return }
                mark.text = text
                model.add(mark, to: page)
            } else if commit, text != mark.text {
                model.change(mark) { ($0 as? TextEditMark)?.text = text }
            }
            return
        }
        // A text box: as wide as its words.
        let font = annotation.font ?? .systemFont(ofSize: 14)
        let size = (text as NSString).size(withAttributes: [.font: font])
        let height = ceil(font.ascender - font.descender + font.leading) + 4
        let fitted = CGRect(x: annotation.bounds.minX, y: annotation.bounds.maxY - height, width: ceil(size.width) + 10, height: height)
        if new {
            page.removeAnnotation(annotation)
            guard commit, !text.trimmingCharacters(in: .whitespaces).isEmpty else { return }
            annotation.contents = text
            annotation.bounds = fitted
            model.add(annotation, to: page)
            model.select(annotation)
        } else if commit, text != annotation.contents {
            _ = before
            model.change(annotation) {
                $0.contents = text
                $0.bounds = fitted
            }
        }
    }
}

/// Draws the frame and resize corner of the selected mark over the pages; never takes a click.
@MainActor
final class EditorOverlay: NSView {
    weak var canvas: EditorCanvas?

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        drawMarks()
        drawSelection()
    }

    /// Changed text, pictures, signatures and blacked-out areas, drawn here at the screen's own sharpness (PDFKit
    /// would draw them from a small picture, blurred when zoomed in).
    private func drawMarks() {
        guard let canvas, let context = NSGraphicsContext.current?.cgContext else { return }
        for page in canvas.visiblePages {
            let marks = page.annotations.compactMap { $0 as? PageMark }.filter { $0 !== canvas.editingAnnotation }
            guard !marks.isEmpty else { continue }
            // Page coordinates to this view's, from where three points of the page land.
            let origin = convert(canvas.convert(CGPoint.zero, from: page), from: canvas)
            let x = convert(canvas.convert(CGPoint(x: 1, y: 0), from: page), from: canvas)
            let y = convert(canvas.convert(CGPoint(x: 0, y: 1), from: page), from: canvas)
            context.saveGState()
            context.clip(to: convert(canvas.convert(page.bounds(for: .cropBox), from: page), from: canvas))
            context.concatenate(CGAffineTransform(a: x.x - origin.x, b: x.y - origin.y, c: y.x - origin.x, d: y.y - origin.y, tx: origin.x, ty: origin.y))
            for mark in marks { mark.draw(with: .cropBox, in: context) }
            context.restoreGState()
        }
    }

    private func drawSelection() {
        guard let canvas, !canvas.isEditingText, let selected = canvas.model?.selected, let page = selected.page,
              canvas.document?.index(for: page) != NSNotFound else { return }
        let accent = NSColor(Theme.accent)
        let rect = convert(canvas.convert(selected.bounds, from: page), from: canvas).insetBy(dx: -2, dy: -2)
        let frame = NSBezierPath(rect: rect)
        frame.lineWidth = 1.5
        frame.setLineDash([4, 3], count: 2, phase: 0)
        accent.setStroke()
        frame.stroke()
        guard EditorCanvas.resizable(selected) else { return }
        let handle = NSBezierPath(roundedRect: convert(canvas.handle(of: selected, on: page), from: canvas), xRadius: 2, yRadius: 2)
        accent.setFill()
        handle.fill()
    }
}

