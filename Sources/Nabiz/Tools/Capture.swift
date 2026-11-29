// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import CoreImage.CIFilterBuiltins
import ScreenCaptureKit
import Vision

/// Screenshots through ScreenCaptureKit with Nabız's own frozen-screen picker, saved where and in the file type
/// the system saves screenshots (Screenshot app → Options), plus a shortcut to macOS's own Screenshot app.
enum CaptureMode: String, CaseIterable, Identifiable {
    case area, window, screen, areaFile, screenFile, timed, toolbar, text, previous, scrolling

    var id: String { rawValue }

    var title: String {
        switch self {
        case .area: L("Alan seç → panoya", "Area → clipboard")
        case .window: L("Pencere seç → panoya", "Window → clipboard")
        case .screen: L("Tüm ekran → panoya", "Whole screen → clipboard")
        case .areaFile: L("Alan seç → dosyaya", "Area → file")
        case .screenFile: L("Tüm ekran → dosyaya", "Whole screen → file")
        case .timed: L("5 saniye sonra tüm ekran", "Whole screen in 5 seconds")
        case .toolbar: L("macOS ekran görüntüsü araçları (⇧⌘5)", "macOS screenshot tools (⇧⌘5)")
        case .text: L("Ekrandan metin ya da QR oku", "Read text or a QR code on screen")
        case .previous: L("Önceki alanı yeniden çek", "Capture previous area")
        case .scrolling: L("Kayan ekran görüntüsü (uzun sayfa)", "Scrolling capture (a long page)")
        }
    }

    /// Short, for the panel's chips.
    var chip: String {
        switch self {
        case .area: L("Alan", "Area")
        case .window: L("Pencere", "Window")
        case .screen: L("Ekran", "Screen")
        case .areaFile: L("Alan → dosya", "Area → file")
        case .screenFile: L("Ekran → dosya", "Screen → file")
        case .timed: L("5 sn", "5 s")
        case .toolbar: L("macOS araçları", "macOS tools")
        case .text: L("Metin", "Text")
        case .previous: L("Önceki", "Previous")
        case .scrolling: L("Kayan", "Scrolling")
        }
    }

    var symbol: String {
        switch self {
        case .area: "rectangle.dashed"
        case .window: "macwindow"
        case .screen: "display"
        case .areaFile: "rectangle.dashed.badge.record"
        case .screenFile: "photo.on.rectangle"
        case .timed: "timer"
        case .toolbar: "record.circle"
        case .text: "text.viewfinder"
        case .previous: "arrow.counterclockwise"
        case .scrolling: "arrow.up.and.down.text.horizontal"
        }
    }
}

