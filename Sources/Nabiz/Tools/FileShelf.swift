// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import Observation
import SwiftUI
import UniformTypeIdentifiers

/// A shelf for files on their way somewhere: shake the pointer while dragging files and it opens under the pointer.
/// Drop them in, go and find where they belong, then drag them out, all at once or one by one. Only where each file is
/// is kept, in memory; the files stay where they are. Also "File shelf" in the launcher.
@MainActor
@Observable
final class FileShelf {
    static let shared = FileShelf()

    private(set) var files: [URL] = []
    @ObservationIgnored private var panel: BarPanel?
    @ObservationIgnored private var monitor: Any?
    @ObservationIgnored private var shake = ShakeDetector()
    /// The drag pasteboard's count when the button went down: a new one means a drag really started.
    @ObservationIgnored private var dragCount = 0
    /// Whether this drag carries files; nil until that is known.
    @ObservationIgnored private var draggingFiles: Bool?
    /// Opened by a shake: it goes away again if nothing was dropped on it.
    @ObservationIgnored private var openedByShake = false

    var isVisible: Bool { panel?.isVisible == true }

    func update() {
        let on = Prefs.bool(Prefs.fileShelf)
        if on && monitor == nil { start() } else if !on && monitor != nil { stop() }
    }

    private func start() {
        monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp]) { event in
            let type = event.type, dx = event.deltaX, time = event.timestamp
            MainActor.assumeIsolated { FileShelf.shared.mouse(type, dx: dx, at: time) }
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }

    private func mouse(_ type: NSEvent.EventType, dx: CGFloat, at time: TimeInterval) {
        switch type {
        case .leftMouseDown:
            dragCount = NSPasteboard(name: .drag).changeCount
            draggingFiles = nil
            shake = ShakeDetector()
        case .leftMouseDragged:
            if draggingFiles == nil {
                // The drag pasteboard fills a few points into the drag; until then this isn't known yet.
                let pasteboard = NSPasteboard(name: .drag)
                guard pasteboard.changeCount != dragCount else { return }
                draggingFiles = pasteboard.types?.contains(.fileURL) == true
            }
            guard draggingFiles == true, !isVisible, shake.add(dx, at: time) else { return }
            openedByShake = true
            show()
        default:
            draggingFiles = nil
            // The drop lands a moment after the button comes up.
            guard openedByShake else { return }
            openedByShake = false
            Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(500))
                if self?.files.isEmpty == true { self?.hide() }
            }
        }
    }

    // MARK: Shelf

    /// Opens under the pointer, or keeps the spot it already has.
    func show() {
        let panel = panel ?? BarPanel()
        self.panel = panel
        let point = NSEvent.mouseLocation
        panel.show(FileShelfView(shelf: self), near: NSPoint(x: point.x, y: point.y - Theme.Spacing.xl))
    }

    func toggle() {
        if isVisible { hide() } else { show() }
    }

    func hide() {
        panel?.orderOut(nil)
    }

    func add(_ urls: [URL]) {
        openedByShake = false
        for url in urls where url.isFileURL && !files.contains(url) { files.append(url) }
        resize()
    }

    /// After a drag out of the shelf: what went is taken off; an empty shelf closes.
    func dragged(_ urls: [URL]) {
        files.removeAll { urls.contains($0) }
        if files.isEmpty { hide() } else { resize() }
    }

    func clear() {
        files = []
        hide()
    }

    func copy() {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.writeObjects(files as [NSURL])
        Monitor.panelActions.flash(L("Dosyalar kopyalandı; Finder'da ⌘V ile yapıştır", "Files copied; paste them in Finder with ⌘V"))
    }

    /// The new files take the place of the ones they were made from, ready to be dragged out.
    func convert(_ operation: FileConvert.Operation) {
        let sources = files
        FileConvert.perform(operation, on: sources) { [weak self] made in
            guard let self, !made.isEmpty else { return }
            files.removeAll { sources.contains($0) }
            for url in made where !files.contains(url) { files.append(url) }
            resize()
        }
    }

    func reveal() {
        NSWorkspace.shared.activateFileViewerSelecting(files)
    }

    func share() {
        guard let view = panel?.contentView else { return }
        NSSharingServicePicker(items: files).show(relativeTo: view.bounds, of: view, preferredEdge: .minY)
    }

    /// The panel follows its content's size as files come and go.
    private func resize() {
        guard isVisible, let frame = panel?.frame else { return }
        panel?.show(FileShelfView(shelf: self), near: NSPoint(x: frame.midX, y: frame.minY - Theme.Spacing.m))
    }
}

