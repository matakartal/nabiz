// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import CoreGraphics
import Testing
@testable import Nabiz

@Suite("Window layouts")
struct WindowActionTests {
    private let third: CGFloat = 1 / 3

    private func rect(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> CGRect {
        CGRect(x: x, y: y, width: width, height: height)
    }

    private func same(_ a: CGRect?, _ b: CGRect?) -> Bool {
        guard let a, let b else { return a == nil && b == nil }
        return abs(a.minX - b.minX) < 0.001 && abs(a.minY - b.minY) < 0.001
            && abs(a.width - b.width) < 0.001 && abs(a.height - b.height) < 0.001
    }

    @Test("Quarters and two thirds split the usable screen")
    func quarters() {
        let screen = rect(0, 0, 1200, 800)
        let size = CGSize(width: 400, height: 300)
        #expect(WindowAction.topLeft.target(for: size, in: screen) == rect(0, 400, 600, 400))
        #expect(WindowAction.bottomRight.target(for: size, in: screen) == rect(600, 0, 600, 400))
        #expect(WindowAction.leftTwoThirds.target(for: size, in: screen) == rect(0, 0, 800, 800))
        #expect(WindowAction.rightTwoThirds.target(for: size, in: screen) == rect(400, 0, 800, 800))
    }

    @Test("A gap keeps windows apart by the same amount as from the screen's edge")
    func gap() {
        let screen = rect(0, 0, 1200, 800)
        let left = WindowAction.frame(rect(0, 0, 0.5, 1), in: screen, gap: 8)
        let right = WindowAction.frame(rect(0.5, 0, 0.5, 1), in: screen, gap: 8)
        #expect(left == rect(8, 8, 588, 784))
        #expect(right.minX - left.maxX == 8)
        #expect(screen.maxX - right.maxX == 8)
    }

    @Test("A frame on a layout reads back as that layout, a loose one doesn't")
    func readBack() {
        let screen = rect(0, 25, 1440, 875)
        // Terminal stops a few points short of the half.
        let half = rect(0, 25, 712, 860)
        let unit = WindowAction.unit(of: half, in: screen, slack: 24)
        #expect(same(unit, rect(0, 0, 0.5, 1)))
        #expect(WindowAction.onGrid(unit))
        let loose = WindowAction.unit(of: rect(200, 300, 700, 400), in: screen, slack: 24)
        #expect(!WindowAction.onGrid(loose))
        // With a gap, the edges sit in from the screen's but still count.
        let gapped = WindowAction.frame(rect(0.5, 0, 0.5, 0.5), in: screen, gap: 16)
        #expect(same(WindowAction.unit(of: gapped, in: screen, slack: 24 + 32), rect(0.5, 0, 0.5, 0.5)))
    }

    @Test("An arrow across a half makes a quarter, and the arrows walk the quarters")
    func arrowsMakeQuarters() {
        let leftHalf = WindowAction.leftHalf.unit
        #expect(same(WindowAction.step(.topHalf, from: leftHalf), WindowAction.topLeft.unit))
        #expect(same(WindowAction.step(.bottomHalf, from: leftHalf), WindowAction.bottomLeft.unit))
        #expect(same(WindowAction.step(.leftHalf, from: WindowAction.topHalf.unit), WindowAction.topLeft.unit))
        #expect(same(WindowAction.step(.rightHalf, from: WindowAction.bottomHalf.unit), WindowAction.bottomRight.unit))
        // Between quarters.
        #expect(same(WindowAction.step(.rightHalf, from: WindowAction.topLeft.unit), WindowAction.topRight.unit))
        #expect(same(WindowAction.step(.bottomHalf, from: WindowAction.topRight.unit), WindowAction.bottomRight.unit))
        #expect(same(WindowAction.step(.leftHalf, from: WindowAction.bottomRight.unit), WindowAction.bottomLeft.unit))
        // A quarter already on that side becomes the half there.
        #expect(same(WindowAction.step(.leftHalf, from: WindowAction.topLeft.unit), WindowAction.leftHalf.unit))
        #expect(same(WindowAction.step(.topHalf, from: WindowAction.topLeft.unit), WindowAction.topHalf.unit))
    }

    @Test("The same arrow again goes ½ → ⅔ → ⅓ → ½")
    func arrowsCycle() {
        let twoThirds = WindowAction.step(.leftHalf, from: WindowAction.leftHalf.unit)
        #expect(same(twoThirds, WindowAction.leftTwoThirds.unit))
        let oneThird = WindowAction.step(.leftHalf, from: twoThirds)
        #expect(same(oneThird, WindowAction.leftThird.unit))
        #expect(same(WindowAction.step(.leftHalf, from: oneThird), WindowAction.leftHalf.unit))
        #expect(same(WindowAction.step(.rightHalf, from: WindowAction.rightHalf.unit), WindowAction.rightTwoThirds.unit))
        #expect(same(WindowAction.step(.topHalf, from: WindowAction.topHalf.unit), rect(0, 0, 1, 2 * third)))
        // A wider column split by an arrow keeps its width.
        #expect(same(WindowAction.step(.topHalf, from: WindowAction.leftTwoThirds.unit), rect(0, 0, 2 * third, 0.5)))
    }

    @Test("A window in no layout, or a full-screen one, simply gets the half")
    func arrowsFromAnywhere() {
        #expect(same(WindowAction.step(.leftHalf, from: nil), WindowAction.leftHalf.unit))
        #expect(same(WindowAction.step(.leftHalf, from: WindowAction.maximize.unit), WindowAction.leftHalf.unit))
        #expect(same(WindowAction.step(.topHalf, from: WindowAction.maximize.unit), WindowAction.topHalf.unit))
        #expect(same(WindowAction.step(.leftHalf, from: WindowAction.rightHalf.unit), WindowAction.leftHalf.unit))
        #expect(same(WindowAction.step(.topHalf, from: WindowAction.centerThird.unit), WindowAction.topHalf.unit))
        // Other shortcuts don't build on where the window is.
        #expect(same(WindowAction.step(.topLeft, from: WindowAction.topLeft.unit), WindowAction.topLeft.unit))
    }

    @Test("Several windows fill the screen without overlapping")
    func tiles() {
        #expect(WindowAction.tiles(0, aspect: 1.6).isEmpty)
        #expect(WindowAction.tiles(1, aspect: 1.6) == [rect(0, 0, 1, 1)])
        #expect(WindowAction.tiles(2, aspect: 1.6) == [rect(0, 0, 0.5, 1), rect(0.5, 0, 0.5, 1)])
        #expect(WindowAction.tiles(3, aspect: 1.6) == [rect(0, 0, 0.5, 1), rect(0.5, 0, 0.5, 0.5), rect(0.5, 0.5, 0.5, 0.5)])
        #expect(WindowAction.tiles(4, aspect: 1.6) == [rect(0, 0, 0.5, 0.5), rect(0.5, 0, 0.5, 0.5), rect(0, 0.5, 0.5, 0.5), rect(0.5, 0.5, 0.5, 0.5)])
        // A very wide screen puts them in columns, a tall one in rows.
        #expect(WindowAction.tiles(3, aspect: 2.4).map(\.height) == [1, 1, 1])
        #expect(WindowAction.tiles(2, aspect: 0.6) == [rect(0, 0, 1, 0.5), rect(0, 0.5, 1, 0.5)])
        for count in 1...12 {
            for aspect: CGFloat in [0.6, 1.6, 2.4] {
                let spots = WindowAction.tiles(count, aspect: aspect)
                #expect(spots.count == count)
                // Every spot covers its own part: together exactly the whole screen.
                let area = spots.reduce(0) { $0 + $1.width * $1.height }
                #expect(abs(area - 1) < 0.0001)
                #expect(spots.allSatisfy { $0.minX >= 0 && $0.minY >= 0 && $0.maxX <= 1.0001 && $0.maxY <= 1.0001 })
            }
        }
    }

    @Test("Larger and smaller keep a side against the screen's edge there")
    func resize() {
        let screen = rect(0, 0, 1000, 800)
        let left = rect(0, 0, 500, 800)
        let larger = WindowAction.resized(left, in: screen, by: 0.05, slack: 8)
        #expect(larger == rect(0, 0, 550, 800))
        let smaller = WindowAction.resized(left, in: screen, by: -0.05, slack: 8)
        #expect(smaller.minX == 0 && smaller.width == 450)
        // Full height shrinks from both ends.
        #expect(smaller.minY == 40 && smaller.height == 720)
        // Never under a fifth of the screen.
        let tiny = rect(400, 300, 210, 170)
        #expect(WindowAction.resized(tiny, in: screen, by: -0.05, slack: 8) == tiny)
        // Never off the screen.
        let big = WindowAction.resized(rect(20, 20, 900, 700), in: screen, by: 0.05, slack: 8)
        #expect(big == rect(0, 0, 970, 760))
    }

    @Test("Every window shortcut has its keys and a launcher row")
    func shortcuts() {
        for shortcut in HotKey.Shortcut.windows {
            #expect(shortcut.window?.shortcut != nil)
        }
        let keys = HotKey.Shortcut.allCases.map { "\($0.key)-\($0.modifiers)" }
        #expect(Set(keys).count == keys.count)
        #expect(WindowAction.allCases.allSatisfy { !$0.title.isEmpty && !$0.keywords.isEmpty })
    }
}
