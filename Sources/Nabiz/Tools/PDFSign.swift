// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import PDFKit

/// Signing a PDF in one step: the signature drawn once in the editor goes at the bottom right of the last page, as
/// the page is seen (turned pages and cropped pages too), and the signed copy can go straight into a new e-mail.
extension PDFTools {
    /// Where the signature goes on a page.
    struct SignatureSpot: Equatable {
        /// The signature's rectangle as the page is seen: 0,0 at the bottom left of what shows, upright.
        let frame: CGRect
        /// From that upright view to the page's own coordinates (which may be turned and start anywhere).
        let transform: CGAffineTransform

        /// The rectangle it takes on the page, in the page's own coordinates.
        var pageRect: CGRect { frame.applying(transform) }
    }

    /// The bottom right of what shows of a page (`crop`), as it's seen when turned by `rotation` degrees: a margin
    /// from the edges, about as wide as a hand-written signature, never taller than a strip at the bottom.
    /// `aspect` is the signature's height divided by its width.
    static func signatureSpot(crop: CGRect, rotation: Int, aspect: CGFloat) -> SignatureSpot {
        let turns = ((rotation / 90) % 4 + 4) % 4
        let sideways = turns % 2 == 1
        let seen = CGSize(width: sideways ? crop.height : crop.width, height: sideways ? crop.width : crop.height)
        let aspect = max(aspect, 0.01)
        var width = min(170, seen.width * 0.3)
        var height = width * aspect
        if height > seen.height * 0.12 {
            height = seen.height * 0.12
            width = height / aspect
        }
        let margin = max(18, min(seen.width, seen.height) * 0.06)
        let frame = CGRect(x: seen.width - margin - width, y: margin, width: width, height: height)
        // The same turns the page numbers use, from the cropped corner: a page turned right shows its own top right
        // corner at the bottom right.
        let transform: CGAffineTransform = switch turns {
        case 1: CGAffineTransform(translationX: crop.maxX, y: crop.minY).rotated(by: .pi / 2)
        case 2: CGAffineTransform(translationX: crop.maxX, y: crop.maxY).rotated(by: .pi)
        case 3: CGAffineTransform(translationX: crop.minX, y: crop.maxY).rotated(by: -.pi / 2)
        default: CGAffineTransform(translationX: crop.minX, y: crop.minY)
        }
        return SignatureSpot(frame: frame, transform: transform)
    }

    /// A new PDF with `signature` on the last page; everything else (text, links, form fields, bookmarks) stays.
    static func sign(_ input: URL, signature: CGImage, to output: URL) throws {
        let document = try openUnlocked(input)
        guard let last = document.page(at: document.pageCount - 1) else { throw FileToolError.unreadable(input.lastPathComponent) }
        let spot = signatureSpot(crop: last.bounds(for: .cropBox), rotation: last.rotation,
                                 aspect: CGFloat(signature.height) / CGFloat(max(1, signature.width)))
        try redraw(input, to: output) { context, index, count, _ in
            guard index == count - 1 else { return }
            context.saveGState()
            context.concatenate(spot.transform)
            context.interpolationQuality = .high
            context.draw(signature, in: spot.frame)
            context.restoreGState()
        }
    }

    /// Bigger than this, a signed PDF is made smaller before it goes into an e-mail.
    static let mailLimit: Int64 = 10 * 1024 * 1024
}

@MainActor
extension FileJobs {
    /// Signs each PDF with the saved signature and shows the new files in Finder.
    static func sign(_ inputs: [URL]) {
        guard let signature = SignatureStore.load() else { return askForSignature(inputs) }
        run(inputs, label: L("İmzalanıyor", "Signing")) { input in
            Made(outputs: [try signed(input, signature: signature)], note: L("İmzalandı", "Signed"))
        }
    }

    /// Signs each PDF, makes a big one smaller, and opens a new e-mail with them attached.
    static func signAndSend(_ inputs: [URL]) {
        guard let signature = SignatureStore.load() else { return askForSignature(inputs) }
        Monitor.panelActions.flash(L("İmzalanıyor…", "Signing…"))
        Task {
            let result = await Task.detached(priority: .userInitiated) { () -> Result<[URL], Error> in
                Result {
                    try inputs.map { input in
                        let output = try signed(input, signature: signature)
                        shrinkForMail(output)
                        return output
                    }
                }
            }.value
            switch result {
            case .success(let outputs):
                compose(outputs, subject: inputs.count == 1 ? inputs[0].deletingPathExtension().lastPathComponent : "")
            case .failure(let error):
                Monitor.panelActions.flash(error.localizedDescription)
            }
        }
    }

    nonisolated private static func signed(_ input: URL, signature: CGImage) throws -> URL {
        let output = FileTools.output(for: input, note: L("imzalı", "signed"), ext: "pdf")
        try PDFTools.sign(input, signature: signature, to: output)
        return output
    }

    /// Over the limit: the smaller copy takes the signed file's place. When it doesn't get smaller it stays as it is.
    nonisolated private static func shrinkForMail(_ url: URL) {
        guard FileTools.size(url) > PDFTools.mailLimit else { return }
        let temporary = FileManager.default.temporaryDirectory.appendingPathComponent("nabiz-\(UUID().uuidString).pdf")
        guard (try? PDFTools.compress(url, to: temporary)) != nil else { return }
        if (try? FileManager.default.replaceItemAt(url, withItemAt: temporary)) == nil {
            try? FileManager.default.removeItem(at: temporary)
        }
    }

    private static func compose(_ files: [URL], subject: String) {
        guard let mail = NSSharingService(named: .composeEmail), mail.canPerform(withItems: files) else {
            Monitor.panelActions.flash(L("E-posta açılamadı; imzalı dosya Finder'da", "Couldn't open an e-mail; the signed file is in Finder"))
            NSWorkspace.shared.activateFileViewerSelecting(files)
            return
        }
        if !subject.isEmpty { mail.subject = subject }
        mail.perform(withItems: files)
        Monitor.panelActions.flash(L("İmzalandı, e-postaya eklendi", "Signed and added to a new e-mail"))
    }

    /// No signature yet: the editor opens on the file with the signature pad, to draw it once.
    private static func askForSignature(_ inputs: [URL]) {
        guard let first = inputs.first else { return }
        Monitor.panelActions.flash(L("Önce imzanı bir kez çiz; sonra hep kullanılır", "Draw your signature once first; it's used from then on"))
        PDFEditor.show(first, signing: true)
    }
}