/// A shake: the pointer turns back and forth quickly, at least four times within 0.8 s, each leg 24 points or more.
struct ShakeDetector {
    private var direction: CGFloat = 0
    private var leg: CGFloat = 0
    private var turns: [TimeInterval] = []

    mutating func add(_ dx: CGFloat, at time: TimeInterval) -> Bool {
        guard dx != 0 else { return false }
        let sign: CGFloat = dx > 0 ? 1 : -1
        if sign == direction {
            leg += abs(dx)
            return false
        }
        if direction != 0 && leg >= 24 { turns.append(time) }
        direction = sign
        leg = abs(dx)
        turns.removeAll { time - $0 > 0.8 }
        guard turns.count >= 4 else { return false }
        turns = []
        return true
    }
}

private struct FileShelfView: View {
    let shelf: FileShelf
    @State private var targeted = false

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            HStack(spacing: Theme.Spacing.s) {
                Image(systemName: "tray.full").font(Theme.body).foregroundStyle(Theme.textMuted)
                Text(shelf.files.isEmpty ? L("Dosya rafı", "File shelf") : L("\(shelf.files.count) dosya", "\(shelf.files.count) files"))
                    .font(Theme.bodyStrong)
                Spacer(minLength: Theme.Spacing.s)
                if !shelf.files.isEmpty {
                    Menu {
                        Button(L("Paylaş…", "Share…")) { shelf.share() }
                        Button(L("Kopyala", "Copy")) { shelf.copy() }
                        Button(L("Finder'da göster", "Show in Finder")) { shelf.reveal() }
                        let operations = FileConvert.operations(for: shelf.files)
                        if !operations.isEmpty {
                            Divider()
                            ForEach(operations, id: \.self) { operation in
                                Button(operation.title) { shelf.convert(operation) }
                            }
                        }
                        Divider()
                        Button(L("Rafı boşalt", "Empty the shelf")) { shelf.clear() }
                    } label: {
                        Image(systemName: "ellipsis.circle").font(Theme.body)
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .accessibilityLabel(L("Raf eylemleri", "Shelf actions"))
                }
                Button { shelf.clear() } label: { Image(systemName: "xmark").font(Theme.small) }
                    .buttonStyle(TextButtonStyle(color: Theme.textMuted))
                    .help(L("Kapat ve boşalt (dosyalar yerinde kalır)", "Close and empty it (the files stay where they are)"))
                    .accessibilityLabel(L("Kapat", "Close"))
            }
            if shelf.files.isEmpty {
                Text(L("Dosyaları buraya bırak", "Drop files here"))
                    .font(Theme.small).foregroundStyle(Theme.textMuted)
                    .frame(maxWidth: .infinity, minHeight: Theme.launcherRow * 2)
                    .overlay(RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous)
                        .strokeBorder(Theme.hairline, style: StrokeStyle(lineWidth: 1, dash: [Theme.Spacing.xs])))
            } else {
                // The whole pile at once.
                FileDragArea(urls: shelf.files) { shelf.dragged($0) } content: {
                    HStack(spacing: Theme.Spacing.s) {
                        Image(nsImage: NSWorkspace.shared.icon(forFiles: shelf.files.map(\.path)) ?? NSWorkspace.shared.icon(for: .data))
                            .resizable().frame(width: Theme.launcherRow, height: Theme.launcherRow)
                        Text(L("Hepsini sürükle", "Drag them all")).font(Theme.body)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, Theme.Spacing.s)
                    .frame(height: Theme.launcherRow + Theme.Spacing.s)
                    .background(Theme.hover, in: RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous))
                }
                ForEach(shelf.files.prefix(6), id: \.self) { url in
                    FileDragArea(urls: [url]) { shelf.dragged($0) } content: {
                        HStack(spacing: Theme.Spacing.s) {
                            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                                .resizable().frame(width: Theme.menuIcon, height: Theme.menuIcon)
                            Text(verbatim: url.lastPathComponent).font(Theme.body).lineLimit(1).truncationMode(.middle)
                            Spacer(minLength: 0)
                        }
                        .frame(height: Theme.menuRow)
                        .padding(.horizontal, Theme.Spacing.s)
                        .help(url.path)
                    }
                }
                if shelf.files.count > 6 {
                    Text(L("ve \(shelf.files.count - 6) dosya daha", "and \(shelf.files.count - 6) more"))
                        .font(Theme.small).foregroundStyle(Theme.textMuted).padding(.horizontal, Theme.Spacing.s)
                }
            }
        }
        .padding(Theme.Spacing.s)
        .frame(width: Theme.paletteWidth * 0.8)
        .background(targeted ? Theme.hover : .clear)
        .onDrop(of: [.fileURL], isTargeted: $targeted) { providers in
            for provider in providers {
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    guard let url else { return }
                    Task { @MainActor in FileShelf.shared.add([url]) }
                }
            }
            return !providers.isEmpty
        }
    }
}

