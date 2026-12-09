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

    /// `signing`: opens with the signature pad showing, to draw one.
    static func show(_ url: URL, signing: Bool = false) {
        if let already = open.first(where: { $0.model.url == url }) {
            already.show()
            if signing { already.model.signing = true }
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
        controller.model.signing = signing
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

    /// The letter that picks it (no ⌘), as in the screenshot editor where the tools are the same.
    var key: Character {
        switch self {
        case .select: "v"
        case .editText: "e"
        case .addText: "t"
        case .highlight: "h"
        case .underline: "u"
        case .strike: "s"
        case .draw: "p"
        case .rectangle: "r"
        case .oval: "o"
        case .arrow: "a"
        case .note: "n"
        case .redact: "b"
        }
    }

    /// A line under the tool's name in its tooltip: what it is for.
    var purpose: String {
        switch self {
        case .select: L("Bir işarete tıkla: taşı, köşesinden büyüt, ⌫ ile sil. Formları da buradan doldur.",
                        "Click a mark to move it, resize it from its corner or delete it with ⌫. Fill in forms here too.")
        case .editText: L("Sayfanın kendi yazısını değiştir: bir satıra tıkla, yaz, ↩. Eski yazı sayfadan gerçekten silinir.",
                          "Change the page's own text: click a line, type, ↩. The old words really leave the page.")
        case .addText: L("Sayfaya yeni yazı koy: bir yere tıkla ve yaz.", "Put new text on the page: click somewhere and type.")
        case .highlight: L("Metnin üstünden sürükle: fosforlu kalemle işaretler.", "Drag over text to mark it like a highlighter.")
        case .underline: L("Metnin üstünden sürükle: altını çizer.", "Drag over text to underline it.")
        case .strike: L("Metnin üstünden sürükle: üstünü çizer.", "Drag over text to strike it out.")
        case .draw: L("Elle serbestçe çiz ya da not düş.", "Draw freely, or scribble a note by hand.")
        case .rectangle: L("Bir yeri kutu içine al · ⇧ ile kare.", "Box something in · ⇧ for a square.")
        case .oval: L("Bir yeri daire içine al · ⇧ ile tam daire.", "Circle something · ⇧ for a round circle.")
        case .arrow: L("Bir yeri göster · ⇧ ile düz ya da 45°.", "Point at something · ⇧ for straight or 45°.")
        case .note: L("Yapışkan not ekle; üstüne gelince ya da çift tıklayınca okunur.", "Add a sticky note; read it by hovering or double-clicking.")
        case .redact: L("Gizlenecek alanı siyahla kapat. Kaydedince altındaki yazı ve görseller kalıcı olarak silinir.",
                        "Cover an area in black. When saved, the text and pictures under it are gone for good.")
        }
    }

    /// The tooltip: name, key, and what it does.
    var help: String { "\(title)  \(String(key).uppercased())\n\(purpose)" }

    /// A thin line after it in the bar, between groups of tools.
    var endsGroup: Bool { [.select, .addText, .strike, .arrow].contains(self) }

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

    /// The screenshot editor's colours, so both editors pick from the same pens.
    static var colors: [NSColor] { ShotInk.palette.map(\.nsColor) }

    let url: URL
    let document: PDFDocument
    var tool: EditTool = .select {
        didSet { canvas.toolChanged() }
    }
    var markerColor = ShotInk.palette[2].nsColor
    var inkColor = ShotInk.palette[0].nsColor
    var textColor = ShotInk.palette[6].nsColor
    /// Thin, medium or thick: lines and new text move together, as in the screenshot editor.
    var size: ShotSize = .medium
    var lineWidth: CGFloat { [1, 2, 3.5][size.rawValue - 1] }
    var fontSize: CGFloat { [11, 14, 20][size.rawValue - 1] }
    /// A short message over the page ("Saved"), gone after a moment.
    private(set) var toast: String?
    private(set) var selected: PDFAnnotation?
    private(set) var edited = false
    private(set) var canUndo = false
    private(set) var canRedo = false
    var pageIndex = 0
    var zoom: CGFloat = 1
    /// After the first save, the same file is written again.
    private(set) var output: URL?
    /// The signature pad is showing.
    var signing = false

    @ObservationIgnored let undo = UndoManager()
    @ObservationIgnored let canvas = EditorCanvas()
    @ObservationIgnored let thumbnails = PDFThumbnailView()
    /// The file read by our own reader, for where each line's letters sit and which font they are in.
    @ObservationIgnored private lazy var raw: PDFRaw? = (try? Data(contentsOf: url)).flatMap { try? PDFRaw($0) }
    @ObservationIgnored private var runs: [Int: [PDFRaw.TextRun]] = [:]

    /// The pieces of text page `index` draws, as the file itself says.
    func fileText(onPage index: Int) -> (raw: PDFRaw, runs: [PDFRaw.TextRun])? {
        guard let raw else { return nil }
        if let known = runs[index] { return (raw, known) }
        let found = raw.textRuns(ofPage: index)
        runs[index] = found
        return (raw, found)
    }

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

    func say(_ text: String) {
        toast = text
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.2))
            if self?.toast == text { self?.toast = nil }
        }
    }

    /// The size for the selected mark too: a line's width, a text box's letters.
    func setSize(_ new: ShotSize) {
        size = new
        guard let selected, selected.page != nil else { return }
        if selected.type == "FreeText" {
            let font = NSFont(descriptor: (selected.font ?? .systemFont(ofSize: 14)).fontDescriptor, size: fontSize)
            change(selected) {
                $0.font = font
                if let font {
                    let width = (($0.contents ?? "") as NSString).size(withAttributes: [.font: font]).width
                    let height = ceil(font.ascender - font.descender + font.leading) + 4
                    $0.bounds = CGRect(x: $0.bounds.minX, y: $0.bounds.maxY - height, width: ceil(width) + 10, height: height)
                }
            }
        } else if ["Square", "Circle", "Line", "Ink", "Underline", "StrikeOut"].contains(selected.type ?? "") {
            let width = lineWidth
            change(selected) {
                let border = ($0.border?.copy() as? PDFBorder) ?? PDFBorder()
                border.lineWidth = width
                $0.border = border
            }
        }
    }

    /// The colour the bottom bar shows: the selected mark's kind, else the tool's.
    var activePalette: Palette? {
        if let type = selected?.type {
            switch type {
            case "Highlight": return .marker
            case "FreeText": return .text
            case "Square", "Circle", "Line", "Ink", "Underline", "StrikeOut": return .ink
            default: break
            }
        }
        return tool.palette
    }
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
        let lineWidth: CGFloat?

        init(_ annotation: PDFAnnotation) {
            bounds = annotation.bounds
            contents = annotation.contents
            color = annotation.color
            fontColor = annotation.fontColor
            text = (annotation as? TextEditMark)?.text
            font = (annotation as? TextEditMark)?.typeface ?? annotation.font
            lineWidth = annotation.border?.lineWidth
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
            if let lineWidth, annotation.border?.lineWidth != lineWidth {
                let border = (annotation.border?.copy() as? PDFBorder) ?? PDFBorder()
                border.lineWidth = lineWidth
                annotation.border = border
            }
            annotation.bounds = bounds
        }
    }

    func performUndo() {
        canvas.endEditing(commit: true)
        guard undo.canUndo, saving == nil else { return }
        undo.undo()
        changed()
    }

    func performRedo() {
        canvas.endEditing(commit: true)
        guard undo.canRedo, saving == nil else { return }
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
        if let selected, saving == nil { remove(selected) }
    }

    // MARK: Pictures and signatures

    /// A picture placed in the middle of what's shown, as large as fits nicely; then it can be moved and resized.
    func place(_ image: CGImage, width preferred: CGFloat? = nil) {
        guard let page = canvas.currentPage else { return }
        let box = page.bounds(for: .cropBox)
        let visible = canvas.convert(canvas.bounds, to: page).intersection(box)
        let area = visible.isNull || visible.isEmpty ? box : visible
        // On a turned page the picture lies on its side in the page's own coordinates, so it stands upright on screen.
        let turns = page.rotation / 90
        let sideways = turns % 2 != 0
        let aspect = sideways ? CGFloat(image.width) / CGFloat(max(1, image.height)) : CGFloat(image.height) / CGFloat(max(1, image.width))
        var width = preferred.map { sideways ? $0 / max(aspect, 0.01) : $0 } ?? min(box.width * 0.5, CGFloat(sideways ? image.height : image.width) * 0.75)
        width = min(width, area.width * 0.9, area.height * 0.9 / max(aspect, 0.01))
        let size = CGSize(width: width, height: width * aspect)
        let mark = ImageMark(image: image, bounds: CGRect(x: area.midX - size.width / 2, y: area.midY - size.height / 2, width: size.width, height: size.height),
                             turns: turns)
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
            say(L("\(picked.lastPathComponent) açılamadı", "Couldn't open \(picked.lastPathComponent)"))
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

    /// How far saving has come: pages drawn of all. Nil when not saving.
    struct Progress: Equatable {
        var done = 0
        var total: Int
    }

    /// Saving runs on its own thread; meanwhile the pages can be looked at but not changed.
    private(set) var saving: Progress?
    var isSaving: Bool { saving != nil }
    /// The save under way, to wait for (closing the window waits for it).
    @ObservationIgnored private(set) var saveTask: Task<URL?, Never>?

    /// What the message over the page says: how far saving has come, else the last short message.
    var message: String? {
        guard let saving else { return toast }
        guard saving.done > 0 else { return L("Kaydediliyor…", "Saving…") }
        return L("Kaydediliyor… sayfa \(saving.done) / \(saving.total)", "Saving… page \(saving.done) of \(saving.total)")
    }

    /// Writes a new file next to the original (the same one again after the first save), or to `target`. What is on
    /// the pages is read in a moment; taking text out, drawing the pages again and writing the file run on another
    /// thread. Nil when a save is already under way; the task gives the file, or nil when it couldn't be saved.
    @discardableResult
    func save(to target: URL? = nil) -> Task<URL?, Never>? {
        guard saving == nil else { return nil }
        canvas.finishDrag()
        canvas.endEditing(commit: true)
        let target = target ?? output ?? FileTools.output(for: url, note: L("düzenlenmiş", "edited"), ext: "pdf")
        // The original stays as it was: writing over it would read and write the same file at once.
        guard !isOriginal(target) else {
            say(L("Asıl dosyanın üstüne yazılamaz; başka bir ad seç", "Can't write over the original; pick another name"))
            return nil
        }
        let edit = PDFTools.EditedPDF(document, original: url)
        saving = Progress(total: edit.pageCount)
        toast = nil
        let task = Task { [weak self] () -> URL? in
            let result = await Task.detached(priority: .userInitiated) { () -> Result<Int, Error> in
                Result {
                    try PDFTools.saveEdited(edit, to: target) { done, _ in
                        Task { @MainActor in self?.progressed(done) }
                    }
                }
            }.value
            return self?.saved(result, to: target)
        }
        saveTask = task
        return task
    }

    private func progressed(_ done: Int) {
        // A late word from the saving thread after it finished is dropped.
        guard var progress = saving, done > progress.done else { return }
        progress.done = done
        saving = progress
    }

    private func saved(_ result: Result<Int, Error>, to target: URL) -> URL? {
        saving = nil
        saveTask = nil
        switch result {
        case .success(let leftovers):
            output = target
            edited = false
            say(leftovers > 0 ? L("Kaydedildi · \(leftovers) satırın eskisi yalnızca örtüldü", "Saved · \(leftovers) old lines could only be covered")
                              : L("Kaydedildi: \(target.lastPathComponent)", "Saved: \(target.lastPathComponent)"))
            return target
        case .failure(let error):
            say(L("Kaydedilemedi: \(error.localizedDescription)", "Couldn't save: \(error.localizedDescription)"))
            return nil
        }
    }

    /// Asks where to save.
    func saveAs(in window: NSWindow?) {
        guard saving == nil else { return }
        canvas.endEditing(commit: true)
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.directoryURL = (output ?? url).deletingLastPathComponent()
        panel.nameFieldStringValue = (output ?? FileTools.output(for: url, note: L("düzenlenmiş", "edited"), ext: "pdf")).lastPathComponent
        let done: (NSApplication.ModalResponse) -> Void = { [weak self] response in
            guard response == .OK, let picked = panel.url else { return }
            self?.save(to: picked)
        }
        if let window { panel.beginSheetModal(for: window, completionHandler: done) } else { done(panel.runModal()) }
    }

    /// `target` is the opened file itself, however its path is written: other capitals ("Letter.pdf" for
    /// "letter.pdf" on a Mac's disk), or through a link.
    private func isOriginal(_ target: URL) -> Bool {
        if target.standardizedFileURL == url.standardizedFileURL { return true }
        let key: Set<URLResourceKey> = [.fileResourceIdentifierKey]
        guard let mine = try? url.resourceValues(forKeys: key).fileResourceIdentifier,
              let theirs = try? target.resourceValues(forKeys: key).fileResourceIdentifier else { return false }
        return mine.isEqual(theirs)
    }

    func revealSaved() {
        if let output { NSWorkspace.shared.activateFileViewerSelecting([output]) }
    }
}

