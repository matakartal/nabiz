// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import ImageIO
import PDFKit
import SwiftUI
import UniformTypeIdentifiers

struct EditorView: View {
    @Bindable var model: EditorModel
    let save: () -> Void
    @State private var signing = false
    @AppStorage("editorThumbnails") private var thumbnails = true

    var body: some View {
        VStack(spacing: 0) {
            bar
            Rectangle().fill(Theme.hairline).frame(height: 1)
            HStack(spacing: 0) {
                if thumbnails {
                    HostedView(view: model.thumbnails).frame(width: 116)
                    Rectangle().fill(Theme.hairline).frame(width: 1)
                }
                HostedView(view: model.canvas)
            }
            Rectangle().fill(Theme.hairline).frame(height: 1)
            footer
        }
        // The bar sits in the title bar, next to the window buttons; the window itself is see-through.
        .ignoresSafeArea(.container, edges: .top)
        .background(MenuMaterial().ignoresSafeArea())
        .appearanceRoot(opaqueFill: Theme.surface)
        .background(shortcuts)
        .sheet(isPresented: $signing) {
            SignaturePad(color: model.textColor) { image in
                signing = false
                if let image { model.place(image, width: 170) }
            }
            .appearanceRoot(opaqueFill: Theme.surface)
        }
    }

    private var bar: some View {
        HStack(spacing: BarButton.spacing) {
            Color.clear.frame(width: WindowChrome.trafficLights)
            BarButton(symbol: "sidebar.left", help: L("Sayfalar", "Pages"), active: thumbnails) { thumbnails.toggle() }
            Text(verbatim: model.title).font(Theme.bodyStrong).lineLimit(1).truncationMode(.middle)
                .padding(.leading, Theme.Spacing.xs)
            Spacer(minLength: Theme.Spacing.m)
            ForEach(EditTool.allCases) { tool in
                BarButton(symbol: tool.symbol, help: tool.title, active: model.tool == tool) { model.tool = tool }
                    .background(model.tool == tool ? Theme.hover : .clear, in: RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous))
                    .accessibilityAddTraits(model.tool == tool ? .isSelected : [])
            }
            separator
            BarButton(symbol: "photo", help: L("Görsel ekle…", "Add a picture…")) { model.choosePicture() }
            BarButton(symbol: "signature", help: L("İmza ekle…", "Add a signature…")) { signing = true }
            separator
            BarButton(symbol: "arrow.uturn.backward", help: L("Geri al  ⌘Z", "Undo  ⌘Z")) { model.performUndo() }
                .disabled(!model.canUndo)
            BarButton(symbol: "arrow.uturn.forward", help: L("Yinele  ⇧⌘Z", "Redo  ⇧⌘Z")) { model.performRedo() }
                .disabled(!model.canRedo)
        }
        .padding(.trailing, Theme.Spacing.m)
        .frame(height: 38)
    }

    private var separator: some View {
        Rectangle().fill(Theme.hairline).frame(width: 1, height: 16).padding(.horizontal, Theme.Spacing.xs)
    }

    private var footer: some View {
        HStack(spacing: Theme.Spacing.m) {
            if let palette = model.tool.palette {
                HStack(spacing: Theme.Spacing.xs) {
                    ForEach(EditorModel.colors, id: \.self) { color in
                        let picked = model.color(for: palette).isEqual(color)
                        Button { model.setColor(color, for: palette) } label: {
                            Circle()
                                .fill(Color(nsColor: color)) // nabiz-ui: ignore — the pen's own colour
                                .frame(width: 14, height: 14)
                                .overlay(Circle().strokeBorder(picked ? Theme.text : Theme.hairline, lineWidth: picked ? 2 : 1))
                                .frame(width: 18, height: 18)
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(L("Renk", "Colour"))
                        .accessibilityAddTraits(picked ? .isSelected : [])
                    }
                }
            }
            if model.tool == .addText {
                Stepper(value: $model.fontSize, in: 6...96, step: 2) {
                    Text(verbatim: "\(Int(model.fontSize)) pt").font(Theme.small).monospacedDigit()
                }
                .controlSize(.small)
                .fixedSize()
            }
            if [.draw, .rectangle, .oval, .arrow, .underline, .strike].contains(model.tool) {
                Picker(L("Kalınlık", "Width"), selection: $model.lineWidth) {
                    Text(verbatim: L("İnce", "Thin")).tag(CGFloat(1))
                    Text(verbatim: L("Orta", "Medium")).tag(CGFloat(2))
                    Text(verbatim: L("Kalın", "Thick")).tag(CGFloat(4))
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .controlSize(.small)
                .fixedSize()
            }
            Text(verbatim: model.tool.hint).font(Theme.small).foregroundStyle(Theme.textMuted)
                .lineLimit(1).truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
                .layoutPriority(-1)
            HStack(spacing: 0) {
                BarButton(symbol: "minus.magnifyingglass", help: L("Uzaklaştır  ⌘−", "Zoom out  ⌘−")) { model.zoom(by: 1 / 1.25) }
                Button { model.fitWidth() } label: {
                    Text(verbatim: "\(Int((model.zoom * 100).rounded()))%").font(Theme.small).monospacedDigit().frame(minWidth: 40)
                }
                .buttonStyle(.plain)
                .help(L("Sığdır  ⌘0", "Fit  ⌘0"))
                BarButton(symbol: "plus.magnifyingglass", help: L("Yakınlaştır  ⌘+", "Zoom in  ⌘+")) { model.zoom(by: 1.25) }
            }
            Text(verbatim: "\(model.pageIndex + 1) / \(model.pageCount)").font(Theme.small).foregroundStyle(Theme.textMuted).monospacedDigit()
            Button(L("Kaydet", "Save")) { save() }
                .buttonStyle(.borderedProminent)
                .help(L("Yeni bir PDF olarak, asıl dosyanın yanına  ⌘S", "As a new PDF next to the original  ⌘S"))
        }
        .padding(.horizontal, Theme.Spacing.l)
        .frame(height: 44)
    }

    /// Keys with no button of their own.
    private var shortcuts: some View {
        Group {
            Button("") { model.performUndo() }.keyboardShortcut("z", modifiers: .command)
            Button("") { model.performRedo() }.keyboardShortcut("z", modifiers: [.command, .shift])
            Button("") { save() }.keyboardShortcut("s", modifiers: .command)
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
