// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import Nabiz

struct BatchRenameTests {
    private let folder = URL(fileURLWithPath: "/tmp/rename-plan")
    private let utc = TimeZone(identifier: "UTC") ?? .current

    private func urls(_ names: String...) -> [URL] { names.map { folder.appendingPathComponent($0) } }
    private func names(_ changes: [BatchRename.Change]) -> [String] { changes.map(\.to.lastPathComponent) }
    private let nothing: (URL) -> Bool = { _ in false }
    /// Only these files are in the folder (any letters' case, as on a Mac disk).
    private func existing(_ names: String...) -> (URL) -> Bool {
        let paths = Set(names.map { folder.appendingPathComponent($0).path.lowercased() })
        return { paths.contains($0.path.lowercased()) }
    }

    // MARK: Typed forms

    @Test func readsTheTypedForms() {
        #expect(BatchRename.parse("rename Tatil ###") == .numbered(prefix: "Tatil ", digits: 3, suffix: ""))
        #expect(BatchRename.parse("adlandır Gezi-## son") == .numbered(prefix: "Gezi-", digits: 2, suffix: " son"))
        #expect(BatchRename.parse("rename Tatil") == .numbered(prefix: "Tatil", digits: 0, suffix: ""))
        #expect(BatchRename.parse("rename date") == .date)
        #expect(BatchRename.parse("ADLANDIR tarih") == .date)
        #expect(BatchRename.parse("rename IMG_=>Tatil ") == .replace(find: "IMG_", with: "Tatil "))
        #expect(BatchRename.parse("rename IMG_ => Tatil") == .replace(find: "IMG_", with: "Tatil"))
        #expect(BatchRename.parse("rename  =>_") == nil)
        #expect(BatchRename.parse("rename copy=>") == .replace(find: "copy", with: ""))
        #expect(BatchRename.parse("rename lower") == .lower)
        #expect(BatchRename.parse("adlandır büyük harf") == .upper)
        #expect(BatchRename.parse("rename title") == .title)
        #expect(BatchRename.parse("rename") == nil)
        #expect(BatchRename.parse("rename   ") == nil)
        #expect(BatchRename.parse("watermark DRAFT") == nil)
        #expect(BatchRename.isKeywordOnly("Adlandır "))
        #expect(!BatchRename.isKeywordOnly("rename x"))
    }

    // MARK: Planning

