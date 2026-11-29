// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import CoreGraphics
import Foundation
import Testing
@testable import Nabiz

/// The area picker's shapes, the scrolling capture's stitching, finding sensitive text and the history's tidying.
@MainActor
@Suite("Screenshot features")
struct ShotFeatureTests {
    private let screen = CGRect(x: 0, y: 0, width: 1000, height: 800)

    // MARK: Shapes

    @Test func ratiosKeepTheirShape() {
        let wide = ShotGeometry.rect(anchor: CGPoint(x: 100, y: 100), pointer: CGPoint(x: 260, y: 130), shape: .ratio(16, 9),
                                     scale: 2, fromCentre: false, in: screen)
        #expect(abs(wide.width / wide.height - 16.0 / 9.0) < 0.001)
        #expect(wide.width == 160)
        let tall = ShotGeometry.rect(anchor: CGPoint(x: 500, y: 400), pointer: CGPoint(x: 520, y: 600), shape: .ratio(9, 16),
                                     scale: 2, fromCentre: false, in: screen)
        #expect(abs(tall.height / tall.width - 16.0 / 9.0) < 0.001 && tall.height == 200)
        // Near the edge it shrinks, still in shape.
        let edge = ShotGeometry.rect(anchor: CGPoint(x: 900, y: 100), pointer: CGPoint(x: 1000, y: 300), shape: .ratio(4, 3),
                                     scale: 2, fromCentre: false, in: screen)
        #expect(edge.maxX <= 1000 && abs(edge.width / edge.height - 4.0 / 3.0) < 0.001)
    }

