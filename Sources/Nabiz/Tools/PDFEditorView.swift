// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import ImageIO
import PDFKit
import SwiftUI
import UniformTypeIdentifiers

/// Laid out like the screenshot editor: the tools along the top bar (level with the window buttons), the pages in
/// the middle, the current tool's colour and size along the bottom.
struct EditorView: View {
    @Bindable var model: EditorModel
    let save: () -> Void
    let saveAs: () -> Void
    @AppStorage("editorThumbnails") private var thumbnails = true
    @AppStorage("panelStyle") private var style = "material"
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geometry in
            let bar = max(geometry.safeAreaInsets.top, 38)
            VStack(spacing: 0) {
                topBar.frame(height: bar).disabled(model.isSaving)
                Rectangle().fill(Theme.hairline).frame(height: 1)
                HStack(spacing: 0) {
                    if thumbnails {
                        HostedView(view: model.thumbnails).frame(width: 116)
                        Rectangle().fill(Theme.hairline).frame(width: 1)
                    }
                    ZStack(alignment: .top) {
                        HostedView(view: model.canvas)
                            .background(style == "opaque" ? Theme.track : Theme.track.opacity(0.6))
                        if let toast = model.message {
                            Text(verbatim: toast)
                                .font(Theme.smallStrong).monospacedDigit()
                                .foregroundStyle(Theme.text)
                                .padding(.horizontal, Theme.Spacing.m)
                                .padding(.vertical, Theme.Spacing.xs + 2)
                                .background(MenuMaterial(blending: .withinWindow).clipShape(Capsule()))
                                .overlay(Capsule().strokeBorder(Theme.hairline))
                                .shadow(color: .black.opacity(0.15), radius: 8, y: 2)
                                .padding(.top, Theme.Spacing.m)
                                .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                        }
                    }
                    .animation(reduceMotion ? nil : .spring(duration: 0.3), value: model.message)
                }
                Rectangle().fill(Theme.hairline).frame(height: 1)
                bottomBar.frame(height: 44).disabled(model.isSaving)
            }
            .ignoresSafeArea(.container, edges: .top)
        }
        .background(MenuMaterial().ignoresSafeArea())
        .appearanceRoot(opaqueFill: Theme.surface)
        .background(shortcuts)
        .sheet(isPresented: $model.signing) {
            SignaturePad(color: model.textColor) { image in
                model.signing = false
                if let image { model.place(image, width: 170) }
            }
            .appearanceRoot(opaqueFill: Theme.surface)
        }
    }

    // MARK: Top bar

    private var topBar: some View {
        HStack(spacing: 2) { // nabiz-ui: ignore — the screenshot editor's own spacing, so both bars match
            Color.clear.frame(width: WindowChrome.trafficLights)
            ShotToolButton(symbol: "sidebar.left", help: L("Sayfalar\nSoldaki sayfa listesini aç ya da kapat; bir sayfaya tıklayınca oraya gider.",
                                                          "Pages\nShow or hide the page list on the left; click a page to go there."),
                           active: thumbnails) { thumbnails.toggle() }
            barDivider
            ForEach(EditTool.allCases) { tool in
                ShotToolButton(symbol: tool.symbol, help: tool.help, active: model.tool == tool) { model.tool = tool }
                if tool.endsGroup { barDivider }
            }
            barDivider
            ShotToolButton(symbol: "photo", help: L("Görsel ekle…\nBir resmi sayfaya koy; sonra taşı ya da köşesinden büyüt.",
                                                   "Add a picture…\nPut an image on the page, then move it or resize it from its corner.")) { model.choosePicture() }
            ShotToolButton(symbol: "signature", help: L("İmza ekle…\nİmzanı bir kez çiz; sonraki seferler için saklanır.",
                                                       "Add a signature…\nDraw it once; it's kept for next time.")) { model.signing = true }
            Spacer(minLength: Theme.Spacing.s)
            BarButton(symbol: "arrow.uturn.backward", help: L("Geri al  ⌘Z", "Undo  ⌘Z")) { model.performUndo() }
                .disabled(!model.canUndo).opacity(model.canUndo ? 1 : 0.4)
            BarButton(symbol: "arrow.uturn.forward", help: L("Yinele  ⇧⌘Z", "Redo  ⇧⌘Z")) { model.performRedo() }
                .disabled(!model.canRedo).opacity(model.canRedo ? 1 : 0.4)
            barDivider
            if model.output != nil {
                BarButton(symbol: "folder", help: L("Finder'da göster\nKaydedilen dosyayı gösterir.", "Show in Finder\nShows the saved file.")) {
                    model.revealSaved()
                }
            }
            Button(action: saveAs) {
                Text(L("Farklı kaydet…", "Save as…")).font(Theme.bodyStrong).foregroundStyle(Theme.text)
                    .padding(.horizontal, Theme.Spacing.m).frame(height: 24)
                    .background(Theme.field, in: RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous))
            }
            .buttonStyle(.plain)
            .help(L("Yerini ve adını seçerek kaydet  ⇧⌘S", "Pick where and under what name  ⇧⌘S"))
            Button(action: save) {
                Text(L("Kaydet", "Save")).font(Theme.bodyStrong).foregroundStyle(.white)
                    .padding(.horizontal, Theme.Spacing.m).frame(height: 24)
                    .background(Theme.accent, in: RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous))
            }
            .buttonStyle(.plain)
            .help(L("Asıl dosyanın yanına yeni bir PDF olarak kaydet; asıl dosya değişmez  ⌘S",
                    "Save as a new PDF next to the original; the original stays as it was  ⌘S"))
        }
        .padding(.trailing, Theme.Spacing.m)
    }

    private var barDivider: some View {
        Rectangle().fill(Theme.hairline).frame(width: 1, height: 18).padding(.horizontal, Theme.Spacing.xs)
    }

    // MARK: Bottom bar

    private var bottomBar: some View {
        HStack(spacing: Theme.Spacing.m) {
            if let palette = model.activePalette {
                HStack(spacing: 6) { // nabiz-ui: ignore — the screenshot editor's own spacing, so both bars match
                    ForEach(Array(EditorModel.colors.enumerated()), id: \.offset) { index, color in
                        ShotSwatch(fill: AnyShapeStyle(Color(nsColor: color)), selected: model.color(for: palette).isEqual(color),
                                   help: "\(ShotInk.paletteNames[index])  \(index + 1)") { model.setColor(color, for: palette) }
                    }
                }
                if palette != .marker {
                    barDivider
                    HStack(spacing: 2) { // nabiz-ui: ignore — the screenshot editor's own spacing, so both bars match
                        ForEach(ShotSize.allCases) { option in
                            Button { model.setSize(option) } label: {
                                Circle().fill(option == model.size ? Theme.accent : Theme.textMuted)
                                    .frame(width: CGFloat(3 + option.rawValue * 3), height: CGFloat(3 + option.rawValue * 3))
                                    .frame(width: 26, height: 24)
                                    .background(option == model.size ? Theme.accent.opacity(0.15) : .clear,
                                                in: RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous))
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .help(option.title + (palette == .text ? L(" yazı", " text") : L(" çizgi", " line")) + "  [ ]")
                            .accessibilityLabel(option.title)
                        }
                    }
                }
                barDivider
            }
            if model.selected != nil {
                BarButton(symbol: "trash", help: L("Sil  ⌫", "Delete  ⌫")) { model.deleteSelected() }
            }
            Text(verbatim: hint)
                .font(Theme.small).foregroundStyle(Theme.textMuted)
                .lineLimit(1).truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
                .layoutPriority(-1)
            Text(verbatim: L("Sayfa \(model.pageIndex + 1) / \(model.pageCount)", "Page \(model.pageIndex + 1) of \(model.pageCount)"))
                .font(Theme.small).foregroundStyle(Theme.textMuted).monospacedDigit()
                .fixedSize()
            HStack(spacing: 0) {
                BarButton(symbol: "minus.magnifyingglass", help: L("Uzaklaştır  ⌘−", "Zoom out  ⌘−")) { model.zoom(by: 1 / 1.25) }
                Button { model.fitWidth() } label: {
                    Text(verbatim: "\(Int((model.zoom * 100).rounded()))%").font(Theme.small).monospacedDigit()
                        .foregroundStyle(Theme.textMuted).frame(minWidth: 40)
                }
                .buttonStyle(.plain)
                .help(L("Pencereye sığdır  ⌘0", "Fit to the window  ⌘0"))
                BarButton(symbol: "plus.magnifyingglass", help: L("Yakınlaştır  ⌘+", "Zoom in  ⌘+")) { model.zoom(by: 1.25) }
            }
        }
        .padding(.horizontal, Theme.Spacing.l)
    }

    private var hint: String {
        guard let selected = model.selected else { return model.tool.hint }
        if selected is TextEditMark || selected.type == "FreeText" {
            return L("Sürükle: taşı · çift tık: yazıyı değiştir · ⌫: sil", "Drag: move · double-click: change the text · ⌫: delete")
        }
        if selected.type == "Text" { return L("Çift tık: notu değiştir · sürükle: taşı · ⌫: sil", "Double-click: change the note · drag: move · ⌫: delete") }
        return EditorCanvas.resizable(selected) ? L("Sürükle: taşı · köşeden: büyüt · oklar: kaydır · ⌫: sil", "Drag: move · corner: resize · arrows: nudge · ⌫: delete")
            : L("Sürükle: taşı · oklar: kaydır · ⌫: sil", "Drag: move · arrows: nudge · ⌫: delete")
    }

    /// Keys with no button of their own.
    private var shortcuts: some View {
        Group {
            Button("") { model.performUndo() }.keyboardShortcut("z", modifiers: .command)
            Button("") { model.performRedo() }.keyboardShortcut("z", modifiers: [.command, .shift])
            Button("") { save() }.keyboardShortcut("s", modifiers: .command)
            Button("") { saveAs() }.keyboardShortcut("s", modifiers: [.command, .shift])
            Button("") { model.zoom(by: 1.25) }.keyboardShortcut("+", modifiers: .command)
            Button("") { model.zoom(by: 1.25) }.keyboardShortcut("=", modifiers: .command)
            Button("") { model.zoom(by: 1 / 1.25) }.keyboardShortcut("-", modifiers: .command)
            Button("") { model.fitWidth() }.keyboardShortcut("0", modifiers: .command)
        }
        .opacity(0)
        .frame(width: 0, height: 0)
        .accessibilityHidden(true)
    }
}

