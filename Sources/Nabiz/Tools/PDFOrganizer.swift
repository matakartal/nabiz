// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import Observation
import PDFKit
import SwiftUI
import UniformTypeIdentifiers

/// Every page of one or more PDFs (and pictures) as a grid: drag to reorder, select to rotate, delete or save apart,
/// drop more files in, undo. Saves a new PDF next to the first file; the originals stay as they were.
@MainActor
enum PDFOrganizer {
    private static var open: [OrganizerController] = []

    static func show(_ urls: [URL]) {
        let model = OrganizerModel()
        let failed = model.add(urls)
        guard !model.pages.isEmpty else {
            Monitor.panelActions.flash(failed.first.map { L("\($0) açılamadı", "Couldn't open \($0)") } ?? L("Sayfa yok", "No pages"))
            return
        }
        let controller = OrganizerController(model: model)
        open.append(controller)
        controller.show()
    }

    static func closed(_ controller: OrganizerController) {
        open.removeAll { $0 === controller }
    }
}

@MainActor
@Observable
final class OrganizerModel {
    /// One page in the grid: which file it comes from, which page there, and how much more it is turned.
    struct Page: Identifiable, Equatable {
        let id = UUID()
        let source: Int
        let index: Int
        /// Quarter turns clockwise, on top of the page's own.
        var turns = 0
    }

    struct Source {
        let url: URL
        let document: PDFDocument
    }

    private(set) var sources: [Source] = []
    private(set) var pages: [Page] = []
    var selection: Set<Page.ID> = []
    /// Where shift-click extends the selection from.
    private var anchor: Page.ID?
    private var history: [[Page]] = []
    /// The grid changed since the last save.
    private(set) var edited = false
    @ObservationIgnored private var thumbnails: [String: NSImage] = [:]

    var canUndo: Bool { !history.isEmpty }
    var title: String {
        sources.count == 1 ? sources[0].url.deletingPathExtension().lastPathComponent : L("\(sources.count) dosya", "\(sources.count) files")
    }

    // MARK: Files

    /// Adds the files' pages at the end (or before `before`); returns the names of files that couldn't be read.
    @discardableResult
    func add(_ urls: [URL], before: Page.ID? = nil) -> [String] {
        var failed: [String] = []
        var added: [Page] = []
        for url in urls {
            guard let document = Self.open(url) else { failed.append(url.lastPathComponent); continue }
            sources.append(Source(url: url, document: document))
            added += (0..<document.pageCount).map { Page(source: sources.count - 1, index: $0) }
        }
        guard !added.isEmpty else { return failed }
        if !pages.isEmpty { remember() }
        let at = before.flatMap { id in pages.firstIndex { $0.id == id } } ?? pages.count
        let first = pages.isEmpty
        pages.insert(contentsOf: added, at: at)
        // Pages added later are picked, so they can be moved at once; the file opened first starts with none.
        selection = first ? [] : Set(added.map(\.id))
        return failed
    }

    /// A file as pages: a PDF (not locked), or a picture as a page of its own. Nil when it can't be read.
    nonisolated static func open(_ url: URL) -> PDFDocument? {
        if url.pathExtension.lowercased() == "pdf" {
            guard let document = PDFDocument(url: url), !document.isLocked else { return nil }
            return document
        }
        guard ImageTools.isImage(url), let image = NSImage(contentsOf: url), let page = PDFPage(image: image) else { return nil }
        let document = PDFDocument()
        document.insert(page, at: 0)
        return document
    }

    func page(_ page: Page) -> PDFPage? { sources[page.source].document.page(at: page.index) }

    /// A small picture of the page as it is now (its own turn; the extra turn is drawn on top).
    func thumbnail(_ page: Page) -> NSImage? {
        let key = "\(page.source)-\(page.index)"
        if let kept = thumbnails[key] { return kept }
        guard let pdfPage = self.page(page) else { return nil }
        let image = pdfPage.thumbnail(of: NSSize(width: 360, height: 360), for: .cropBox)
        thumbnails[key] = image
        return image
    }