/// Lets files be dragged out of the shelf to Finder, Mail, a browser or anywhere that takes files.
private struct FileDragArea<Content: View>: NSViewRepresentable {
    let urls: [URL]
    let done: ([URL]) -> Void
    @ViewBuilder let content: () -> Content

    func makeNSView(context: Context) -> DragSourceView {
        let view = DragSourceView()
        let hosting = NSHostingView(rootView: AnyView(content()))
        hosting.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(hosting)
        NSLayoutConstraint.activate([
            hosting.leadingAnchor.constraint(equalTo: view.leadingAnchor), hosting.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hosting.topAnchor.constraint(equalTo: view.topAnchor), hosting.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        update(view)
        return view
    }

    func updateNSView(_ view: DragSourceView, context: Context) {
        (view.subviews.first as? NSHostingView<AnyView>)?.rootView = AnyView(content())
        update(view)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: DragSourceView, context: Context) -> CGSize? {
        let fitting = nsView.subviews.first?.fittingSize ?? .zero
        return CGSize(width: proposal.width ?? fitting.width, height: fitting.height)
    }

    private func update(_ view: DragSourceView) {
        view.urls = urls
        view.done = done
    }
}

final class DragSourceView: NSView, NSDraggingSource {
    var urls: [URL] = []
    var done: ([URL]) -> Void = { _ in }
    private var downAt: NSPoint?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    // The hosted label underneath only draws; the drag starts here.
    override func hitTest(_ point: NSPoint) -> NSView? { frame.contains(point) ? self : nil }

    override func mouseDown(with event: NSEvent) { downAt = event.locationInWindow }

    override func mouseDragged(with event: NSEvent) {
        guard let downAt, hypot(event.locationInWindow.x - downAt.x, event.locationInWindow.y - downAt.y) > 3, !urls.isEmpty else { return }
        self.downAt = nil
        let start = convert(event.locationInWindow, from: nil)
        let items = urls.enumerated().map { index, url -> NSDraggingItem in
            let item = NSDraggingItem(pasteboardWriter: url as NSURL)
            let icon = NSWorkspace.shared.icon(forFile: url.path)
            let edge = Theme.launcherRow
            // A small fanned pile under the pointer.
            let offset = CGFloat(min(index, 4)) * Theme.Spacing.xs
            item.setDraggingFrame(NSRect(x: start.x - edge / 2 + offset, y: start.y - edge / 2 - offset, width: edge, height: edge), contents: icon)
            return item
        }
        beginDraggingSession(with: items, event: event, source: self)
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .outsideApplication ? [.copy, .move, .link, .generic] : []
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        guard operation != [] else { return }
        let moved = urls
        MainActor.assumeIsolated { done(moved) }
    }
}
