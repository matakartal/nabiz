// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import CoreGraphics
import Foundation
import Testing
@testable import Nabiz

@Suite("Hyper key, selection bar and file shelf")
struct NewToolsTests {
    private let hidutilOutput = """
    (
            {
            HIDKeyboardModifierMappingDst = 30064771300;
            HIDKeyboardModifierMappingSrc = 30064771296;
        },
            {
            HIDKeyboardModifierMappingDst = 30064771113;
            HIDKeyboardModifierMappingSrc = 30064771129;
        }
    )
    """

    @Test("hidutil's mappings are read in order, and none from (null)")
    func readsMappings() {
        let read = HyperKey.mappings(fromHidutil: hidutilOutput)
        #expect(read.map(\.src) == [30064771296, 30064771129])
        #expect(read.map(\.dst) == [30064771300, 30064771113])
        #expect(HyperKey.mappings(fromHidutil: "(null)").isEmpty)
    }

    @Test("Turning it on replaces only what Caps Lock did; off takes out only ours")
    func merges() {
        let current = HyperKey.mappings(fromHidutil: hidutilOutput)
        let on = HyperKey.merged(current, on: true)
        #expect(on.count == 2)
        #expect(on.first?.src == 30064771296)
        #expect(on.last.map { $0.src == HyperKey.capsLock && $0.dst == HyperKey.f18 } == true)
        let off = HyperKey.merged(on, on: false)
        #expect(off.map(\.src) == [30064771296])
        // A Caps Lock mapping the user made themselves stays when Hyper is off.
        #expect(HyperKey.merged(current, on: false).count == 2)
        #expect(HyperKey.json([(HyperKey.capsLock, HyperKey.f18)])
            == "{\"UserKeyMapping\":[{\"HIDKeyboardModifierMappingSrc\":30064771129,\"HIDKeyboardModifierMappingDst\":30064771181}]}")
        #expect(HyperKey.json([]) == "{\"UserKeyMapping\":[]}")
    }

    @MainActor
    @Test("The bar opens links, works out sums and keeps AI away from passwords")
    func selectionActions() {
        let link = SelectionActions.for("https://example.com/a?b=1", aiOn: true)
        #expect(link.first == .open(URL(string: "https://example.com/a?b=1")!))
        #expect(SelectionActions.link("see https://example.com") == nil)
        #expect(SelectionActions.link("ata@example.com")?.scheme == "mailto")
        #expect(SelectionActions.answer("12*4") != nil)
        #expect(SelectionActions.answer("42") == nil)
        #expect(SelectionActions.answer("just some words") == nil)
        let plain = SelectionActions.for("hello world", aiOn: true)
        #expect(plain.contains(.translate) && plain.contains(.ask))
        #expect(plain.contains(.transform(.upper)))
        #expect(!SelectionActions.for("hello world", aiOn: false).contains(.ask))
        // Already upper case: no "UPPERCASE" to offer.
        #expect(!SelectionActions.for("HELLO", aiOn: false).contains(.transform(.upper)))
        let secret = SelectionActions.for("hK3jd8Qw2LmZ9xPq7RtY", aiOn: true)
        #expect(!secret.contains(.ask) && !secret.contains(.translate))
    }

    @Test("A shake is four quick turns; a slow wiggle or a straight drag isn't")
    func shake() {
        var detector = ShakeDetector()
        var fired = false
        var time: TimeInterval = 0
        for leg in 0..<6 {
            for _ in 0..<5 {
                time += 0.02
                if detector.add(leg.isMultiple(of: 2) ? 8 : -8, at: time) { fired = true }
            }
        }
        #expect(fired)

        var straight = ShakeDetector()
        #expect(!(0..<100).contains { straight.add(10, at: Double($0) * 0.01) })

        var slow = ShakeDetector()
        time = 0
        var slowFired = false
        for leg in 0..<6 {
            for _ in 0..<5 {
                time += 0.2
                if slow.add(leg.isMultiple(of: 2) ? 8 : -8, at: time) { slowFired = true }
            }
        }
        #expect(!slowFired)
    }
}
