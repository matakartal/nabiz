// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import Observation
import PDFKit
import SwiftUI

/// A PDF opened to change: rewrite its own text, add text, highlight, underline, strike out, draw, add shapes,
/// notes, pictures and a signature, black out areas, fill in its forms. Saves a new file next to the original.
@MainActor
enum PDFEditor {
    private static var open: [EditorController] = []

    static func show(_ url: URL) {
        if let already = open.first(where: { $0.model.url == url }) {
            already.show()
            return
        }
        guard let document = PDFDocument(url: url) else {
            Monitor.panelActions.flash(L("\(url.lastPathComponent) açılamadı", "Couldn't open \(url.lastPathComponent)"))
            return
        }
        guard !document.isLocked else {
            Monitor.panelActions.flash(L("Şifreli: önce kilidini aç", "It has a password: unlock it first"))
            return
        }
        let controller = EditorController(model: EditorModel(url: url, document: document))
        open.append(controller)
        controller.show()
    }

    static func closed(_ controller: EditorController) {
        open.removeAll { $0 === controller }
    }
}

enum EditTool: String, CaseIterable, Identifiable {
    case select, editText, addText, highlight, underline, strike, draw, rectangle, oval, arrow, note, redact

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .select: "cursorarrow"
        case .editText: "character.cursor.ibeam"
        case .addText: "textformat"
        case .highlight: "highlighter"
        case .underline: "underline"
        case .strike: "strikethrough"
        case .draw: "pencil.tip"
        case .rectangle: "rectangle"
        case .oval: "circle"
        case .arrow: "arrow.up.right"
        case .note: "note.text"
        case .redact: "rectangle.inset.filled"
        }
    }

    var title: String {
        switch self {
        case .select: L("Seç ve taşı", "Select and move")
        case .editText: L("Metni değiştir", "Change the text")
        case .addText: L("Yazı ekle", "Add text")
        case .highlight: L("Vurgula", "Highlight")
        case .underline: L("Altını çiz", "Underline")
        case .strike: L("Üstünü çiz", "Strike out")
        case .draw: L("Kalem", "Pen")
        case .rectangle: L("Dikdörtgen", "Rectangle")
        case .oval: L("Daire", "Oval")
        case .arrow: L("Ok", "Arrow")
        case .note: L("Not", "Note")
        case .redact: L("Karart", "Black out")
        }
    }

    /// What to do with it, shown at the bottom.
    var hint: String {
        switch self {
        case .select: L("Tıkla: seç · sürükle: taşı · köşeden: büyüt · çift tık: yazıyı değiştir · ⌫: sil · formlar doldurulabilir",
                        "Click: select · drag: move · corner: resize · double-click: change the text · ⌫: delete · forms can be filled in")
        case .editText: L("Değiştirmek istediğin satıra tıkla, yaz, Return'e bas · boş bırakırsan satır silinir",
                          "Click the line to change, type, press Return · leave it empty to delete the line")
        case .addText: L("Yazının gideceği yere tıkla", "Click where the text goes")
        case .highlight, .underline, .strike: L("Metnin üstünden sürükle", "Drag over the text")
        case .draw: L("Sürükleyerek çiz", "Drag to draw")
        case .rectangle, .oval, .arrow: L("Sürükleyerek çiz · ⇧: kare, daire ya da düz", "Drag to draw · ⇧: square, circle or straight")
        case .note: L("Notun gideceği yere tıkla", "Click where the note goes")
        case .redact: L("Kapatılacak alanı sürükle · kaydedince altındaki her şey kalıcı olarak silinir",
                        "Drag over the area · when saved, everything under it is gone for good")
        }
    }

    /// The colour it draws with: highlights, pens and shapes, or text.
    var palette: EditorModel.Palette? {
        switch self {
        case .highlight: .marker
        case .underline, .strike, .draw, .rectangle, .oval, .arrow: .ink
        case .addText: .text
        default: nil
        }
    }
}

