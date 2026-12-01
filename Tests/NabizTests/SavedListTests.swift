// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation
import Testing
@testable import Nabiz

@Suite("Saved lists")
struct SavedListTests {
    private struct Item: Codable, Equatable { var name: String; var count: Int }

    /// One entry this version can't read is skipped; the rest of the list stays, and the original is kept aside.
    @Test func skipsAnUnreadableEntry() {
        let key = "test.savedList.\(UUID().uuidString)"
        defer {
            UserDefaults.standard.removeObject(forKey: key)
            UserDefaults.standard.removeObject(forKey: key + ".unreadable")
        }
        let data = Data(#"[{"name":"a","count":1},{"name":"b","count":"new"},{"name":"c","count":3}]"#.utf8)
        #expect(SavedList.decode(Item.self, from: data, key: key) == [Item(name: "a", count: 1), Item(name: "c", count: 3)])
        #expect(UserDefaults.standard.data(forKey: key + ".unreadable") == data)
    }

    @Test func readsAWholeList() {
        let data = Data(#"[{"name":"a","count":1}]"#.utf8)
        #expect(SavedList.decode(Item.self, from: data, key: "test.savedList.whole") == [Item(name: "a", count: 1)])
        #expect(UserDefaults.standard.data(forKey: "test.savedList.whole.unreadable") == nil)
    }
}