    func name(of page: Page) -> String { sources[page.source].url.deletingPathExtension().lastPathComponent }

    // MARK: Changes

    private func remember() {
        history.append(pages)
        if history.count > 100 { history.removeFirst() }
        edited = true
    }

    func undo() {
        guard let last = history.popLast() else { return }
        pages = last
        selection = selection.filter { id in pages.contains { $0.id == id } }
        edited = true
    }

    /// The selected pages, or all of them when none is selected, in grid order.
    private var targets: [Page.ID] {
        let chosen = pages.filter { selection.contains($0.id) }.map(\.id)
        return chosen.isEmpty ? pages.map(\.id) : chosen
    }

    func rotate(_ turns: Int) {
        guard !pages.isEmpty else { return }
        remember()
        let ids = Set(targets)
        for index in pages.indices where ids.contains(pages[index].id) {
            pages[index].turns = ((pages[index].turns + turns) % 4 + 4) % 4
        }
    }

    func deleteSelected() {
        guard !selection.isEmpty, selection.count < pages.count else {
            if selection.count == pages.count { Monitor.panelActions.flash(L("En az bir sayfa kalmalı", "At least one page has to stay")) }
            return
        }
        remember()
        pages.removeAll { selection.contains($0.id) }
        selection = []
    }

    func duplicateSelected() {
        guard !selection.isEmpty else { return }
        remember()
        var copies: [Page.ID] = []
        var result: [Page] = []
        for page in pages {
            result.append(page)
            if selection.contains(page.id) {
                let copy = Page(source: page.source, index: page.index, turns: page.turns)
                result.append(copy)
                copies.append(copy.id)
            }
        }
        pages = result
        selection = Set(copies)
    }

    /// The dragged pages (the whole selection when a selected one is dragged) moved in front of `target`, or to the
    /// end when there is no target.
    func move(_ dragged: [Page.ID], before target: Page.ID?) {
        let moving = dragged.count == 1 && selection.contains(dragged[0]) ? pages.filter { selection.contains($0.id) }.map(\.id) : dragged
        let set = Set(moving)
        guard !set.isEmpty, target.map({ !set.contains($0) }) ?? true else { return }
        let block = pages.filter { set.contains($0.id) }
        guard !block.isEmpty else { return }
        remember()
        pages.removeAll { set.contains($0.id) }
        let at = target.flatMap { id in pages.firstIndex { $0.id == id } } ?? pages.count
        pages.insert(contentsOf: block, at: at)
        selection = set
    }

    /// Plain click: only this one; ⌘: add or remove it; ⇧: everything from the last click to here.
    func click(_ id: Page.ID, modifiers: NSEvent.ModifierFlags) {
        if modifiers.contains(.shift), let anchor, let from = pages.firstIndex(where: { $0.id == anchor }),
           let to = pages.firstIndex(where: { $0.id == id }) {
            selection.formUnion(pages[min(from, to)...max(from, to)].map(\.id))
        } else if modifiers.contains(.command) {
            if selection.contains(id) { selection.remove(id) } else { selection.insert(id) }
            anchor = id
        } else {
            selection = [id]
            anchor = id
        }
    }

    func selectAll() { selection = Set(pages.map(\.id)) }

    // MARK: Saving

    /// One page to write: which file, which page of it, and how much more it is turned. Plain facts, so the
    /// writing can run on another thread, which opens the files again for itself.
    struct Planned: Sendable {
        let url: URL
        let index: Int
        let turns: Int
    }

    /// How many pages are being saved; nil when not saving. Meanwhile the grid can't be changed.
    private(set) var saving: Int?
    var isSaving: Bool { saving != nil }