@MainActor
@Observable
final class EditorModel {
    enum Palette { case marker, ink, text }

    /// The colours to pick from: the paper's black and the usual pens.
    static let colors: [NSColor] = [
        NSColor(srgbRed: 0.1, green: 0.1, blue: 0.1, alpha: 1),
        NSColor(srgbRed: 0.9, green: 0.22, blue: 0.21, alpha: 1),
        NSColor(srgbRed: 0.16, green: 0.4, blue: 0.9, alpha: 1),
        NSColor(srgbRed: 0.13, green: 0.65, blue: 0.35, alpha: 1),
        NSColor(srgbRed: 1, green: 0.84, blue: 0.04, alpha: 1),
        NSColor(srgbRed: 1, green: 0.45, blue: 0.75, alpha: 1),
    ]

    let url: URL
    let document: PDFDocument
    var tool: EditTool = .select {
        didSet { canvas.toolChanged() }
    }
    var markerColor = colors[4]
    var inkColor = colors[1]
    var textColor = colors[0]
    var fontSize: CGFloat = 14
    var lineWidth: CGFloat = 2
    private(set) var selected: PDFAnnotation?
    private(set) var edited = false
    private(set) var canUndo = false
    private(set) var canRedo = false
    var pageIndex = 0
    var zoom: CGFloat = 1
    /// After the first save, the same file is written again.
    private(set) var output: URL?

    @ObservationIgnored let undo = UndoManager()
    @ObservationIgnored let canvas = EditorCanvas()
    @ObservationIgnored let thumbnails = PDFThumbnailView()

    init(url: URL, document: PDFDocument) {
        self.url = url
        self.document = document
        undo.groupsByEvent = false
        canvas.model = self
        canvas.document = document
        thumbnails.pdfView = canvas
        thumbnails.thumbnailSize = CGSize(width: 76, height: 100)
        thumbnails.maximumNumberOfColumns = 1
        thumbnails.backgroundColor = .clear
        thumbnails.allowsDragging = false
        for scroll in EditorCanvas.scrollViews(in: thumbnails) {
            scroll.hasVerticalScroller = false
            scroll.hasHorizontalScroller = false
        }
    }

    var title: String { url.deletingPathExtension().lastPathComponent }
    var pageCount: Int { document.pageCount }

    func color(for palette: Palette) -> NSColor {
        switch palette {
        case .marker: markerColor
        case .ink: inkColor
        case .text: textColor
        }
    }

    func setColor(_ color: NSColor, for palette: Palette) {
        switch palette {
        case .marker: markerColor = color
        case .ink: inkColor = color
        case .text: textColor = color
        }
        // The selected mark takes the colour too.
        guard let selected, let page = selected.page else { return }
        if selected.type == "FreeText", palette == .text {
            change(selected) { $0.fontColor = color }
        } else if ["Square", "Circle", "Line", "Ink"].contains(selected.type ?? ""), palette == .ink {
            change(selected) { $0.color = color }
        } else if ["Highlight", "Underline", "StrikeOut"].contains(selected.type ?? ""), palette != .text {
            change(selected) { $0.color = selected.type == "Highlight" ? color.withAlphaComponent(0.45) : color }
        }
        canvas.annotationsChanged(on: page)
    }

    // MARK: Changes that can be undone

    private func step(_ name: String, undo action: @escaping @MainActor (EditorModel) -> Void) {
        let replaying = undo.isUndoing || undo.isRedoing
        if !replaying { undo.beginUndoGrouping() }
        undo.registerUndo(withTarget: self) { model in MainActor.assumeIsolated { action(model) } }
        undo.setActionName(name)
        if !replaying { undo.endUndoGrouping() }
        changed()
    }

    func add(_ annotation: PDFAnnotation, to page: PDFPage) {
        page.addAnnotation(annotation)
        step(L("Ekle", "Add")) { $0.remove(annotation) }
        canvas.annotationsChanged(on: page)
    }