/// An AppKit view made once by the model and shown as it is.
private struct HostedView<V: NSView>: NSViewRepresentable {
    let view: V
    func makeNSView(context: Context) -> V { view }
    func updateNSView(_ nsView: V, context: Context) {}
}

// MARK: - Signature

/// Draw a signature with the mouse or trackpad; the last one is kept for next time.
struct SignaturePad: View {
    let color: NSColor
    let done: (CGImage?) -> Void
    @State private var strokes: [[CGPoint]] = []
    @State private var drawing = false
    @State private var saved: CGImage? = SignatureStore.load()
    private let size = CGSize(width: 460, height: 170)

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            Text(verbatim: L("İmza", "Signature")).font(Theme.bodyStrong)
            if let saved {
                HStack(spacing: Theme.Spacing.m) {
                    Image(decorative: saved, scale: 3).resizable().aspectRatio(contentMode: .fit).frame(height: 48)
                        .padding(Theme.Spacing.s)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous)) // nabiz-ui: ignore — paper
                    Spacer()
                    Button(L("Unut", "Forget")) {
                        SignatureStore.forget()
                        self.saved = nil
                    }
                    .buttonStyle(.text)
                    Button(L("Bunu ekle", "Add this")) { done(saved) }
                        .buttonStyle(.borderedProminent)
                }
                Text(verbatim: L("ya da yenisini çiz:", "or draw a new one:")).font(Theme.small).foregroundStyle(Theme.textMuted)
            }
            Canvas { context, _ in
                for stroke in strokes {
                    context.stroke(Self.path(stroke), with: .color(Color(nsColor: color)), // nabiz-ui: ignore — the pen's own colour
                                   style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                }
            }
            .frame(width: size.width, height: size.height)
            .background(Color.white, in: RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous)) // nabiz-ui: ignore — paper
            .overlay(alignment: .bottomLeading) {
                if strokes.isEmpty {
                    Text(verbatim: L("Buraya imzala", "Sign here")).font(Theme.small).foregroundStyle(Theme.textMuted)
                        .padding(Theme.Spacing.m)
                }
            }
            .overlay(RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous).strokeBorder(Theme.hairline))
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .local)
                .onChanged { value in
                    if drawing, !strokes.isEmpty {
                        strokes[strokes.count - 1].append(value.location)
                    } else {
                        strokes.append([value.location])
                        drawing = true
                    }
                }
                .onEnded { _ in drawing = false })
            HStack {
                Button(L("Temizle", "Clear")) { strokes = [] }
                    .buttonStyle(.text)
                    .disabled(strokes.isEmpty)
                Spacer()
                Button(L("Vazgeç", "Cancel")) { done(nil) }
                    .keyboardShortcut(.cancelAction)
                Button(L("Ekle", "Add")) {
                    let image = Self.render(strokes, color: color)
                    if let image { SignatureStore.save(image) }
                    done(image)
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(strokes.isEmpty)
            }
        }
        .padding(Theme.Spacing.xl)
    }

    static func path(_ stroke: [CGPoint]) -> Path {
        Path { path in
            guard let first = stroke.first else { return }
            path.move(to: first)
            if stroke.count == 1 { path.addLine(to: CGPoint(x: first.x + 0.5, y: first.y)) }
            for index in stride(from: 1, to: stroke.count, by: 1) {
                let mid = CGPoint(x: (stroke[index - 1].x + stroke[index].x) / 2, y: (stroke[index - 1].y + stroke[index].y) / 2)
                path.addQuadCurve(to: mid, control: stroke[index - 1])
            }
            if let last = stroke.last { path.addLine(to: last) }
        }
    }

    /// The strokes on a see-through picture, cut to the ink, three times as sharp as drawn.
    static func render(_ strokes: [[CGPoint]], color: NSColor) -> CGImage? {
        let points = strokes.flatMap { $0 }
        guard !points.isEmpty else { return nil }
        let area = points.reduce(CGRect.null) { $0.union(CGRect(origin: $1, size: .zero)) }.insetBy(dx: -4, dy: -4)
        let scale: CGFloat = 3
        guard let context = CGContext(data: nil, width: Int(area.width * scale), height: Int(area.height * scale), bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        // Drawn top down, like the pad.
        context.translateBy(x: 0, y: area.height * scale)
        context.scaleBy(x: scale, y: -scale)
        context.translateBy(x: -area.minX, y: -area.minY)
        context.setStrokeColor(color.cgColor)
        context.setLineWidth(2.5)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        for stroke in strokes {
            context.addPath(path(stroke).cgPath)
            context.strokePath()
        }
        return context.makeImage()
    }
}

/// The last signature, kept as a picture in Nabız's own folder (never sent anywhere).
enum SignatureStore {
    private static var file: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Nabiz").appendingPathComponent("signature.png")
    }

    /// Whether one was drawn, without reading the picture.
    static var isSaved: Bool { FileManager.default.fileExists(atPath: file.path) }

    static func load() -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    static func save(_ image: CGImage) {
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard let destination = CGImageDestinationCreateWithURL(file as CFURL, UTType.png.identifier as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(destination, image, nil)
        CGImageDestinationFinalize(destination)
    }

    static func forget() {
        try? FileManager.default.removeItem(at: file)
    }
}