    /// A window shot taken with room around it loses the empty edges and keeps the faint shadow.
    @Test func windowShotLosesItsEmptyEdges() throws {
        let ctx = try #require(CGContext(data: nil, width: 300, height: 200, bitsPerComponent: 8, bytesPerRow: 0,
                                         space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        // A barely visible shadow around an opaque window, both off in the top-left part of a larger empty picture.
        ctx.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.01))
        ctx.fill(CGRect(x: 10, y: 60, width: 180, height: 120))
        ctx.setFillColor(CGColor(srgbRed: 0.3, green: 0.3, blue: 0.3, alpha: 1))
        ctx.fill(CGRect(x: 30, y: 80, width: 140, height: 80))
        let image = try #require(ctx.makeImage())
        let trimmed = try #require(ShotGeometry.trimmed(image))
        #expect(trimmed.width == 180 && trimmed.height == 120)
        // Nothing to cut, or nothing to show: no new picture.
        #expect(ShotGeometry.trimmed(trimmed) == nil)
        let empty = try #require(CGContext(data: nil, width: 20, height: 20, bitsPerComponent: 8, bytesPerRow: 0,
                                           space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        #expect(ShotGeometry.trimmed(try #require(empty.makeImage())) == nil)
    }

    /// macOS's shadow falls lower than it rises; the shot gets room above so the window sits in the middle.
    @Test func windowShotIsCentredInItsShadow() throws {
        let ctx = try #require(CGContext(data: nil, width: 300, height: 200, bitsPerComponent: 8, bytesPerRow: 0,
                                         space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        // Drawing starts at the bottom: the shadow reaches 40 below the window and 20 above and to each side.
        ctx.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.2))
        ctx.fill(CGRect(x: 10, y: 40, width: 180, height: 140))
        ctx.setFillColor(CGColor(srgbRed: 0.3, green: 0.3, blue: 0.3, alpha: 1))
        ctx.fill(CGRect(x: 30, y: 80, width: 140, height: 80))
        let image = try #require(ctx.makeImage())
        let shot = try #require(ShotGeometry.trimmed(image))
        #expect(shot.width == 180 && shot.height == 160)
        // 40 rows of room above the window and 40 below it.
        let check = try #require(CGContext(data: nil, width: shot.width, height: shot.height, bitsPerComponent: 8, bytesPerRow: 0,
                                           space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        check.draw(shot, in: CGRect(x: 0, y: 0, width: shot.width, height: shot.height))
        let bytes = try #require(check.data).bindMemory(to: UInt8.self, capacity: check.bytesPerRow * shot.height)
        let alpha = { (x: Int, y: Int) in bytes[y * check.bytesPerRow + x * 4 + 3] }
        #expect(alpha(90, 39) < 240 && alpha(90, 40) == 255 && alpha(90, 119) == 255 && alpha(90, 120) < 240)
        #expect(alpha(19, 80) < 240 && alpha(20, 80) == 255 && alpha(159, 80) == 255 && alpha(160, 80) < 240)
        // The space added above is empty, not shadow.
        #expect(alpha(90, 5) == 0)

        let layout = ShotGeometry.centred(visible: CGRect(x: 0, y: 0, width: 100, height: 100), window: CGRect(x: 10, y: 5, width: 80, height: 75))
        #expect(layout.size == CGSize(width: 100, height: 115) && layout.origin == CGPoint(x: 0, y: 15))
    }

    @Test func fixedSizesAreInPixelsAndStayOnScreen() {
        let rect = ShotGeometry.rect(anchor: CGPoint(x: 100, y: 100), pointer: CGPoint(x: 110, y: 110), shape: .pixels(1280, 720),
                                     scale: 2, fromCentre: false, in: screen)
        #expect(rect.size == CGSize(width: 640, height: 360))
        let slid = ShotGeometry.rect(anchor: CGPoint(x: 900, y: 700), pointer: CGPoint(x: 950, y: 750), shape: .pixels(1280, 720),
                                     scale: 2, fromCentre: false, in: screen)
        #expect(slid.maxX == 1000 && slid.maxY == 800 && slid.width == 640)
        // A fixed size doesn't resize from a handle.
        #expect(ShotGeometry.resize(rect, handle: 3, to: CGPoint(x: 900, y: 700), shape: .pixels(1280, 720), scale: 2, in: screen) == rect)
    }

    @Test func handlesResizeAndArrowsMove() {
        let rect = CGRect(x: 100, y: 100, width: 200, height: 100)
        #expect(ShotGeometry.resize(rect, handle: 3, to: CGPoint(x: 400, y: 300), shape: .free, scale: 2, in: screen)
            == CGRect(x: 100, y: 100, width: 300, height: 200))
        #expect(ShotGeometry.resize(rect, handle: 6, to: CGPoint(x: 50, y: 999), shape: .free, scale: 2, in: screen)
            == CGRect(x: 50, y: 100, width: 250, height: 100))
        let square = ShotGeometry.resize(CGRect(x: 100, y: 100, width: 100, height: 100), handle: 7, to: CGPoint(x: 250, y: 0),
                                         shape: .ratio(1, 1), scale: 2, in: screen)
        #expect(square.width == 150 && square.height == 150)
        #expect(ShotGeometry.move(rect, by: CGVector(dx: 0.5, dy: -200), in: screen) == CGRect(x: 100.5, y: 0, width: 200, height: 100))
        #expect(ShotGeometry.grow(rect, by: CGVector(dx: -500, dy: 10), pixel: 0.5, in: screen).width == 0.5)
    }

    @Test func customSizesAreRead() {
        #expect(ShotShape.parse("1600x900") == .pixels(1600, 900))
        #expect(ShotShape.parse(" 1080 × 1350 ") == .pixels(1080, 1350))
        #expect(ShotShape.parse("wide") == nil && ShotShape.parse("10x10") == nil)
        #expect(ShotShape.presets(custom: "1600x900").last == .pixels(1600, 900))
        #expect(ShotShape.presets(custom: "1280x720").count == ShotShape.presets(custom: "").count)
    }

    // MARK: Stitching

    /// A long page of rows that differ, and a frame of it starting at `top`.
    private func page(_ height: Int, width: Int = 24) -> [UInt8] {
        var seed: UInt32 = 7
        return (0..<(height * width)).map { _ in
            seed = seed &* 1_103_515_245 &+ 12_345
            return UInt8(truncatingIfNeeded: seed >> 16)
        }
    }

    private func frame(_ page: [UInt8], top: Int, height: Int, width: Int = 24) -> GrayFrame {
        GrayFrame(width: width, height: height, pixels: Array(page[(top * width)..<((top + height) * width)]))
    }

    @Test func findsHowFarThePageScrolled() {
        let long = page(600)
        let a = frame(long, top: 0, height: 200)
        #expect(ShotStitch.offset(a, frame(long, top: 70, height: 200)) == 70)
        #expect(ShotStitch.offset(a, frame(long, top: 150, height: 200)) == 150)
        #expect(ShotStitch.offset(a, a) == 0)
        // Scrolled further than a frame: nothing in common.
        #expect(ShotStitch.offset(a, frame(long, top: 300, height: 200)) == nil)
    }

    @Test func joinsPiecesTopToBottom() throws {
        func solid(_ gray: CGFloat, height: Int) throws -> CGImage {
            let ctx = try #require(CGContext(data: nil, width: 10, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                             space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            ctx.setFillColor(CGColor(gray: gray, alpha: 1))
            ctx.fill(CGRect(x: 0, y: 0, width: 10, height: height))
            return try #require(ctx.makeImage())
        }
        let joined = try #require(ShotStitch.join([try solid(0, height: 30), try solid(1, height: 12)]))
        #expect(joined.width == 10 && joined.height == 42)
        let gray = try #require(GrayFrame(joined, columns: 10))
        #expect(gray.pixels[0] < 20)
        #expect(gray.pixels[41 * 10] > 230)
    }

    // MARK: Sensitive text

    private func kinds(_ text: String) -> [ShotRedact.Kind] { ShotRedact.find(text).map(\.kind) }

    private func found(_ text: String) -> [String] { ShotRedact.find(text).map { String(text[$0.range]) } }

    @Test func findsEmailsPhonesAndAddresses() {
        #expect(found("Write to ayse.yilmaz@ornek.com.tr today") == ["ayse.yilmaz@ornek.com.tr"])
        #expect(kinds("Ara: +90 532 123 45 67") == [.phone])
        #expect(kinds("Tel 0212 555 12 34") == [.phone])
        #expect(kinds("Call (555) 123-4567 or +1 555 123 4567") == [.phone, .phone])
        #expect(found("Sunucu 192.168.1.20 kapalı") == ["192.168.1.20"])
        #expect(kinds("fe80:0000:0000:0000:0202:b3ff:fe1e:8329") == [.ip])
        // Dates, times and versions are not phone numbers or addresses.
        #expect(kinds("29.11.2026 14:30, sürüm 1.12.0") == [])
    }

    @Test func findsCardsAndIBANsOnlyWhenTheyCheckOut() {
        #expect(kinds("Kart: 4111 1111 1111 1111") == [.card])
        #expect(kinds("Kart: 4111 1111 1111 1112") == [])
        #expect(ShotRedact.luhn("79927398713") && !ShotRedact.luhn("79927398710"))
        #expect(kinds("IBAN: TR33 0006 1005 1978 6457 8413 26") == [.iban])
        #expect(kinds("TR330006100519786457841326") == [.iban])
        #expect(kinds("GB82 WEST 1234 5698 7654 32") == [.iban])
        #expect(!ShotRedact.ibanValid("TR33 0006 1005 1978 6457 8413 27"))
    }

    @Test func findsKeysButNotWords() {
        #expect(kinds("export OPENAI_API_KEY=sk-proj-abcDEF1234567890ghijKLMN") == [.token])
        #expect(kinds("ghp_A1b2C3d4E5f6G7h8I9j0K1l2M3n4O5p6Q7r8") == [.token])
        #expect(kinds("commit 3f2a9c1b7e4d6a8f0c2e4b6d8f0a1c3e5b7d9f1a") == [.token])
        #expect(kinds("Kuşkusuzhiçbirşeyolmayacaktırbukonuşmada uzun kelime") == [])
        #expect(kinds("internationalization") == [])
    }

    // MARK: History and names

    @Test func historyForgetsTheOldAndTheExtra() {
        let now = Date()
        let entries = (0..<5).map { ShotHistory.Entry(url: URL(fileURLWithPath: "/tmp/\($0).png"), date: now.addingTimeInterval(-Double($0) * 3600)) }
        #expect(ShotHistory.expired(entries, keep: 3, now: now).map(\.url.lastPathComponent).sorted() == ["3.png", "4.png"])
        let old = ShotHistory.Entry(url: URL(fileURLWithPath: "/tmp/old.png"), date: now.addingTimeInterval(-31 * 86_400))
        #expect(ShotHistory.expired(entries + [old], keep: 30, now: now).map(\.url) == [old.url])
    }

    @Test func fileNamesCarryTheAppWhenAsked() {
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let plain = Capture.fileName(now: date, app: nil)
        #expect(!plain.contains("("))
        #expect(Capture.fileName(now: date, app: "Safari") == plain + " (Safari)")
        #expect(!Capture.fileName(now: date, app: "a/b:c").contains("/"))
    }

    @Test func launcherFindsScreenshots() {
        #expect(LauncherModel.asksForScreenshots("screens"))
        #expect(LauncherModel.asksForScreenshots("ekran gö"))
        #expect(LauncherModel.asksForScreenshots("ss"))
        #expect(!LauncherModel.asksForScreenshots("s"))
        #expect(!LauncherModel.asksForScreenshots("safari"))
    }
}
