// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation
import Testing
@testable import Nabiz

/// A stuck command never holds Nabız, and a saved file it can't read is kept, never saved over.
@MainActor
@Suite("Safe storage and commands", .serialized)
struct SafeStorageTests {
    init() {
        Prefs.registerDefaults()
        UserDefaults.standard.set("en", forKey: Prefs.language)
    }

    private func folder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("nabiz-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test func aHungCommandIsStoppedOnTime() {
        let start = Date()
        let result = Shell.run("/bin/sleep", ["30"], usePath: false, timeout: 1)
        #expect(!result.ok)
        #expect(Date().timeIntervalSince(start) < 5)
    }

    @Test func aCommandThatIgnoresStopIsKilled() {
        let start = Date()
        let result = Shell.run("/bin/sh", ["-c", "trap '' TERM; while :; do sleep 1; done"], usePath: false, timeout: 1)
        #expect(!result.ok)
        #expect(Date().timeIntervalSince(start) < 8)
    }

    @Test func aHelperHoldingTheOutputDoesNotHoldUs() {
        // The tool is done at once, but what it started in the background keeps the pipe open for 30 seconds.
        let start = Date()
        let result = Shell.run("/bin/sh", ["-c", "sleep 30 & echo hi"], usePath: false, timeout: 20)
        #expect(result.ok && result.output.contains("hi"))
        #expect(Date().timeIntervalSince(start) < 5)
    }

    @Test func normalOutputStillComesBackWhole() {
        let result = Shell.run("/bin/sh", ["-c", "seq 1 20000"], usePath: false, timeout: 10)
        #expect(result.ok)
        #expect(result.output.split(separator: "\n").count == 20000)
    }

    @Test func settingAsideNeverReplacesAnEarlierCopy() throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("notes.json")
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        try Data("first".utf8).write(to: file)
        let one = try #require(SafeFile.setAside(file, now: now))
        try Data("second".utf8).write(to: file)
        let two = try #require(SafeFile.setAside(file, now: now))
        #expect(one != two)
        #expect(try String(contentsOf: one, encoding: .utf8) == "first")
        #expect(try String(contentsOf: two, encoding: .utf8) == "second")
        #expect(!FileManager.default.fileExists(atPath: file.path))
        #expect(SafeFile.setAside(file) == nil)
    }

    @Test func unreadableNotesAreKeptNotSavedOver() throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("notes.json")
        try Data("{ not the notes format".utf8).write(to: file)
        UserDefaults.standard.removeObject(forKey: Prefs.noteText)
        setenv("NABIZ_NOTES_FILE", file.path, 1)
        defer { unsetenv("NABIZ_NOTES_FILE") }

        let store = NoteStore()
        #expect(store.notes.isEmpty)
        store.saveNow()
        let kept = try FileManager.default.contentsOfDirectory(atPath: dir.path).filter { $0.hasPrefix("notes.json.unreadable-") }
        #expect(kept.count == 1)
        let copy = dir.appendingPathComponent(try #require(kept.first))
        #expect(try String(contentsOf: copy, encoding: .utf8) == "{ not the notes format")
    }
}
