// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import SwiftUI

/// Settings → Screenshots: how the picker behaves, a shortcut per mode, where and how saves go, and the recent ones.
struct ScreenshotPickerSection: View {
    @AppStorage(Prefs.shotInstant) private var instant = false
    @AppStorage(Prefs.shotCustomSize) private var customSize = ""

    var body: some View {
        SettingsSection("screenshot.picker") {
            Toggle(L("Bırakır bırakmaz çek", "Capture as soon as I let go"), isOn: $instant)
            LabeledContent(L("Kendi boyutun", "Your own size")) {
                TextField(L("ör. 1600x900", "e.g. 1600x900"), text: $customSize)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 120)
                    .foregroundStyle(customSize.isEmpty || ShotShape.parse(customSize) != nil ? Theme.text : Theme.danger)
            }
        } header: {
            SectionTitle(L("Alan seçimi", "Picking an area"))
        } footer: {
            Footnote(L("Kapalıyken çizdiğin alan kalır: tutamaçlarla düzelt, içinden sürükleyip taşı, oklarla piksel piksel kaydır (⌥ boyutlandırır), ↩ ya da çift tıkla çek. R ya da alttaki düğmeler 1:1, 16:9 gibi bir oran ya da sabit bir boyut tutar; P önceki alanı getirir.",
                       "When off, the area you draw stays: fix it with the handles, drag inside to move it, nudge it a pixel at a time with the arrows (⌥ resizes), and press ↩ or double-click to capture. R or the chips at the bottom keep a ratio such as 1:1 or 16:9, or a fixed size; P brings back the previous area."))
        }
    }
}

struct ScreenshotShortcutsSection: View {
    @AppStorage(Prefs.shotWindowHotkey) private var window = false
    @AppStorage(Prefs.shotScreenHotkey) private var screen = false
    @AppStorage(Prefs.shotPreviousHotkey) private var previous = false
    @AppStorage(Prefs.shotScrollHotkey) private var scroll = false

    var body: some View {
        SettingsSection("screenshot.modes") {
            HotKeyRow(title: L("Pencere", "Window"), shortcut: .shotWindow, enabled: $window)
            HotKeyRow(title: L("Tüm ekran", "Whole screen"), shortcut: .shotScreen, enabled: $screen)
            HotKeyRow(title: L("Önceki alan", "Previous area"), shortcut: .shotPrevious, enabled: $previous)
            HotKeyRow(title: L("Kayan ekran görüntüsü", "Scrolling capture"), shortcut: .shotScroll, enabled: $scroll)
        } header: {
            SectionTitle(L("Her biri için kısayol", "A shortcut for each"))
        } footer: {
            Footnote(L("Kayan ekran görüntüsünde bir alan seç; Nabız altındaki sayfayı kaydırır (Erişilebilirlik izni varsa, yoksa sen kaydır) ve parçaları birleştirir. ↩ bitirir, ⎋ vazgeçer.",
                       "For a scrolling capture, pick an area: Nabız scrolls the page under it (with the Accessibility permission; otherwise you scroll) and joins the parts. ↩ finishes, ⎋ cancels."))
        }
        .onChange(of: [window, screen, previous, scroll]) { HotKey.updateScreenshotShortcuts() }
    }
}

struct ScreenshotSaveSection: View {
    @AppStorage(Prefs.shotFolder) private var folder = ""
    @AppStorage(Prefs.shotFormat) private var format = "system"
    @AppStorage(Prefs.shotQuality) private var quality = 0.85
    @AppStorage(Prefs.shotNameApp) private var nameApp = false
    @AppStorage(Prefs.shotSound) private var sound = true
    @AppStorage(Prefs.shotThumbDelay) private var thumbDelay = 10

    var body: some View {
        SettingsSection("screenshot.save") {
            LabeledContent(L("Kaydedileceği yer", "Save to")) {
                HStack(spacing: Theme.Spacing.m) {
                    Text(verbatim: folder.isEmpty ? L("macOS'unki (\(Capture.systemFolder.lastPathComponent))", "macOS's (\(Capture.systemFolder.lastPathComponent))")
                                                  : URL(fileURLWithPath: folder).lastPathComponent)
                        .foregroundStyle(Theme.textMuted).lineLimit(1).truncationMode(.middle)
                        .help(folder.isEmpty ? Capture.systemFolder.path : folder)
                    Button(L("Seç…", "Choose…")) { choose() }
                    if !folder.isEmpty { Button(L("macOS'unki", "Use macOS's")) { folder = "" } }
                }
            }
            Picker(L("Biçim", "Format"), selection: $format) {
                Text(L("macOS'unki (\(Capture.type.uppercased()))", "macOS's (\(Capture.type.uppercased()))")).tag("system")
                Text(verbatim: "PNG").tag("png")
                Text(verbatim: "JPEG").tag("jpg")
                Text(verbatim: "HEIC").tag("heic")
            }
            if ["jpg", "heic"].contains(ShotExport.fileType) {
                LabeledContent(L("Kalite", "Quality")) {
                    HStack(spacing: Theme.Spacing.s) {
                        Slider(value: $quality, in: 0.5...1, step: 0.05).frame(width: 160)
                        Text(verbatim: "\(Int((quality * 100).rounded()))%").monospacedDigit().foregroundStyle(Theme.textMuted)
                    }
                }
            }
            Picker(L("Dosya adı", "File name"), selection: $nameApp) {
                Text(verbatim: Capture.fileName(now: Date(), app: nil)).tag(false)
                Text(verbatim: Capture.fileName(now: Date(), app: "Safari")).tag(true)
            }
            Toggle(L("Deklanşör sesi", "Shutter sound"), isOn: $sound)
            Picker(L("Önizleme ekranda kalsın", "Keep the thumbnail for"), selection: $thumbDelay) {
                Text(L("5 saniye", "5 seconds")).tag(5)
                Text(L("10 saniye", "10 seconds")).tag(10)
                Text(L("Kapatana kadar", "Until I close it")).tag(0)
            }
        } header: {
            SectionTitle(L("Kaydetme", "Saving"))
        } footer: {
            Footnote(L("Kaydet, önizlemedeki Kaydet ve sürükleyip bırakma hepsi bunları kullanır.",
                       "Save, the thumbnail's Save and drag and drop all use these."))
        }
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.directoryURL = Capture.folder
        panel.prompt = L("Seç", "Choose")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        folder = url.path
    }
}