    /// Several at once (a highlight over many lines), undone together.
    func add(_ list: [(PDFAnnotation, PDFPage)]) {
        guard !list.isEmpty else { return }
        for (annotation, page) in list {
            page.addAnnotation(annotation)
            canvas.annotationsChanged(on: page)
        }
        step(L("Ekle", "Add")) { model in
            for (annotation, page) in list {
                page.removeAnnotation(annotation)
                model.canvas.annotationsChanged(on: page)
            }
            model.step(L("Sil", "Delete")) { $0.add(list) }
        }
    }

    func remove(_ annotation: PDFAnnotation) {
        guard let page = annotation.page else { return }
        page.removeAnnotation(annotation)
        if selected === annotation { select(nil) }
        step(L("Sil", "Delete")) { $0.add(annotation, to: page) }
        canvas.annotationsChanged(on: page)
    }

    /// Any change to a mark: `apply` does it, and undo puts the mark back as it was.
    func change(_ annotation: PDFAnnotation, _ apply: (PDFAnnotation) -> Void) {
        let before = Snapshot(annotation)
        apply(annotation)
        changed(annotation, from: before)
    }

    /// The mark was changed already (dragged, resized, retyped); undo puts `before` back.
    func changed(_ annotation: PDFAnnotation, from before: Snapshot) {
        guard Snapshot(annotation) != before else { return }
        step(L("Değiştir", "Change")) { model in
            let now = Snapshot(annotation)
            before.restore(annotation)
            model.changed(annotation, from: now)
            if let page = annotation.page { model.canvas.annotationsChanged(on: page) }
        }
        if let page = annotation.page { canvas.annotationsChanged(on: page) }
    }

    /// What a change can put back.
    struct Snapshot: Equatable {
        let bounds: CGRect
        let contents: String?
        let color: NSColor
        let fontColor: NSColor?
        let text: String?
        let font: NSFont?

        init(_ annotation: PDFAnnotation) {
            bounds = annotation.bounds
            contents = annotation.contents
            color = annotation.color
            fontColor = annotation.fontColor
            text = (annotation as? TextEditMark)?.text
            font = (annotation as? TextEditMark)?.typeface ?? annotation.font
        }

        func restore(_ annotation: PDFAnnotation) {
            if let mark = annotation as? TextEditMark {
                if let font { mark.typeface = font }
                if let text { mark.text = text }
            } else if let font {
                annotation.font = font
            }
            annotation.contents = contents
            annotation.color = color
            if let fontColor { annotation.fontColor = fontColor }
            annotation.bounds = bounds
        }
    }

    func performUndo() {
        canvas.endEditing(commit: true)
        guard undo.canUndo else { return }
        undo.undo()
        changed()
    }

    func performRedo() {
        canvas.endEditing(commit: true)
        guard undo.canRedo else { return }
        undo.redo()
        changed()
    }

    private func changed() {
        edited = true
        canUndo = undo.canUndo
        canRedo = undo.canRedo
        canvas.overlay.needsDisplay = true
    }

    // MARK: Selection

    func select(_ annotation: PDFAnnotation?) {
        selected = annotation
        canvas.overlay.needsDisplay = true
    }

    func deleteSelected() {
        if let selected { remove(selected) }
    }

    // MARK: Pictures and signatures

    /// A picture placed in the middle of what's shown, as large as fits nicely; then it can be moved and resized.
    func place(_ image: CGImage, width preferred: CGFloat? = nil) {
        guard let page = canvas.currentPage else { return }
        let box = page.bounds(for: .cropBox)
        let visible = canvas.convert(canvas.bounds, to: page).intersection(box)
        let area = visible.isNull || visible.isEmpty ? box : visible
        let aspect = CGFloat(image.height) / CGFloat(max(1, image.width))
        var width = preferred ?? min(box.width * 0.5, CGFloat(image.width) * 0.75)
        width = min(width, area.width * 0.9, area.height * 0.9 / max(aspect, 0.01))
        let size = CGSize(width: width, height: width * aspect)
        let mark = ImageMark(image: image, bounds: CGRect(x: area.midX - size.width / 2, y: area.midY - size.height / 2, width: size.width, height: size.height))
        add(mark, to: page)
        tool = .select
        select(mark)
    }

