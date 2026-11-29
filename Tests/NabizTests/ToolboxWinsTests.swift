// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import Foundation
import Testing
@testable import Nabiz

/// Removing apps with their leftovers, converting files and reading reminders.
@MainActor
@Suite("Uninstall, convert, reminders")
struct ToolboxWinsTests {
    init() {
        Prefs.registerDefaults()
        UserDefaults.standard.set("en", forKey: Prefs.language)
    }

    private func temporaryFolder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("nabiz-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    // MARK: Uninstall

    @Test func refusesAppsItShouldNotTouch() {
        let home = "/Users/me"
        let ok = { (path: String, id: String?) in
            AppUninstaller.blockReason(path: path, bundleID: id, home: home, ownID: "app.nabiz.menubar", writable: true)
        }
        #expect(ok("/Applications/Foo.app", "com.foo.app") == nil)
        #expect(ok("/Users/me/Applications/Foo.app", "com.foo.app") == nil)
        #expect(ok("/Applications/Safari.app", "com.apple.Safari") != nil)
        #expect(ok("/System/Applications/Notes.app", "com.foo.notes") != nil)
        #expect(ok("/Applications/Nabiz.app", "app.nabiz.menubar") != nil)
        #expect(ok("/Users/me/Downloads/Foo.app", "com.foo.app") != nil)
        #expect(ok("/Applications/Foo.app", nil) != nil)
        #expect(AppUninstaller.blockReason(path: "/Applications/Foo.app", bundleID: "com.foo.app", home: home,
                                           ownID: nil, writable: false) != nil)
    }

    @Test func leftoverNamesBelongOnlyToTheirApp() {
        let others: Set<String> = ["com.foo.app.pro", "com.bar"]
        #expect(AppUninstaller.belongs("com.foo.app", to: "com.foo.app", others: others))
        #expect(AppUninstaller.belongs("com.foo.app.plist", to: "com.foo.app", others: others))
        #expect(AppUninstaller.belongs("com.Foo.App.savedState", to: "com.foo.app", others: others))
        #expect(AppUninstaller.belongs("com.foo.app.helper", to: "com.foo.app", others: others))
        // Another installed app's files stay, and a name that only starts the same way isn't a match.
        #expect(!AppUninstaller.belongs("com.foo.app.pro.plist", to: "com.foo.app", others: others))
        #expect(!AppUninstaller.belongs("com.foo.application", to: "com.foo.app", others: others))
        #expect(!AppUninstaller.belongs("com.bar.plist", to: "com.foo.app", others: others))
    }

    @Test func findsLeftoversInLibrary() throws {
        let library = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: library) }
        let manager = FileManager.default
        for folder in ["Application Support/com.foo.app", "Application Support/Foobar", "Caches/com.foo.app",
                       "Containers/com.foo.app", "Saved Application State/com.foo.app.savedState",
                       "Caches/com.other", "Group Containers/group.com.foo.app"] {
            try manager.createDirectory(at: library.appendingPathComponent(folder), withIntermediateDirectories: true)
        }
        try manager.createDirectory(at: library.appendingPathComponent("Preferences"), withIntermediateDirectories: true)
        for file in ["Preferences/com.foo.app.plist", "Preferences/com.foo.app.pro.plist", "Preferences/com.other.plist"] {
            try Data().write(to: library.appendingPathComponent(file))
        }
        let found = AppUninstaller.leftovers(bundleID: "com.foo.app", name: "Foobar", library: library, others: ["com.foo.app.pro"])
            .map { $0.path.replacingOccurrences(of: library.path + "/", with: "") }
        #expect(Set(found) == ["Application Support/com.foo.app", "Application Support/Foobar", "Caches/com.foo.app",
                               "Containers/com.foo.app", "Saved Application State/com.foo.app.savedState",
                               "Preferences/com.foo.app.plist"])
    }

    @Test func shortNamesArentTrusted() throws {
        let library = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: library) }
        try FileManager.default.createDirectory(at: library.appendingPathComponent("Application Support/Mail"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: library.appendingPathComponent("Application Support/Tor"), withIntermediateDirectories: true)
        #expect(AppUninstaller.leftovers(bundleID: "org.tor", name: "Tor", library: library, others: []).isEmpty)
    }

    // MARK: Convert

    @Test func offersWhatFitsTheFiles() {
        let png = URL(fileURLWithPath: "/tmp/a.png"), jpg = URL(fileURLWithPath: "/tmp/b.JPG")
        let pdf = URL(fileURLWithPath: "/tmp/c.pdf"), pdf2 = URL(fileURLWithPath: "/tmp/d.pdf"), text = URL(fileURLWithPath: "/tmp/e.txt")
        #expect(FileConvert.operations(for: [png]) == [.jpeg, .half, .imagesToPDF])
        #expect(FileConvert.operations(for: [jpg]) == [.png, .half, .imagesToPDF])
        #expect(FileConvert.operations(for: [png, jpg]) == [.jpeg, .png, .half, .imagesToPDF])
        #expect(FileConvert.operations(for: [pdf]).isEmpty)
        #expect(FileConvert.operations(for: [pdf, pdf2]) == [.mergePDFs])
        #expect(FileConvert.operations(for: [pdf, png]).isEmpty)
        #expect(FileConvert.operations(for: [text]).isEmpty)
        #expect(FileConvert.operations(for: []).isEmpty)
    }

    @Test func neverWritesOverAFile() {
        let folder = URL(fileURLWithPath: "/tmp/x")
        let taken: Set<String> = ["/tmp/x/photo.jpg", "/tmp/x/photo 2.jpg"]
        #expect(FileConvert.freeURL(in: folder, name: "photo", ext: "jpg") { taken.contains($0) }.path == "/tmp/x/photo 3.jpg")
        #expect(FileConvert.freeURL(in: folder, name: "other", ext: "jpg") { taken.contains($0) }.path == "/tmp/x/other.jpg")
    }

    @Test func convertsAndShrinksPictures() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let source = folder.appendingPathComponent("pic.png")
        let rep = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 200, pixelsHigh: 100, bitsPerSample: 8,
                                                samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                                bytesPerRow: 0, bitsPerPixel: 0))
        try #require(rep.representation(using: .png, properties: [:])).write(to: source)

        let jpeg = try #require(FileConvert.run(.jpeg, on: [source]).first)
        #expect(jpeg.lastPathComponent == "pic.jpg")
        #expect(FileManager.default.fileExists(atPath: source.path))

        let half = try #require(FileConvert.run(.half, on: [source]).first)
        #expect(half.pathExtension == "png")
        let image = try #require(NSImageRep(contentsOf: half))
        #expect(image.pixelsWide == 100 && image.pixelsHigh == 50)

        let pdf = try #require(FileConvert.run(.imagesToPDF, on: [source, jpeg]).first)
        #expect(pdf.pathExtension == "pdf")
        let merged = try #require(FileConvert.run(.mergePDFs, on: [pdf, pdf]).first)
        #expect(merged != pdf)
    }

    // MARK: Reminders

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Istanbul") ?? .current
        return calendar
    }

    /// Friday 2026-11-27, 14:00.
    private var now: Date { calendar.date(from: DateComponents(year: 2026, month: 11, day: 27, hour: 14)) ?? Date() }

    private func parts(_ date: Date?) -> [Int] {
        guard let date else { return [] }
        let c = calendar.dateComponents([.day, .hour, .minute], from: date)
        return [c.day ?? 0, c.hour ?? 0, c.minute ?? 0]
    }

    @Test func readsTheLauncherPrefix() {
        #expect(ReminderText.body("hatırlat süt al") == "süt al")
        #expect(ReminderText.body("Remind me call mum") == "call mum")
        #expect(ReminderText.body("remind ") == nil)
        #expect(ReminderText.body("reminders") == nil)
    }

    @Test func readsTurkishDaysAndTimes() {
        let tomorrow = ReminderText.parse("yarın 10'da süt al", now: now, calendar: calendar)
        #expect(tomorrow.title == "süt al")
        #expect(tomorrow.hasTime)
        #expect(parts(tomorrow.due) == [28, 10, 0])

        let later = ReminderText.parse("30 dk sonra fırını kapat", now: now, calendar: calendar)
        #expect(later.title == "fırını kapat")
        #expect(parts(later.due) == [27, 14, 30])

        let friday = ReminderText.parse("cuma saat 9 rapor", now: now, calendar: calendar)
        #expect(friday.title == "rapor")
        #expect(parts(friday.due) == [4, 9, 0])

        let plain = ReminderText.parse("3 elma al", now: now, calendar: calendar)
        #expect(plain.title == "3 elma al")
        #expect(plain.due == nil)
    }

    @Test func readsEnglishDaysAndTimes() {
        let clock = ReminderText.parse("tomorrow 9:30 call Ali", now: now, calendar: calendar)
        #expect(clock.title == "call Ali")
        #expect(parts(clock.due) == [28, 9, 30])

        let pm = ReminderText.parse("pay rent at 7pm", now: now, calendar: calendar)
        #expect(pm.title == "pay rent")
        #expect(parts(pm.due) == [27, 19, 0])

        let past = ReminderText.parse("water plants at 9", now: now, calendar: calendar)
        #expect(parts(past.due) == [28, 9, 0])

        let relative = ReminderText.parse("stretch in 2 hours", now: now, calendar: calendar)
        #expect(relative.title == "stretch")
        #expect(parts(relative.due) == [27, 16, 0])

        let dayOnly = ReminderText.parse("on monday renew passport", now: now, calendar: calendar)
        #expect(dayOnly.title == "renew passport")
        #expect(!dayOnly.hasTime)
        #expect(parts(dayOnly.due).first == 30)
    }
}