    /// A new PDF of these pages, turned as shown, with their notes and links. False when a file couldn't be opened
    /// again or the new one couldn't be written. Runs on any thread.
    nonisolated static func write(_ plan: [Planned], to output: URL) -> Bool {
        var opened: [URL: PDFDocument] = [:]
        let result = PDFDocument()
        var placed: [Planned] = []
        for planned in plan {
            guard let document = opened[planned.url] ?? open(planned.url) else { return false }
            opened[planned.url] = document
            guard let copy = document.page(at: planned.index)?.copy() as? PDFPage else { continue }
            copy.rotation = ((copy.rotation + planned.turns * 90) % 360 + 360) % 360
            result.insert(copy, at: result.pageCount)
            placed.append(planned)
        }
        // Links to other pages lead to where those pages are now (the first copy of a duplicated one).
        for (number, planned) in placed.enumerated() {
            guard let copy = result.page(at: number), let original = opened[planned.url]?.page(at: planned.index) else { continue }
            PDFTools.retargetLinks(on: copy, copiedFrom: original, in: result) { old in
                placed.firstIndex { $0.url == planned.url && $0.index == old }
            }
        }
        return result.write(to: output)
    }

    /// Writes the pages (or only the selected ones) to a new file next to the first one, on another thread; returns
    /// it. Nil when a save is already under way or it couldn't be written.
    func save(selectedOnly: Bool) async -> URL? {
        guard saving == nil else { return nil }
        let chosen = selectedOnly ? pages.filter { selection.contains($0.id) } : pages
        guard !chosen.isEmpty, let first = sources.first?.url else { return nil }
        let note = selectedOnly ? L("\(chosen.count) sayfa", "\(chosen.count) pages") : L("düzenlenmiş", "arranged")
        let output = FileTools.output(for: first, note: note, ext: "pdf")
        let plan = chosen.map { Planned(url: sources[$0.source].url, index: $0.index, turns: $0.turns) }
        saving = plan.count
        let written = await Task.detached(priority: .userInitiated) { Self.write(plan, to: output) }.value
        saving = nil
        guard written else {
            Monitor.panelActions.flash(L("Kaydedilemedi", "Couldn't save"))
            return nil
        }
        if !selectedOnly { edited = false }
        return output
    }
}

@MainActor
final class OrganizerController: NSObject, NSWindowDelegate {
    let model: OrganizerModel
    private var window: NSWindow?
    /// Asked to close while saving: closes once the save is done.
    private var closing = false

    init(model: OrganizerModel) {
        self.model = model
    }

    func show() {
        let view = OrganizerView(model: model) { [weak self] in self?.save(selectedOnly: $0) }
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        WindowChrome.apply(window)
        window.title = model.title
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.minSize = NSSize(width: 640, height: 420)
        let screen = (NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main)?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let size = NSSize(width: min(1080, screen.width * 0.85), height: min(760, screen.height * 0.85))
        window.setContentSize(size)
        window.setFrameOrigin(NSPoint(x: screen.midX - size.width / 2, y: screen.midY - size.height / 2))
        self.window = window
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }

    private func save(selectedOnly: Bool) {
        guard !model.isSaving else { return }
        Task { [weak self] in
            guard let self else { return }
            guard let output = await model.save(selectedOnly: selectedOnly) else {
                closing = false
                return
            }
            Monitor.panelActions.flash(L("Kaydedildi: \(output.lastPathComponent)", "Saved: \(output.lastPathComponent)"))
            NSWorkspace.shared.activateFileViewerSelecting([output])
            if closing {
                closing = false
                window?.performClose(nil)
            }
        }
    }

    /// Unsaved changes: ask before throwing them away. While saving, the window waits for the file to be written
    /// and closes then (it stays open if it couldn't be written).
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        if model.isSaving {
            closing = true
            return false
        }
        guard model.edited else { return true }
        let alert = NSAlert()
        alert.messageText = L("Değişiklikler kaydedilsin mi?", "Save the changes?")
        alert.informativeText = L("Yeni bir PDF olarak, ilk dosyanın yanına kaydedilir.", "They're saved as a new PDF next to the first file.")
        alert.addButton(withTitle: L("Kaydet", "Save"))
        alert.addButton(withTitle: L("Vazgeç", "Cancel"))
        alert.addButton(withTitle: L("Kaydetme", "Don't save"))
        switch alert.runModal() {
        case .alertFirstButtonReturn:
            closing = true
            save(selectedOnly: false)
            return false
        case .alertThirdButtonReturn: return true
        default: return false
        }
    }

    func windowWillClose(_ notification: Notification) {
        PDFOrganizer.closed(self)
    }
}