    func choosePicture() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.directoryURL = url.deletingLastPathComponent()
        guard panel.runModal() == .OK, let picked = panel.url else { return }
        guard let image = try? ImageTools.load(picked, maxPixels: 2400) else {
            Monitor.panelActions.flash(L("\(picked.lastPathComponent) açılamadı", "Couldn't open \(picked.lastPathComponent)"))
            return
        }
        place(image)
    }

    // MARK: Zoom and pages

    func zoom(by factor: CGFloat) {
        canvas.autoScales = false
        canvas.scaleFactor = min(6, max(0.2, canvas.scaleFactor * factor))
    }

    func fitWidth() {
        canvas.autoScales = true
    }

    // MARK: Saving

    /// Writes a new file next to the original (the same one again after the first save) and returns it.
    func save() -> URL? {
        canvas.endEditing(commit: true)
        let target = output ?? FileTools.output(for: url, note: L("düzenlenmiş", "edited"), ext: "pdf")
        do {
            let leftovers = try PDFTools.saveEdited(document, original: url, to: target)
            output = target
            edited = false
            if leftovers > 0 {
                Monitor.panelActions.flash(L("Kaydedildi · \(leftovers) satırın eskisi yalnızca örtüldü", "Saved · \(leftovers) old lines could only be covered"))
            }
            return target
        } catch {
            Monitor.panelActions.flash(L("Kaydedilemedi: \(error.localizedDescription)", "Couldn't save: \(error.localizedDescription)"))
            return nil
        }
    }
}

@MainActor
final class EditorController: NSObject, NSWindowDelegate {
    let model: EditorModel
    private var window: NSWindow?

    init(model: EditorModel) {
        self.model = model
    }

    func show() {
        if let window {
            NSApp.activate()
            window.makeKeyAndOrderFront(nil)
            return
        }
        let view = EditorView(model: model) { [weak self] in self?.save() }
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        WindowChrome.apply(window)
        window.title = model.title
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.minSize = NSSize(width: 760, height: 480)
        let screen = (NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main)?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let size = NSSize(width: min(1180, screen.width * 0.9), height: min(880, screen.height * 0.9))
        window.setContentSize(size)
        window.setFrameOrigin(NSPoint(x: screen.midX - size.width / 2, y: screen.midY - size.height / 2))
        self.window = window
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
        window.makeFirstResponder(model.canvas)
        // The launcher hands the focus back to the app before it as it closes; come to the front again after it.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak window] in
            NSApp.activate()
            window?.makeKeyAndOrderFront(nil)
        }
    }

    private func save() {
        guard let output = model.save() else { return }
        Monitor.panelActions.flash(L("Kaydedildi: \(output.lastPathComponent)", "Saved: \(output.lastPathComponent)"))
        NSWorkspace.shared.activateFileViewerSelecting([output])
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        model.canvas.endEditing(commit: true)
        guard model.edited else { return true }
        let alert = NSAlert()
        alert.messageText = L("Değişiklikler kaydedilsin mi?", "Save the changes?")
        alert.informativeText = L("Yeni bir PDF olarak, asıl dosyanın yanına kaydedilir.", "They're saved as a new PDF next to the original.")
        alert.addButton(withTitle: L("Kaydet", "Save"))
        alert.addButton(withTitle: L("Vazgeç", "Cancel"))
        alert.addButton(withTitle: L("Kaydetme", "Don't save"))
        switch alert.runModal() {
        case .alertFirstButtonReturn:
            save()
            return !model.edited
        case .alertThirdButtonReturn: return true
        default: return false
        }
    }

    func windowWillClose(_ notification: Notification) {
        PDFEditor.closed(self)
    }
}