    @Test func numbersInTheOrderGivenAndKeepsExtensions() {
        let files = urls("b.JPG", "a.png", "c.heic")
        let plan = BatchRename.plan(.numbered(prefix: "Tatil ", digits: 3, suffix: ""), files: files, turkish: false, exists: nothing)
        #expect(names(plan) == ["Tatil 001.JPG", "Tatil 002.png", "Tatil 003.heic"])
        // Past the digits typed, the number just grows.
        let many = (1...12).map { folder.appendingPathComponent("f\($0).txt") }
        #expect(BatchRename.plan(.numbered(prefix: "x", digits: 1, suffix: ""), files: many, turkish: false, exists: nothing).last?.to.lastPathComponent == "x12.txt")
        // A name without #s: one file gets just that, several get numbers.
        #expect(names(BatchRename.plan(.numbered(prefix: "Rapor", digits: 0, suffix: ""), files: urls("a.pdf"), turkish: false, exists: nothing)) == ["Rapor.pdf"])
        #expect(names(BatchRename.plan(.numbered(prefix: "Rapor", digits: 0, suffix: ""), files: urls("a.pdf", "b.pdf"), turkish: false, exists: nothing))
            == ["Rapor 1.pdf", "Rapor 2.pdf"])
    }

    @Test func namesByDateAndCountsTheSameSecond() throws {
        let files = urls("IMG_1.jpg", "IMG_2.jpg", "IMG_3.jpg", "notes.txt")
        let date = Date(timeIntervalSince1970: 1_796_826_605) // 2026-12-09 14:30:05 UTC
        let plan = BatchRename.plan(.date, files: files, dates: [date, date, date.addingTimeInterval(60), nil],
                                    turkish: false, timeZone: utc, exists: nothing)
        // No date at all: that file keeps its name.
        #expect(names(plan) == ["2026-12-09 14.30.05.jpg", "2026-12-09 14.30.05 2.jpg", "2026-12-09 14.31.05.jpg"])
        #expect(BatchRename.exifDate("2026:12:09 14:30:05\0", timeZone: utc) == date)
        #expect(BatchRename.exifDate("not a date", timeZone: utc) == nil)
    }

    @Test func readsThePhotoDateElseTheFileDate() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("nabiz-rename-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        // A JPEG with the date a camera writes.
        let photo = dir.appendingPathComponent("photo.jpg")
        let context = try #require(CGContext(data: nil, width: 8, height: 8, bitsPerComponent: 8, bytesPerRow: 0,
                                             space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        let image = try #require(context.makeImage())
        let destination = try #require(CGImageDestinationCreateWithURL(photo as CFURL, UTType.jpeg.identifier as CFString, 1, nil))
        let exif = [kCGImagePropertyExifDateTimeOriginal: "2025:07:14 09:05:00"] as CFDictionary
        CGImageDestinationAddImage(destination, image, [kCGImagePropertyExifDictionary: exif] as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
        let taken = try #require(BatchRename.takenDate(photo, timeZone: utc))
        #expect(BatchRename.stamp(taken, timeZone: utc) == "2025-07-14 09.05.00")

        // Plain text has no date of its own: when the file was made.
        let text = dir.appendingPathComponent("notes.txt")
        try Data("hi".utf8).write(to: text)
        let created = try #require(text.resourceValues(forKeys: [.creationDateKey]).creationDate)
        let fallback = try #require(BatchRename.takenDate(text))
        #expect(abs(fallback.timeIntervalSince(created)) < 2)
    }

    @Test func replacesInTheNameOnly() {
        let plan = BatchRename.plan(.replace(find: "IMG_", with: "Tatil "), files: urls("IMG_0001.IMG_", "IMG_0002.jpg", "other.jpg"),
                                    turkish: false, exists: nothing)
        #expect(names(plan) == ["Tatil 0001.IMG_", "Tatil 0002.jpg"])
        // Replacing everything away keeps the old name.
        #expect(BatchRename.plan(.replace(find: "abc", with: ""), files: urls("abc.txt"), turkish: false, exists: nothing).isEmpty)
        // A slash can't be in a name.
        #expect(names(BatchRename.plan(.replace(find: "b", with: "/"), files: urls("a-b.txt"), turkish: false, exists: nothing)) == ["a--.txt"])
    }

    @Test func changesCaseTheTurkishWay() {
        let files = urls("istanbul ılık IŞIK.jpg")
        #expect(names(BatchRename.plan(.upper, files: files, turkish: true, exists: nothing)) == ["İSTANBUL ILIK IŞIK.jpg"])
        #expect(names(BatchRename.plan(.upper, files: files, turkish: false, exists: nothing)) == ["ISTANBUL ILIK IŞIK.jpg"])
        #expect(names(BatchRename.plan(.lower, files: urls("İZMİR ISPARTA.PNG"), turkish: true, exists: nothing)) == ["izmir ısparta.PNG"])
        #expect(names(BatchRename.plan(.lower, files: urls("IZMIR.PNG"), turkish: false, exists: nothing)) == ["izmir.PNG"])
        #expect(names(BatchRename.plan(.title, files: urls("istanbul gezisi.jpg"), turkish: true, exists: nothing)) == ["İstanbul Gezisi.jpg"])
        #expect(names(BatchRename.plan(.title, files: urls("summer TRIP.jpg"), turkish: false, exists: nothing)) == ["Summer Trip.jpg"])
        // Already in that case: nothing to do.
        #expect(BatchRename.plan(.lower, files: urls("done.jpg"), turkish: false, exists: nothing).isEmpty)
    }

    @Test func neverLandsOnAFileOutsideTheSet() {
        let plan = BatchRename.plan(.numbered(prefix: "Tatil ", digits: 1, suffix: ""), files: urls("a.jpg", "b.jpg"), turkish: false,
                                    exists: existing("a.jpg", "b.jpg", "Tatil 1.jpg", "tatil 2.JPG"))
        // "Tatil 1.jpg" is someone else's: " 2"; "Tatil 2.jpg" too (in other letters): " 2".
        #expect(names(plan) == ["Tatil 1 2.jpg", "Tatil 2 2.jpg"])
        // A file of the set that keeps its name is not landed on either.
        let kept = BatchRename.plan(.replace(find: "x", with: "a"), files: urls("a.txt", "x.txt"), turkish: false, exists: existing("a.txt", "x.txt"))
        #expect(names(kept) == ["a 2.txt"])
    }

    @Test func swapsAreAllowedInThePlan() {
        let plan = BatchRename.plan(.replace(find: "x", with: "y"), files: urls("x.txt"), turkish: false, exists: existing("x.txt", "y.txt"))
        #expect(names(plan) == ["y 2.txt"])
        // a → b while b → a: both names belong to the set, so neither gets a number.
        let swap = BatchRename.plan(.numbered(prefix: "", digits: 1, suffix: ""), files: urls("2.txt", "1.txt"), turkish: false, exists: existing("1.txt", "2.txt"))
        #expect(swap.map(\.from.lastPathComponent) == ["2.txt", "1.txt"])
        #expect(names(swap) == ["1.txt", "2.txt"])
        let rotate = BatchRename.plan(.replace(find: "1", with: "2"), files: urls("f1.txt", "f2.txt"), turkish: false, exists: existing("f1.txt", "f2.txt"))
        // A folder that says every name is taken can't hang it: that file stays as it is.
        #expect(BatchRename.plan(.lower, files: urls("A.txt"), turkish: false, exists: { _ in true }).map(\.to.lastPathComponent) == ["a.txt"])
        #expect(BatchRename.plan(.replace(find: "a", with: "b"), files: urls("a.txt"), turkish: false, exists: { _ in true }).isEmpty)
        // f2 stays, so f1 can't take its name.
        #expect(names(rotate) == ["f2 2.txt"])
    }

    // MARK: Real files

    @Test func renamesRealFilesSwapsAndUndoes() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("nabiz-rename-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        func make(_ name: String) throws -> URL {
            let url = dir.appendingPathComponent(name)
            try Data(name.utf8).write(to: url)
            return url
        }
        func content(_ name: String) throws -> String {
            String(decoding: try Data(contentsOf: dir.appendingPathComponent(name)), as: UTF8.self)
        }
        func listing() throws -> [String] {
            try FileManager.default.contentsOfDirectory(atPath: dir.path).filter { !$0.hasPrefix(".") }.sorted()
        }
        let a = try make("a.txt"), b = try make("b.txt"), c = try make("IMG.JPG")
        _ = try make("Tatil 3.txt") // someone else's file

        // A swap: a → b, b → a, through temporary names.
        let swap = [BatchRename.Change(from: a, to: b), BatchRename.Change(from: b, to: a)]
        try BatchRename.apply(swap)
        #expect(try content("a.txt") == "b.txt")
        #expect(try content("b.txt") == "a.txt")
        try BatchRename.undo(swap)
        #expect(try content("a.txt") == "a.txt")

        // Numbering three next to a file that isn't in the set.
        let three = [a, b, try make("c.txt")]
        let numbered = BatchRename.plan(.numbered(prefix: "Tatil ", digits: 1, suffix: ""), files: three, turkish: false)
        #expect(names(numbered) == ["Tatil 1.txt", "Tatil 2.txt", "Tatil 3 2.txt"])
        try BatchRename.apply(numbered)
        #expect(try listing() == ["IMG.JPG", "Tatil 1.txt", "Tatil 2.txt", "Tatil 3 2.txt", "Tatil 3.txt"])
        #expect(try content("Tatil 3.txt") == "Tatil 3.txt") // untouched

        // Case only: the same file, other letters.
        let lower = BatchRename.plan(.lower, files: [c], turkish: false)
        #expect(names(lower) == ["img.JPG"])
        try BatchRename.apply(lower)
        #expect(try listing().contains("img.JPG"))

        // One undo puts every name back.
        try BatchRename.undo(numbered)
        try BatchRename.undo(lower)
        #expect(try listing() == ["IMG.JPG", "Tatil 3.txt", "a.txt", "b.txt", "c.txt"])
        #expect(try content("c.txt") == "c.txt")

        // A name taken since the plan was made: nothing moves.
        let late = BatchRename.plan(.replace(find: "a", with: "z"), files: [a], turkish: false)
        _ = try make("z.txt")
        #expect(throws: BatchRename.Failure.self) { try BatchRename.apply(late) }
        #expect(try content("a.txt") == "a.txt")
    }
}
