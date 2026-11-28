// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import ScreenCaptureKit
import UniformTypeIdentifiers
import Vision

/// Images you attach to a chat: kept as a small copy in Nabız's folder (so the chat can show and resend them),
/// seen directly by the AIs that can (Claude, Codex), read as text by the ones that can't.
enum AIImages {
    static let folder: URL = {
        let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Nabiz").appendingPathComponent("ai-images")
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()

    /// Long side at most this many pixels: plenty to read, and well under the CLIs' size limits.
    static let maxSide: CGFloat = 2000

    static func url(_ name: String) -> URL { folder.appendingPathComponent(name) }

    static func isImage(_ url: URL) -> Bool {
        UTType(filenameExtension: url.pathExtension)?.conforms(to: .image) ?? false
    }

    /// Saves a JPEG copy, shrunk if needed; returns its file name.
    static func store(_ source: URL) -> String? {
        guard let image = NSImage(contentsOf: source) else { return nil }
        return store(image)
    }

    static func store(_ image: NSImage) -> String? {
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let scale = min(1, maxSide / CGFloat(max(cg.width, cg.height)))
        let width = max(1, Int(CGFloat(cg.width) * scale)), height = max(1, Int(CGFloat(cg.height) * scale))
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        // Transparent parts become white, as they'd look on a page.
        context.setFillColor(.white)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.interpolationQuality = .high
        context.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let scaled = context.makeImage(),
              let data = NSBitmapImageRep(cgImage: scaled).representation(using: .jpeg, properties: [.compressionFactor: 0.85])
        else { return nil }
        let name = UUID().uuidString + ".jpg"
        do {
            try data.write(to: url(name), options: [.atomic, .completeFileProtection])
            return name
        } catch {
            return nil
        }
    }

    /// A copy under a new name (for a branched chat).
    static func copy(_ name: String) -> String? {
        let new = UUID().uuidString + ".jpg"
        return (try? FileManager.default.copyItem(at: url(name), to: url(new))) != nil ? new : nil
    }

    static func remove(_ names: [String]) {
        for name in names where !name.isEmpty && !name.contains("/") { try? FileManager.default.removeItem(at: url(name)) }
    }

    static func removeAll() {
        try? FileManager.default.removeItem(at: folder)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    /// The text written in an image (on this Mac, with Vision), for the AIs that can't see images.
    static func text(in name: String) async -> String {
        let file = url(name)
        return await Task.detached(priority: .userInitiated) {
            guard let image = NSImage(contentsOf: file), let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return "" }
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            request.automaticallyDetectsLanguage = true
            try? VNImageRequestHandler(cgImage: cg).perform([request])
            return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
        }.value
    }

    // MARK: The window you were in

    /// The front window of another app (Nabız's own windows and the launcher are skipped): what "Ask about this
    /// window" captures. Nil when none is on screen.
    static func frontWindow() -> (id: CGWindowID, app: String, title: String?)? {
        let own = ProcessInfo.processInfo.processIdentifier
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        for info in list {
            guard (info[kCGWindowOwnerPID as String] as? Int).map(Int32.init) != own,
                  (info[kCGWindowLayer as String] as? Int) == 0,
                  (info[kCGWindowAlpha as String] as? Double ?? 1) > 0,
                  let number = info[kCGWindowNumber as String] as? CGWindowID,
                  let app = info[kCGWindowOwnerName as String] as? String,
                  let boundsInfo = info[kCGWindowBounds as String] as? [String: Any],
                  let bounds = CGRect(dictionaryRepresentation: boundsInfo as CFDictionary), bounds.width > 120, bounds.height > 80
            else { continue }
            let title = (info[kCGWindowName as String] as? String).flatMap { $0.isEmpty ? nil : $0 }
            return (number, app, title)
        }
        return nil
    }

    /// Captures that window as an attachment (stored like any image); the error says what to do when it can't.
    @MainActor static func captureFrontWindow() async -> Result<(name: String, label: String), AIError> {
        guard CGPreflightScreenCaptureAccess() else {
            // macOS lists Nabız and opens the right page; the permission only applies after Nabız reopens.
            ScreenAccess.openSettings()
            return .failure(AIError(L("Pencereyi görmek için Nabız'a Ekran Kaydı izni ver (Sistem Ayarları açıldı), sonra Nabız'ı yeniden aç",
                                      "To see the window, allow Screen Recording for Nabız (System Settings is open), then reopen Nabız")))
        }
        guard let front = frontWindow() else {
            return .failure(AIError(L("Ekranda başka bir uygulamanın penceresi yok", "No other app's window is on screen")))
        }
        let image: CGImage
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            guard let window = content.windows.first(where: { $0.windowID == front.id }) else {
                return .failure(AIError(L("\(front.app) penceresi artık ekranda değil", "The \(front.app) window is no longer on screen")))
            }
            let config = SCStreamConfiguration()
            // Sharp on Retina, and no bigger than what's kept anyway.
            let scale = min(2, maxSide / max(window.frame.width, window.frame.height, 1))
            config.width = max(1, Int((window.frame.width * scale).rounded()))
            config.height = max(1, Int((window.frame.height * scale).rounded()))
            config.showsCursor = false
            image = try await SCScreenshotManager.captureImage(contentFilter: SCContentFilter(desktopIndependentWindow: window), configuration: config)
        } catch {
            return .failure(AIError(L("Pencerenin görüntüsü alınamadı: ", "Couldn't capture the window: ") + error.localizedDescription))
        }
        guard let name = store(NSImage(cgImage: image, size: .zero)) else {
            return .failure(AIError(L("Görüntü kaydedilemedi", "Couldn't keep the picture")))
        }
        return .success((name, windowLabel(app: front.app, title: front.title)))
    }

    /// "Safari — Apple", or just the app when the title only repeats its name.
    static func windowLabel(app: String, title: String?) -> String {
        guard let title, !title.isEmpty, title != app else { return app }
        return "\(app) — \(title)"
    }

    /// What an AI that can't see the image reads instead.
    static func describe(_ text: String) -> String {
        text.isEmpty ? "(An image; no readable text in it.)" : "(An image. The text in it:)\n\(text)"
    }

    /// Claude's stdin when images go along: one stream-json user message with the images and the prompt.
    static func claudeMessage(prompt: String, images: [URL]) -> String {
        var content: [[String: Any]] = images.compactMap { url in
            guard let data = try? Data(contentsOf: url) else { return nil }
            return ["type": "image", "source": ["type": "base64", "media_type": "image/jpeg", "data": data.base64EncodedString()]]
        }
        content.append(["type": "text", "text": prompt])
        let message: [String: Any] = ["type": "user", "message": ["role": "user", "content": content]]
        guard let data = try? JSONSerialization.data(withJSONObject: message) else { return prompt }
        return String(decoding: data, as: UTF8.self) + "\n"
    }
}