struct OrganizerView: View {
    @Bindable var model: OrganizerModel
    let save: (Bool) -> Void
    @State private var dropTarget: OrganizerModel.Page.ID?
    @State private var droppingFiles = false
    @AppStorage("organizerThumb") private var thumb = 150.0

    var body: some View {
        VStack(spacing: 0) {
            bar
            Rectangle().fill(Theme.hairline).frame(height: 1)
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: thumb, maximum: thumb + 40), spacing: Theme.Spacing.l)],
                          spacing: Theme.Spacing.l) {
                    ForEach(Array(model.pages.enumerated()), id: \.element.id) { number, page in
                        cell(page, number: number + 1)
                    }
                }
                .padding(Theme.Spacing.xl)
            }
            .scrollIndicators(.hidden)
            .background(droppingFiles ? Theme.hover : .clear)
            .contentShape(Rectangle())
            .onTapGesture { model.selection = [] }
            // Files dropped on the grid go at the end; on a page, in front of it (see the cell).
            .dropDestination(for: URL.self) { urls, _ in
                model.add(urls.filter(\.isFileURL))
                return true
            } isTargeted: { droppingFiles = $0 }
            Rectangle().fill(Theme.hairline).frame(height: 1)
            footer
        }
        // The bar sits in the title bar, next to the window buttons; the window itself is see-through, so the
        // view paints its own background.
        .ignoresSafeArea(.container, edges: .top)
        .background(MenuMaterial().ignoresSafeArea())
        .appearanceRoot(opaqueFill: Theme.surface)
        .background(shortcuts)
        // While saving, the grid shows what will be written and can't be changed.
        .disabled(model.isSaving)
    }

    private var bar: some View {
        HStack(spacing: BarButton.spacing) {
            Color.clear.frame(width: WindowChrome.trafficLights)
            Text(verbatim: model.title).font(Theme.bodyStrong).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: Theme.Spacing.m)
            BarButton(symbol: "plus", help: L("PDF ya da görsel ekle…", "Add a PDF or picture…")) { choose() }
            BarButton(symbol: "rotate.left", help: L("Sola döndür  ⌘L", "Rotate left  ⌘L")) { model.rotate(-1) }
            BarButton(symbol: "rotate.right", help: L("Sağa döndür  ⌘R", "Rotate right  ⌘R")) { model.rotate(1) }
            BarButton(symbol: "plus.square.on.square", help: L("Çoğalt  ⌘D", "Duplicate  ⌘D")) { model.duplicateSelected() }
                .disabled(model.selection.isEmpty)
            BarButton(symbol: "trash", help: L("Sil  ⌫", "Delete  ⌫")) { model.deleteSelected() }
                .disabled(model.selection.isEmpty)
            BarButton(symbol: "arrow.uturn.backward", help: L("Geri al  ⌘Z", "Undo  ⌘Z")) { model.undo() }
                .disabled(!model.canUndo)
        }
        .padding(.trailing, Theme.Spacing.m)
        .frame(height: 38)
    }

    private var footer: some View {
        HStack(spacing: Theme.Spacing.m) {
            if model.isSaving { ProgressView().controlSize(.small) }
            Text(verbatim: summary).font(Theme.small).foregroundStyle(Theme.textMuted).monospacedDigit()
            Slider(value: $thumb, in: 100...260).frame(width: 120).controlSize(.small)
                .help(L("Küçük resim boyutu", "Thumbnail size"))
            Spacer()
            if !model.selection.isEmpty {
                Button(L("Seçilenleri ayrı kaydet", "Save the selected apart")) { save(true) }
                    .buttonStyle(.text)
            }
            Button(L("Kaydet", "Save")) { save(false) }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut("s", modifiers: .command)
        }
        .padding(.horizontal, Theme.Spacing.l)
        .frame(height: 44)
    }

    private var summary: String {
        if let saving = model.saving { return L("\(saving) sayfa kaydediliyor…", "Saving \(saving) pages…") }
        let pages = L("\(model.pages.count) sayfa", "\(model.pages.count) pages")
        guard !model.selection.isEmpty else { return pages + L(" · sürükleyerek sırala, tıklayarak seç", " · drag to reorder, click to select") }
        return pages + L(" · \(model.selection.count) seçili", " · \(model.selection.count) selected")
    }

    private func cell(_ page: OrganizerModel.Page, number: Int) -> some View {
        let selected = model.selection.contains(page.id)
        return VStack(spacing: Theme.Spacing.xs) {
            ZStack {
                if let image = model.thumbnail(page) {
                    Image(nsImage: image)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .background(Color.white) // nabiz-ui: ignore — the paper a page is printed on, white in dark mode too
                        .overlay(Rectangle().strokeBorder(Theme.hairline, lineWidth: 1))
                        .rotationEffect(.degrees(Double(page.turns) * 90))
                        .animation(.easeOut(duration: 0.2), value: page.turns)
                        .padding(Theme.Spacing.s)
                }
            }
            .frame(width: thumb, height: thumb)
            .background(selected ? Theme.hover : .clear, in: RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous)
                .strokeBorder(selected ? Theme.accent : .clear, lineWidth: 2))
            // Where a dragged page will land: a line before this one.
            .overlay(alignment: .leading) {
                if dropTarget == page.id {
                    Capsule().fill(Theme.accent).frame(width: 3).offset(x: -Theme.Spacing.s)
                }
            }
            HStack(spacing: Theme.Spacing.xs) {
                Text(verbatim: "\(number)").font(selected ? Theme.smallStrong : Theme.small).monospacedDigit()
                if model.sources.count > 1 {
                    Text(verbatim: model.name(of: page)).font(Theme.small).foregroundStyle(Theme.textMuted)
                        .lineLimit(1).truncationMode(.middle)
                }
            }
            .frame(maxWidth: thumb)
        }
        .contentShape(Rectangle())
        .onTapGesture { model.click(page.id, modifiers: NSEvent.modifierFlags) }
        .draggable(page.id.uuidString) {
            if let image = model.thumbnail(page) {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fit).frame(width: 80, height: 80)
            }
        }
        .dropDestination(for: String.self) { ids, _ in
            model.move(ids.compactMap(UUID.init(uuidString:)), before: page.id)
            return true
        } isTargeted: { inside in
            if inside { dropTarget = page.id } else if dropTarget == page.id { dropTarget = nil }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("Sayfa \(number)", "Page \(number)"))
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .help(model.sources.count > 1 ? "\(model.name(of: page)) · \(page.index + 1)" : L("Sayfa \(page.index + 1)", "Page \(page.index + 1)"))
    }

    /// Keys with no button of their own.
    private var shortcuts: some View {
        Group {
            Button("") { model.deleteSelected() }.keyboardShortcut(.delete, modifiers: [])
            Button("") { model.selectAll() }.keyboardShortcut("a", modifiers: .command)
            Button("") { model.rotate(1) }.keyboardShortcut("r", modifiers: .command)
            Button("") { model.rotate(-1) }.keyboardShortcut("l", modifiers: .command)
            Button("") { model.duplicateSelected() }.keyboardShortcut("d", modifiers: .command)
            Button("") { model.undo() }.keyboardShortcut("z", modifiers: .command)
            Button("") { model.selection = [] }.keyboardShortcut(.escape, modifiers: [])
            Button("") { save(true) }.keyboardShortcut("s", modifiers: [.command, .shift])
        }
        .opacity(0)
        .frame(width: 0, height: 0)
        .accessibilityHidden(true)
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.pdf, .image]
        panel.allowsMultipleSelection = true
        panel.directoryURL = model.sources.first?.url.deletingLastPathComponent()
        guard panel.runModal() == .OK else { return }
        let failed = model.add(panel.urls)
        if let name = failed.first { Monitor.panelActions.flash(L("\(name) açılamadı", "Couldn't open \(name)")) }
    }
}
