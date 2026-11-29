// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation
import Testing
@testable import Nabiz

/// Komuta's companies: what needs you, reading older files, links and the documents folder.
@Suite("Companies")
struct CompanyTests {
    private let calendar = Calendar(identifier: .gregorian)
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func day(_ offset: Int) -> Date { calendar.date(byAdding: .day, value: offset, to: now) ?? now }

    @Test func noticesAreSoonLateAndExpiring() {
        var company = Company(name: "Acme")
        company.tasks = [
            CompanyTask(title: "tomorrow", due: day(1)),
            CompanyTask(title: "late", due: day(-2)),
            CompanyTask(title: "far", due: day(10)),
            CompanyTask(title: "no date"),
            CompanyTask(title: "done", due: day(1), done: now),
        ]
        company.expiries = ["lease.pdf": day(20), "old.pdf": day(40)]
        let notices = company.notices(now: now, calendar: calendar)
        #expect(notices.map(\.title) == ["late", "tomorrow", "lease.pdf"])
        #expect(notices.first?.late == true)
        #expect(notices.dropFirst().allSatisfy { !$0.late })
    }

    @Test func olderFilesStillOpen() throws {
        // A company saved before most fields existed: only a name and a product with only a name.
        let json = #"{"name":"Acme","products":[{"name":"App"}]}"#
        let company = try JSONDecoder().decode(Company.self, from: Data(json.utf8))
        #expect(company.name == "Acme")
        #expect(company.tasks.isEmpty && company.people.isEmpty && company.documents == nil)
        #expect(company.products.first?.name == "App")
        #expect(company.products.first?.folders.isEmpty == true)
    }

    @Test func savedAndReadBackTheSame() throws {
        var company = Company(name: "Acme")
        company.details.iban = "TR00"
        company.people = [CompanyPerson(name: "Ayşe", role: "Accountant")]
        company.products = [CompanyProduct(name: "App")]
        let copy = try JSONDecoder().decode(Company.self, from: JSONEncoder().encode(company))
        #expect(copy == company)
    }

    @Test func linksGetASchemeWhenTypedWithout() {
        #expect(CompanyLink(title: "Bank", url: "bank.example.com").address?.absoluteString == "https://bank.example.com")
        #expect(CompanyLink(title: "Mail", url: "mailto:a@b.com").address?.scheme == "mailto")
        #expect(CompanyLink(title: "Empty", url: "  ").address == nil)
    }

    @Test func meetingWordFallsBackToTheName() {
        var company = Company(name: "Acme")
        #expect(company.meetingKey == "Acme")
        company.meetingWord = "board"
        #expect(company.meetingKey == "board")
    }

    @Test func documentsListNewestFirstWithoutHiddenFiles() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("komuta-docs-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let old = folder.appendingPathComponent("old.pdf")
        let new = folder.appendingPathComponent("new.pdf")
        try Data("a".utf8).write(to: old)
        try Data("b".utf8).write(to: new)
        try Data("c".utf8).write(to: folder.appendingPathComponent(".DS_Store"))
        try FileManager.default.createDirectory(at: folder.appendingPathComponent("Invoices"), withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.modificationDate: day(-3)], ofItemAtPath: old.path)
        try FileManager.default.setAttributes([.modificationDate: day(-1)], ofItemAtPath: new.path)
        try FileManager.default.setAttributes([.modificationDate: day(-5)], ofItemAtPath: folder.appendingPathComponent("Invoices").path)
        let list = CompanyDocument.list(folder.path)
        #expect(list.map(\.name) == ["new.pdf", "old.pdf", "Invoices"])
        #expect(list.last?.isFolder == true)
    }

    @Test func komutaOpensOnceEachMorningAfterFive() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Istanbul") ?? .current
        let early = calendar.date(from: DateComponents(year: 2026, month: 11, day: 30, hour: 4, minute: 50)) ?? now
        let morning = calendar.date(from: DateComponents(year: 2026, month: 11, day: 30, hour: 8)) ?? now
        #expect(!KomutaMorning.shouldOpen(now: early, last: "", calendar: calendar))
        #expect(KomutaMorning.shouldOpen(now: morning, last: "2026-11-29", calendar: calendar))
        #expect(!KomutaMorning.shouldOpen(now: morning, last: "2026-11-30", calendar: calendar))
        #expect(KomutaMorning.day(morning, calendar: calendar) == "2026-11-30")
    }

    @Test func pagesHaveNamesForTheSnapshotTool() {
        for page in KomutaPage.fixed { #expect(KomutaPage(name: page.name) == page) }
        #expect(KomutaPage(name: "nothing") == nil)
    }
}