/// The last screenshots Nabız kept: open, copy, show or delete each one.
struct ScreenshotHistorySection: View {
    @AppStorage(Prefs.shotHistory) private var enabled = true
    @AppStorage(Prefs.shotHistoryKeep) private var keep = 30
    private let history = ShotHistory.shared
    @State private var confirmClear = false

    var body: some View {
        SettingsSection("screenshot.history") {
            Toggle(L("Son ekran görüntülerini sakla", "Keep recent screenshots"), isOn: $enabled)
            Picker(L("Kaç tane", "How many"), selection: $keep) {
                ForEach([10, 30, 100], id: \.self) { Text(verbatim: "\($0)").tag($0) }
            }
            .disabled(!enabled)
            ForEach(history.entries.prefix(keep)) { ScreenshotHistoryRow(entry: $0) }
            if history.loaded && history.entries.isEmpty {
                Text(L("Henüz ekran görüntüsü yok.", "No screenshots yet.")).foregroundStyle(Theme.textMuted)
            }
            if !history.entries.isEmpty {
                Button(L("Hepsini sil…", "Delete all…"), role: .destructive) { confirmClear = true }
                    .confirmationDialog(L("\(history.entries.count) ekran görüntüsü Çöp Sepeti'ne gitsin mi?",
                                          "Move \(history.entries.count) screenshots to the Trash?"), isPresented: $confirmClear) {
                        Button(L("Çöp Sepeti'ne taşı", "Move to Trash"), role: .destructive) { history.trashAll() }
                    }
            }
        } header: {
            SectionTitle(L("Son ekran görüntüleri", "Recent screenshots"))
        } footer: {
            Footnote(L("Yalnızca bu Mac'te, yalnızca senin okuyabileceğin bir klasörde durur ve 30 günde unutulur. Şifre uygulamalarının görüntüsü hiç saklanmaz. Başlatıcıda \"ekran görüntüleri\" yazarak da bulursun.",
                       "Kept only on this Mac, in a folder only you can read, and forgotten after 30 days. Password apps are never kept. Type \"screenshots\" in the launcher to find them too."))
        }
        .onAppear { history.refresh() }
        .onChange(of: keep) { history.refresh() }
    }
}

struct ScreenshotHistoryRow: View {
    let entry: ShotHistory.Entry
    @State private var hovering = false
    @State private var thumbnail: NSImage?

    var body: some View {
        HStack(spacing: Theme.Spacing.s) {
            Group {
                if let thumbnail {
                    Image(nsImage: thumbnail).resizable().aspectRatio(contentMode: .fill)
                } else {
                    Theme.track
                }
            }
            .frame(width: 32, height: 20)
            .clipShape(RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous))
            .accessibilityHidden(true)
            Text(verbatim: entry.date.formatted(date: .abbreviated, time: .shortened)).lineLimit(1)
            Spacer(minLength: Theme.Spacing.s)
            HStack(spacing: Theme.Spacing.m) {
                Button(L("Düzenleyicide aç", "Open in editor")) { ShotHistory.shared.open(entry) }
                Button(L("Kopyala", "Copy")) { ShotHistory.shared.copy(entry) }
                Button(L("Göster", "Reveal")) { ShotHistory.shared.reveal(entry) }
                Button(L("Sil", "Delete"), role: .destructive) { ShotHistory.shared.trash(entry) }
                    .foregroundStyle(Theme.danger)
            }
            .buttonStyle(.borderless)
            .font(Theme.small)
            .opacity(hovering ? 1 : 0)
            .allowsHitTesting(hovering)
        }
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .accessibilityElement(children: .contain)
        .task(id: entry.url) { thumbnail = await Self.thumbnail(entry.url) }
    }

    /// A small picture, made off the main thread.
    private static func thumbnail(_ url: URL) async -> NSImage? {
        let cg = await Task.detached(priority: .utility) { () -> CGImage? in
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
            let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 96]
            return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        }.value
        return cg.map { NSImage(cgImage: $0, size: NSSize(width: CGFloat($0.width) / 2, height: CGFloat($0.height) / 2)) }
    }
}
