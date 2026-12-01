// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation

/// A list kept in UserDefaults, read one entry at a time: an entry this version can't read (saved by a newer one,
/// say) is skipped instead of emptying the whole list, which the next save would then write over the real one. The
/// list as it was is kept beside it under `<key>.unreadable`.
enum SavedList {
    static func decode<T: Decodable>(_ type: T.Type, from data: Data, key: String) -> [T]? {
        guard let entries = try? JSONDecoder().decode([Lossy<T>].self, from: data) else {
            keep(data, key: key)
            return nil
        }
        let read = entries.compactMap(\.value)
        if read.count < entries.count { keep(data, key: key) }
        return read
    }

    static func decode<T: Decodable>(_ type: T.Type, key: String) -> [T]? {
        UserDefaults.standard.data(forKey: key).flatMap { decode(type, from: $0, key: key) }
    }

    private static func keep(_ data: Data, key: String) {
        let aside = key + ".unreadable"
        if UserDefaults.standard.data(forKey: aside) == nil { UserDefaults.standard.set(data, forKey: aside) }
    }

    private struct Lossy<T: Decodable>: Decodable {
        let value: T?
        init(from decoder: Decoder) throws { value = try? T(from: decoder) }
    }
}