@MainActor
final class EditorController: NSObject, NSWindowDelegate {
    let model: EditorModel
    private var window: NSWindow?
    /// Asked to close while saving: closes once the save is done.
    private var closing = false

    init(model: EditorModel) {
        self.model = model
    }

    func show() {
        if let window {
            NSApp.activate()
            window.makeKeyAndOrderFront(nil)
            return
        }
        let view = EditorView(model: model, save: { [weak self] in self?.save() },
                              saveAs: { [weak self] in self?.model.saveAs(in: self?.window) })
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        WindowChrome.apply(window)
        window.title = model.title
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.minSize = NSSize(width: 960, height: 520)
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
        model.save()
    }

    /// Closing while a save is under way waits for it, so a half-written file is never left behind: the window
    /// closes once the file is written, and stays open (with the reason) if it couldn't be.
    private func closeWhenSaved(_ task: Task<URL?, Never>) {
        guard !closing else { return }
        closing = true
        Task { [weak self] in
            let saved = await task.value
            self?.closing = false
            if saved != nil { self?.window?.performClose(nil) }
        }
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        if let task = model.saveTask {
            closeWhenSaved(task)
            return false
        }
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
            if let task = model.save() { closeWhenSaved(task) }
            return false
        case .alertThirdButtonReturn: return true
        default: return false
        }
    }

    func windowWillClose(_ notification: Notification) {
        PDFEditor.closed(self)
    }
}
