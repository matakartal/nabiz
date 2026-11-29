// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import Testing
@testable import Nabiz

/// The screenshot editor's geometry, undo, numbering and export.
@MainActor
@Suite("Screenshot editor")
struct ShotTests {
    /// A 200×100 point image at Retina scale (400×200 pixels), half red half blue.
    private func makeDoc() -> ShotDocument {
        let ctx = CGContext(data: nil, width: 400, height: 200, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: 200, height: 200))
        ctx.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 1, alpha: 1))
        ctx.fill(CGRect(x: 200, y: 0, width: 200, height: 200))
        let doc = ShotDocument(image: ctx.makeImage()!, scale: 2)
        doc.background = ShotBackground()
        return doc
    }

    @Test func boundsInPoints() {
        let doc = makeDoc()
        #expect(doc.bounds == CGRect(x: 0, y: 0, width: 200, height: 100))
        #expect(doc.documentRect == doc.bounds)
    }

    @Test func exportKeepsPixelsAndCrop() throws {
        let doc = makeDoc()
        var image = try #require(ShotRenderer.export(doc))
        #expect(image.width == 400 && image.height == 200)
        doc.crop = CGRect(x: 10, y: 10, width: 50, height: 40)
        image = try #require(ShotRenderer.export(doc))
        #expect(image.width == 100 && image.height == 80)
        doc.background.enabled = true
        doc.background.padding = 20
        image = try #require(ShotRenderer.export(doc))
        #expect(image.width == 180 && image.height == 160)
    }

    @Test func undoAndRedo() {
        let doc = makeDoc()
        doc.add(ShotItem(kind: .rect, start: .zero, end: CGPoint(x: 10, y: 10), ink: ShotInk.palette[0], size: .medium))
        doc.add(ShotItem(kind: .line, start: .zero, end: CGPoint(x: 10, y: 10), ink: ShotInk.palette[0], size: .medium))
        #expect(doc.items.count == 2)
        doc.undo()
        #expect(doc.items.count == 1)
        doc.redo()
        #expect(doc.items.count == 2)
        #expect(doc.hasUnsavedChanges)
        doc.savedChanges = doc.changes
        #expect(!doc.hasUnsavedChanges)
    }

    @Test func cancelledAddLeavesNoUndoStep() {
        let doc = makeDoc()
        let item = ShotItem(kind: .arrow, start: .zero, end: .zero, ink: ShotInk.palette[0], size: .medium)
        doc.add(item)
        doc.cancelAdd(item.id)
        #expect(doc.items.isEmpty)
        #expect(!doc.canUndo)
    }

    @Test func countersRenumberAfterDelete() {
        let doc = makeDoc()
        let counters = (0..<3).map { i in
            ShotItem(kind: .counter, start: CGPoint(x: 20 * i, y: 20), end: .zero, ink: ShotInk.palette[0], size: .medium)
        }
        counters.forEach(doc.add)
        #expect(doc.number(of: counters[2]) == 3)
        doc.selection = counters[0].id
        doc.deleteSelection()
        #expect(doc.number(of: counters[2]) == 2)
    }

    @Test func hitTesting() {
        let line = ShotItem(kind: .line, start: .zero, end: CGPoint(x: 100, y: 0), ink: ShotInk.palette[0], size: .medium)
        #expect(ShotRenderer.hit(line, CGPoint(x: 50, y: 3), slop: 2))
        #expect(!ShotRenderer.hit(line, CGPoint(x: 50, y: 20), slop: 2))
        let box = ShotItem(kind: .rect, start: .zero, end: CGPoint(x: 100, y: 100), ink: ShotInk.palette[0], size: .medium)
        #expect(ShotRenderer.hit(box, CGPoint(x: 0, y: 50), slop: 2))
        #expect(!ShotRenderer.hit(box, CGPoint(x: 50, y: 50), slop: 2))
    }

    @Test func shiftConstrains() {
        let p = CGPoint(x: 100, y: 10).constrained(from: .zero, box: false)
        #expect(abs(p.y) < 0.001)
        let square = CGPoint(x: 30, y: -10).constrained(from: .zero, box: true)
        #expect(square == CGPoint(x: 30, y: -30))
    }

    @Test func pixelateHidesTheRegion() throws {
        let doc = makeDoc()
        #expect(doc.hidden(pixelate: true) != nil)
        #expect(doc.hidden(pixelate: false) != nil)
        let image = try #require(ShotRenderer.export(doc))
        #expect(ShotRenderer.encode(image, type: "png", scale: 2) != nil)
        #expect(ShotRenderer.encode(image, type: "jpg", scale: 2) != nil)
    }

    @Test func frameOnlyEditIsUnsaved() {
        UserDefaults.standard.removeObject(forKey: "shot.background")
        defer { UserDefaults.standard.removeObject(forKey: "shot.background") }
        let doc = makeDoc()
        #expect(!doc.hasUnsavedChanges)
        doc.setBackground { $0.enabled = true }
        #expect(doc.hasUnsavedChanges)
        doc.undo()
        #expect(!doc.hasUnsavedChanges)
    }

    @Test func nudgesUndoAsOneStep() {
        let doc = makeDoc()
        let item = ShotItem(kind: .rect, start: .zero, end: CGPoint(x: 10, y: 10), ink: ShotInk.palette[0], size: .medium)
        doc.add(item)
        let now = Date()
        for i in 0..<5 { doc.nudge(item.id, by: CGVector(dx: 1, dy: 0), now: now.addingTimeInterval(Double(i) * 0.2)) }
        #expect(doc.items.first?.start.x == 5)
        doc.undo()
        #expect(doc.items.first?.start.x == 0)
        doc.undo()
        #expect(doc.items.isEmpty)
        // A pause between presses starts a new step.
        doc.redo()
        doc.nudge(item.id, by: CGVector(dx: 1, dy: 0), now: now)
        doc.nudge(item.id, by: CGVector(dx: 1, dy: 0), now: now.addingTimeInterval(5))
        doc.undo()
        #expect(doc.items.first?.start.x == 1)
    }

    @Test func textUndoStepOnlyForARealChange() {
        let doc = makeDoc()
        var item = ShotItem(kind: .text, start: .zero, end: .zero, ink: ShotInk.palette[0], size: .medium)
        item.text = "Hello"
        doc.add(item)
        let before = doc.items
        doc.update(item.id) { $0.text = "Hello there" }
        doc.checkpoint(before: before)
        #expect(doc.items.first?.text == "Hello there")
        doc.undo()
        #expect(doc.items.first?.text == "Hello")
        #expect(doc.canRedo)
    }

    @Test func pixelBlocksGrowWithTheMark() {
        #expect(ShotDocument.pixelBlock(for: CGRect(x: 0, y: 0, width: 200, height: 16)) >= 14)
        #expect(ShotDocument.pixelBlock(for: CGRect(x: 0, y: 0, width: 400, height: 90)) >= 30)
        let doc = makeDoc()
        #expect(doc.hidden(pixelate: true, block: 30) != nil)
        doc.add(ShotItem(kind: .blur, start: .zero, end: CGPoint(x: 50, y: 50), ink: ShotInk.palette[0], size: .medium, style: 2))
        #expect(ShotRenderer.export(doc) != nil)
    }

    @Test func squareFromCentreStaysSquare() {
        let bounds = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let anchor = CGPoint(x: 500, y: 400)
        let rect = ShotSelector.dragRect(anchor: anchor, pointer: CGPoint(x: 560, y: 420), square: true, fromCentre: true, in: bounds)
        #expect(rect == CGRect(x: 440, y: 340, width: 120, height: 120))
        // Near an edge it shrinks instead of being cut into a rectangle.
        let edge = ShotSelector.dragRect(anchor: CGPoint(x: 30, y: 400), pointer: CGPoint(x: 130, y: 420), square: true, fromCentre: true, in: bounds)
        #expect(edge.width == edge.height && edge.width == 60)
        let plain = ShotSelector.dragRect(anchor: anchor, pointer: CGPoint(x: 450, y: 480), square: true, fromCentre: false, in: bounds)
        #expect(plain == CGRect(x: 420, y: 400, width: 80, height: 80))
        let centre = ShotSelector.dragRect(anchor: anchor, pointer: CGPoint(x: 560, y: 420), square: false, fromCentre: true, in: bounds)
        #expect(centre == CGRect(x: 440, y: 380, width: 120, height: 40))
    }

    /// Nabız's own windows (Komuta, Settings) can be picked; only the capture's extras and floating windows can't.
    @Test func ownWindowsCanBeTaken() {
        let info: [String: Any] = [
            kCGWindowLayer as String: 0,
            kCGWindowNumber as String: CGWindowID(42),
            kCGWindowOwnerPID as String: ProcessInfo.processInfo.processIdentifier,
            kCGWindowBounds as String: CGRect(x: 0, y: 0, width: 800, height: 600).dictionaryRepresentation,
        ]
        #expect(ShotSelector.takeable(info, excluding: [])?.id == 42)
        #expect(ShotSelector.takeable(info, excluding: [42]) == nil)
        var floating = info
        floating[kCGWindowLayer as String] = 3
        #expect(ShotSelector.takeable(floating, excluding: []) == nil)
        var tiny = info
        tiny[kCGWindowBounds as String] = CGRect(x: 0, y: 0, width: 20, height: 20).dictionaryRepresentation
        #expect(ShotSelector.takeable(tiny, excluding: []) == nil)
    }

    @Test func newFileNeverReusesAName() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let now = Date()
        let first = Capture.newFile(extension: "jpg", in: folder, now: now)
        #expect(first.pathExtension == "jpg")
        try Data([1]).write(to: first)
        let second = Capture.newFile(extension: "jpg", in: folder, now: now)
        #expect(second != first)
        #expect(second.deletingPathExtension().lastPathComponent.hasSuffix(" 2"))
    }

    @Test func logIsTrimmed() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).log")
        defer { try? FileManager.default.removeItem(at: url) }
        let line = String(repeating: "x", count: 99) + "\n"
        try Data(String(repeating: line, count: 5000).utf8).write(to: url)
        ShotLog.trim(url, limit: 400_000, keep: 200_000)
        let size = try #require(try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int)
        #expect(size <= 200_000 && size > 190_000)
        #expect(try String(contentsOf: url, encoding: .utf8).hasPrefix("x"))
    }
}