@MainActor
enum Capture {
    /// The folder chosen in Settings → Screenshots, else where the system saves screenshots (Screenshot app →
    /// Options → Save to), else the Desktop.
    static var folder: URL {
        let own = Prefs.string(Prefs.shotFolder)
        if !own.isEmpty {
            var isFolder: ObjCBool = false
            let url = URL(fileURLWithPath: own)
            if FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder), isFolder.boolValue { return url }
        }
        return systemFolder
    }

    /// Where macOS's own screenshots go.
    static var systemFolder: URL {
        if let path = CFPreferencesCopyAppValue("location" as CFString, "com.apple.screencapture" as CFString) as? String,
           !path.isEmpty {
            let url = URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
            var isFolder: ObjCBool = false
            if FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder), isFolder.boolValue { return url }
        }
        return FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask)[0]
    }

    /// png, jpg, heic, pdf or tiff, as set with `defaults write com.apple.screencapture type`.
    static var type: String {
        let saved = (CFPreferencesCopyAppValue("type" as CFString, "com.apple.screencapture" as CFString) as? String)?.lowercased()
        return ["png", "jpg", "jpeg", "heic", "pdf", "tiff", "gif"].contains(saved ?? "") ? saved! : "png"
    }

    /// The extension saved screenshots get: the system's type, with PDF and GIF as PNG.
    static var saveExtension: String { ShotExport.fileType == "jpeg" ? "jpg" : ShotExport.fileType }

    /// "Ekran Resmi 2026-11-26 09.41.23.png", the way macOS names them, never the name of a file already there
    /// with the same extension (a second capture in the same second becomes "… 2").
    static func newFile(extension ext: String = saveExtension, in place: URL? = nil, now: Date = Date(), app: String? = nil) -> URL {
        let place = place ?? folder
        let name = fileName(now: now, app: app ?? (Prefs.bool(Prefs.shotNameApp) ? sourceApp : nil))
        var url = place.appendingPathComponent(name).appendingPathExtension(ext)
        var index = 2
        while FileManager.default.fileExists(atPath: url.path) {
            url = place.appendingPathComponent("\(name) \(index)").appendingPathExtension(ext)
            index += 1
        }
        return url
    }

    /// "Screenshot 2026-11-26 09.41.23", with " (Safari)" when the app is given; nothing in it that a file name can't hold.
    nonisolated static func fileName(now: Date, app: String?) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH.mm.ss"
        let base = L("Ekran Resmi", "Screenshot") + " " + formatter.string(from: now)
        let cleaned = (app ?? "").components(separatedBy: CharacterSet(charactersIn: "/:\\\n")).joined(separator: " ")
            .trimmingCharacters(in: .whitespaces)
        return cleaned.isEmpty ? base : "\(base) (\(cleaned.prefix(40)))"
    }

    /// The app in front when the capture started (Nabız itself doesn't count), for file names.
    static var sourceApp: String?

    /// Encodes and writes a capture in one step (never half a file), as a new file in the screenshots folder.
    static func writeNew(_ image: CGImage, scale: CGFloat) throws -> URL {
        let url = newFile()
        guard let data = ShotRenderer.encode(image, type: url.pathExtension, scale: scale) else {
            throw CocoaError(.fileWriteUnknown, userInfo: [NSLocalizedDescriptionKey: "couldn't encode \(url.pathExtension)"])
        }
        try data.write(to: url, options: .atomic)
        return url
    }

    static func run(_ mode: CaptureMode, actions: PanelActions = Monitor.panelActions) {
        ShotLog.write("run \(mode.rawValue), screen access: \(ShotSelector.available)")
        actions.close()
        LauncherPanel.shared.close()
        if let front = NSWorkspace.shared.frontmostApplication, front != NSRunningApplication.current { sourceApp = front.localizedName }
        if mode == .toolbar {
            NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: "/System/Applications/Utilities/Screenshot.app"),
                                               configuration: NSWorkspace.OpenConfiguration())
            return
        }
        // No permission yet: Nabız's own guide instead of macOS's prompt stacked on top of an alert.
        guard ScreenAccess.granted else { ScreenAccess.ask(for: mode); return }
        runFrozen(mode, actions: actions)
    }

    /// The capture failed even though macOS said yes: show the guide (with its reset).
    static func askForScreenAccess(actions: PanelActions = Monitor.panelActions) {
        ScreenAccess.ask(for: .area)
    }

    /// Captures through ScreenCaptureKit: the picker for areas and windows, the screen under the pointer otherwise.
    private static func runFrozen(_ mode: CaptureMode, actions: PanelActions) {
        Task {
            // Let the panel and the launcher leave the screen first.
            try? await Task.sleep(for: .milliseconds(200))
            if mode == .timed {
                // The same big countdown as a recording, over the screen that will be taken; gone before the shot.
                let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main ?? NSScreen.screens[0]
                // ⎋ during the countdown cancels the shot.
                guard await RecControl.countDown(over: screen.frame, from: 5, step: .seconds(1)) else {
                    ShotLog.write("timed shot cancelled")
                    return
                }
                try? await Task.sleep(for: .milliseconds(150))
            }
            switch mode {
            case .area, .window, .areaFile, .text:
                ShotSelector.begin(windowMode: mode == .window, denied: { askForScreenAccess(actions: actions) }) { result in
                    guard let result else { return }
                    if mode == .text { read(result.image, actions: actions); return }
                    shutter()
                    save(result.image, scale: result.scale, toFile: mode == .areaFile, isPrivate: result.isPrivate, actions: actions)
                }
            case .scrolling:
                ShotSelector.begin(denied: { askForScreenAccess(actions: actions) }) { result in
                    guard let result else { return }
                    ShotScroller.start(rect: result.rect, screen: result.screen) { image, scale in
                        shutter()
                        save(image, scale: scale, toFile: false, isPrivate: result.isPrivate, actions: actions)
                    }
                }
            case .previous:
                await capturePrevious(actions: actions)
            default:
                let shots = await ShotSelector.freeze()
                if shots.isEmpty { askForScreenAccess(actions: actions); return }
                guard let shot = shots.first(where: { $0.screen.frame.contains(NSEvent.mouseLocation) }) ?? shots.first else { return }
                shutter()
                save(shot.image, scale: shot.scale, toFile: mode != .screen, isPrivate: ShotSelector.privateVisible(on: shot.screen), actions: actions)
            }
        }
    }

    /// The last picked area again, without the picker; the picker when there is none or its screen is gone.
    private static func capturePrevious(actions: PanelActions) async {
        guard let area = ShotArea.last, let screen = NSScreen.screens.first(where: { ShotArea.displayID($0) == area.display }) else {
            actions.flash(L("Henüz önceki alan yok", "No previous area yet"))
            runFrozen(.area, actions: actions)
            return
        }
        let shots = await ShotSelector.freeze()
        if shots.isEmpty { askForScreenAccess(actions: actions); return }
        guard let shot = shots.first(where: { $0.screen == screen }) else { return }
        let pixels = CGRect(x: area.rect.minX * shot.scale, y: area.rect.minY * shot.scale,
                            width: area.rect.width * shot.scale, height: area.rect.height * shot.scale)
            .integral.intersection(CGRect(x: 0, y: 0, width: shot.image.width, height: shot.image.height))
        guard pixels.width >= 1, pixels.height >= 1, let image = shot.image.cropping(to: pixels) else { return }
        shutter()
        save(image, scale: shot.scale, toFile: false, isPrivate: ShotSelector.privateVisible(on: screen), actions: actions)
    }

    /// The camera sound macOS makes, unless it is turned off here or sound effects are off.
    private static func shutter() {
        guard Prefs.bool(Prefs.shotSound) else { return }
        let path = "/System/Library/Components/CoreAudio.component/Contents/SharedSupport/SystemSounds/system/Screen Capture.aif"
        let effects = CFPreferencesCopyAppValue("com.apple.sound.uiaudio.enabled" as CFString, "com.apple.systemsound" as CFString) as? Int
        guard effects != 0 else { return }
        NSSound(contentsOfFile: path, byReference: true)?.play()
    }

    /// Into the screenshots folder when asked, then on to the thumbnail or editor. A file that can't be written
    /// is said out loud; the shot is copied instead so it isn't lost.
    private static func save(_ image: CGImage, scale: CGFloat, toFile: Bool, isPrivate: Bool, actions: PanelActions) {
        // Recent screenshots keep a copy, never of a password app.
        if !isPrivate { ShotHistory.shared.add(image, scale: scale) }
        guard toFile else { deliver(image, scale: scale, savedTo: nil, actions: actions); return }
        do {
            deliver(image, scale: scale, savedTo: try writeNew(image, scale: scale), actions: actions)
        } catch {
            ShotLog.write("save failed: \(error)")
            deliver(image, scale: scale, savedTo: nil, actions: actions)
            actions.flash(L("Kaydedilemedi, panoya kopyalandı", "Couldn't save, copied instead"))
        }
    }

    /// Text or a QR code in a picked area, onto the clipboard.
    private static func read(_ image: CGImage, actions: PanelActions) {
        guard let url = ShotExport.temporaryFile(image, scale: 1, ext: "png") else { return }
        let path = url.path
        Task {
            let found = await Task.detached(priority: .userInitiated) { Recognizer.read(path) }.value
            try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
            guard let found, !found.text.isEmpty else { actions.flash(L("Metin bulunamadı", "No text found")); return }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(found.text, forType: .string)
            actions.flash(found.isCode ? L("QR kopyalandı", "QR copied") : L("Metin kopyalandı", "Text copied"))
        }
    }

    /// After a capture: copy it (clipboard modes), then show the thumbnail or the editor, as set in Settings.
    private static func deliver(_ cg: CGImage, scale: CGFloat, savedTo file: URL?, actions: PanelActions) {
        var capture = ShotCapture(image: cg, scale: scale, file: file)
        if file == nil { capture.copied = ShotExport.copy(cg, scale: scale) }
        switch Prefs.string(Prefs.shotAfter) {
        case "editor":
            let doc = ShotDocument(image: cg, scale: scale, source: file)
            doc.replacesSource = file != nil
            ShotEditor.show(doc)
        case "none":
            actions.flash(file != nil ? L("Kaydedildi: \(folder.lastPathComponent)", "Saved to \(folder.lastPathComponent)") : L("Kopyalandı", "Copied"))
        default:
            ShotOverlay.show(capture)
        }
    }

    /// A QR code for the text, put on the clipboard as an image.
    @discardableResult
    static func copyQR(_ text: String) -> Bool {
        guard let image = qrImage(text) else { return false }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([image])
        Monitor.panelActions.flash(L("QR kopyalandı", "QR copied"))
        return true
    }

    static func qrImage(_ text: String, scale: CGFloat = 12) -> NSImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: scale, y: scale)) else { return nil }
        let rep = NSCIImageRep(ciImage: output)
        let image = NSImage(size: rep.size)
        image.addRepresentation(rep)
        return image
    }
}

/// Text and barcodes in an image, on a background thread.
enum Recognizer {
    struct Found: Sendable {
        let text: String
        let isCode: Bool
    }

    nonisolated static func read(_ path: String) -> Found? {
        guard let image = NSImage(contentsOfFile: path)?.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let handler = VNImageRequestHandler(cgImage: image)
        let codes = VNDetectBarcodesRequest()
        let text = VNRecognizeTextRequest()
        text.recognitionLevel = .accurate
        text.usesLanguageCorrection = true
        text.recognitionLanguages = ["tr-TR", "en-US"]
        try? handler.perform([codes, text])
        if let payload = codes.results?.compactMap(\.payloadStringValue).first, !payload.isEmpty {
            return Found(text: payload, isCode: true)
        }
        let lines = (text.results ?? []).compactMap { $0.topCandidates(1).first?.string }
        return Found(text: lines.joined(separator: "\n"), isCode: false)
    }
}

