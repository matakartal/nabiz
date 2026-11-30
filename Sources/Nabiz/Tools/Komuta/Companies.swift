// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import Foundation
import Observation

/// A company you run: its details, people, links, decisions, work and documents, and the products under it.
struct Company: Codable, Identifiable, Hashable, Sendable {
    var id = UUID()
    var name: String
    var details = CompanyDetails()
    var links: [CompanyLink] = []
    var people: [CompanyPerson] = []
    var decisions: [CompanyDecision] = []
    var tasks: [CompanyTask] = []
    /// The Finder folder its documents live in; Komuta lists them and never moves them.
    var documents: String?
    /// When a document runs out, by its name inside `documents`.
    var expiries: [String: Date] = [:]
    /// Calendar events with this in their title are the company's meetings; its name when empty.
    var meetingWord = ""
    var products: [CompanyProduct] = []
    /// Details beyond the fixed ones (registry numbers, bank accounts, Apple and other accounts), each under its tab.
    var facts: [CompanyFact] = []
    /// An image file for its logo, shown in its page's header.
    var logo: String?
    var notes = ""

    init(name: String) { self.name = name }

    /// Every field is optional when reading, so a file saved before a field existed still opens.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        details = try c.decodeIfPresent(CompanyDetails.self, forKey: .details) ?? CompanyDetails()
        links = try c.decodeIfPresent([CompanyLink].self, forKey: .links) ?? []
        people = try c.decodeIfPresent([CompanyPerson].self, forKey: .people) ?? []
        decisions = try c.decodeIfPresent([CompanyDecision].self, forKey: .decisions) ?? []
        tasks = try c.decodeIfPresent([CompanyTask].self, forKey: .tasks) ?? []
        documents = try c.decodeIfPresent(String.self, forKey: .documents)
        expiries = try c.decodeIfPresent([String: Date].self, forKey: .expiries) ?? [:]
        meetingWord = try c.decodeIfPresent(String.self, forKey: .meetingWord) ?? ""
        products = try c.decodeIfPresent([CompanyProduct].self, forKey: .products) ?? []
        facts = try c.decodeIfPresent([CompanyFact].self, forKey: .facts) ?? []
        logo = try c.decodeIfPresent(String.self, forKey: .logo)
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
    }

    /// The facts of one kind, in groups in the order they first appear ("" first, as the kind's own card).
    func factGroups(_ kind: CompanyFact.Kind) -> [(group: String, facts: [CompanyFact])] {
        let list = facts.filter { $0.kind == kind }
        var order: [String] = []
        for fact in list where !order.contains(fact.group) { order.append(fact.group) }
        order.sort { $0.isEmpty && !$1.isEmpty }
        return order.map { group in (group, list.filter { $0.group == group }) }
    }

    var openTasks: [CompanyTask] { tasks.filter { $0.done == nil } }

    /// Open work in the order to do it: by due date, the late ones first, work without a date last (as it was added).
    var sortedOpenTasks: [CompanyTask] {
        openTasks.enumerated().sorted { a, b in
            switch (a.element.due, b.element.due) {
            case let (x?, y?): x == y ? a.offset < b.offset : x < y
            case (.some, nil): true
            case (nil, .some): false
            case (nil, nil): a.offset < b.offset
            }
        }.map(\.element)
    }

    /// Finished work, the latest first.
    var doneTasks: [CompanyTask] {
        tasks.filter { $0.done != nil }.sorted { ($0.done ?? .distantPast) > ($1.done ?? .distantPast) }
    }

    /// The values people ask for most (tax number, MERSİS, every IBAN), to copy from under the company's name. An IBAN
    /// typed in the details and again on a bank card is listed once.
    var quickCopies: [CompanyCopy] {
        var list: [CompanyCopy] = []
        let clean: (String) -> String = { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        if !clean(details.taxNumber).isEmpty {
            let office = clean(details.taxOffice)
            list.append(CompanyCopy(kind: .tax, label: L("Vergi no", "Tax number"), value: clean(details.taxNumber),
                                    note: office.isEmpty ? nil : L("\(office) Vergi Dairesi", "Tax office: \(office)")))
        }
        if !clean(details.mersis).isEmpty { list.append(CompanyCopy(kind: .registry, label: "MERSİS", value: clean(details.mersis))) }
        // The bank cards first, since they name the bank; the details' IBAN after them, unless a card already has it.
        var ibans: Set<String> = []
        for fact in facts where fact.kind == .bank && fact.label.uppercased() == "IBAN" && !clean(fact.value).isEmpty {
            guard ibans.insert(IBAN.compact(fact.value)).inserted else { continue }
            list.append(CompanyCopy(kind: .iban, label: fact.group.isEmpty ? "IBAN" : fact.group, value: IBAN.spaced(fact.value)))
        }
        if !clean(details.iban).isEmpty, ibans.insert(IBAN.compact(details.iban)).inserted {
            list.append(CompanyCopy(kind: .iban, label: "IBAN", value: IBAN.spaced(details.iban)))
        }
        return list
    }

    /// The word a calendar event's title must contain to count as this company's meeting.
    var meetingKey: String { meetingWord.trimmingCharacters(in: .whitespaces).isEmpty ? name : meetingWord }
}

/// The company's registered details, each copied with one click.
struct CompanyDetails: Codable, Hashable, Sendable {
    var legalName = ""
    var taxOffice = ""
    var taxNumber = ""
    var mersis = ""
    var address = ""
    var iban = ""

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        legalName = try c.decodeIfPresent(String.self, forKey: .legalName) ?? ""
        taxOffice = try c.decodeIfPresent(String.self, forKey: .taxOffice) ?? ""
        taxNumber = try c.decodeIfPresent(String.self, forKey: .taxNumber) ?? ""
        mersis = try c.decodeIfPresent(String.self, forKey: .mersis) ?? ""
        address = try c.decodeIfPresent(String.self, forKey: .address) ?? ""
        iban = try c.decodeIfPresent(String.self, forKey: .iban) ?? ""
    }

    /// The filled-in ones, in order: what each is called and its value.
    var filled: [(label: String, value: String)] {
        [(L("Unvan", "Legal name"), legalName), (L("Vergi dairesi", "Tax office"), taxOffice), (L("Vergi no", "Tax number"), taxNumber),
         ("MERSİS", mersis), (L("Adres", "Address"), address)]
            .filter { !$0.1.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }
}

/// A value to copy in one click from the company's header.
struct CompanyCopy: Hashable, Sendable {
    enum Kind: Sendable { case tax, registry, iban }
    let kind: Kind
    let label: String
    let value: String
    /// More about it, for the tooltip (the tax office for the tax number).
    var note: String?
}

/// One labelled value under a company tab: a registry number, a bank account's SWIFT, an Apple team ID…
struct CompanyFact: Codable, Identifiable, Hashable, Sendable {
    enum Kind: String, Codable, CaseIterable, Sendable {
        case registry, bank, account

        var title: String {
            switch self {
            case .registry: L("Künye", "Details")
            case .bank: L("Banka", "Bank")
            case .account: L("Hesaplar", "Accounts")
            }
        }
    }

    var id = UUID()
    var kind: Kind
    /// The card it sits in: the bank and currency, "Apple", "Vergi"…; empty for the tab's own card.
    var group = ""
    var label: String
    var value: String
}

struct CompanyLink: Codable, Identifiable, Hashable, Sendable {
    var id = UUID()
    var title: String
    var url: String

    /// The address as typed, with https:// added when it has no scheme ("bank.com", but not "mailto:" or "tel:").
    var address: URL? {
        let text = url.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return nil }
        let schemes: Set<String> = ["http", "https", "mailto", "tel", "file", "ftp", "sftp", "ssh", "facetime", "maps"]
        let typed = text.contains("://") || URL(string: text)?.scheme.map { schemes.contains($0.lowercased()) } == true
        return URL(string: typed ? text : "https://\(text)")
    }
}

struct CompanyPerson: Codable, Identifiable, Hashable, Sendable {
    var id = UUID()
    var name: String
    var role = ""
    var phone = ""
    var email = ""
}

struct CompanyDecision: Codable, Identifiable, Hashable, Sendable {
    var id = UUID()
    var date: Date
    var text: String
}

struct CompanyTask: Codable, Identifiable, Hashable, Sendable {
    var id = UUID()
    var title: String
    var due: Date?
    /// When it was ticked off; nil while it is still to do.
    var done: Date?
}

/// Something a company makes (an app, a site): its code folders, its address and, later, its App Store and GitHub.
struct CompanyProduct: Codable, Identifiable, Hashable, Sendable {
    var id = UUID()
    var name: String
    var folders: [String] = []
    var website = ""
    var bundleID = ""
    var repo = ""
    var notes = ""
    /// Its icon file; found in its code folders when not chosen.
    var logo: String?

    init(name: String) { self.name = name }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        folders = try c.decodeIfPresent([String].self, forKey: .folders) ?? []
        website = try c.decodeIfPresent(String.self, forKey: .website) ?? ""
        bundleID = try c.decodeIfPresent(String.self, forKey: .bundleID) ?? ""
        repo = try c.decodeIfPresent(String.self, forKey: .repo) ?? ""
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
        logo = try c.decodeIfPresent(String.self, forKey: .logo)
    }

    /// The repository as "owner/repo", whether "owner/repo", a github.com address or a clone address was typed; nil
    /// when it isn't one.
    var repoPath: String? {
        var text = repo.trimmingCharacters(in: .whitespacesAndNewlines)
        for prefix in ["https://", "http://", "git@", "www."] where text.lowercased().hasPrefix(prefix) { text.removeFirst(prefix.count) }
        for host in ["github.com/", "github.com:"] where text.lowercased().hasPrefix(host) { text.removeFirst(host.count) }
        if text.hasSuffix(".git") { text.removeLast(4) }
        let parts = text.split(separator: "/", omittingEmptySubsequences: true)
        guard parts.count >= 2, parts.prefix(2).allSatisfy({ !$0.contains(" ") }) else { return nil }
        return "\(parts[0])/\(parts[1])"
    }

    /// The repository's GitHub pages worth a click: the code, pull requests, issues, the CI runs and releases.
    var githubPages: [(page: GitHubPage, url: URL)] {
        guard let path = repoPath else { return [] }
        return GitHubPage.allCases.compactMap { page in URL(string: "https://github.com/\(path)\(page.suffix)").map { (page, $0) } }
    }
}

enum GitHubPage: CaseIterable, Sendable {
    case code, pulls, issues, actions, releases

    var suffix: String {
        switch self {
        case .code: ""
        case .pulls: "/pulls"
        case .issues: "/issues"
        case .actions: "/actions"
        case .releases: "/releases"
        }
    }

    var title: String {
        switch self {
        case .code: L("Kod", "Code")
        case .pulls: L("Pull request'ler", "Pull requests")
        case .issues: L("Sorunlar", "Issues")
        case .actions: L("Derlemeler (Actions)", "Builds (Actions)")
        case .releases: L("Sürümler", "Releases")
        }
    }

    var symbol: String {
        switch self {
        case .code: "chevron.left.forwardslash.chevron.right"
        case .pulls: "arrow.triangle.pull"
        case .issues: "exclamationmark.circle"
        case .actions: "gearshape.2"
        case .releases: "tag"
        }
    }
}

/// Finds a logo on disk: an app's 1024 icon or a file with "logo" or "icon" in its name.
enum LogoFinder {
    private static let images: Set<String> = ["png", "jpg", "jpeg", "pdf", "svg", "heic", "webp"]
    private static let skipped: Set<String> = ["node_modules", ".git", "build", ".build", "Pods", "DerivedData", "dist", ".next", "vendor", "target"]

    /// The best match under `folders`, looking at most `limit` entries in each. Blocking: run it off the main thread.
    nonisolated static func find(in folders: [String], limit: Int = 6000) -> String? {
        var best: (score: Int, path: String)?
        for folder in folders {
            guard let walker = FileManager.default.enumerator(at: URL(fileURLWithPath: folder), includingPropertiesForKeys: [.isDirectoryKey],
                                                              options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { continue }
            var seen = 0
            for case let url as URL in walker {
                seen += 1
                if seen > limit { break }
                if skipped.contains(url.lastPathComponent) { walker.skipDescendants(); continue }
                if walker.level > 6 { walker.skipDescendants(); continue }
                guard images.contains(url.pathExtension.lowercased()) else { continue }
                let score = Self.score(url)
                if score > 0, score > (best?.score ?? 0) { best = (score, url.path) }
            }
        }
        return best?.path
    }

    nonisolated private static func score(_ url: URL) -> Int {
        let name = url.deletingPathExtension().lastPathComponent.lowercased()
        let path = url.path.lowercased()
        var score = 0
        if name.hasPrefix("appicon") { score = 50 } else if name.hasPrefix("apple-touch-icon") { score = 45 } else if name.contains("logo") { score = 40 } else if name == "icon" || name.hasPrefix("icon-") || name.hasPrefix("icon_") { score = 30 } else { return 0 }
        if name.contains("1024") { score += 15 }
        if path.contains(".appiconset") { score += 10 }
        if name.contains("512") { score += 8 }
        if name.contains("dark") || name.contains("white") || name.contains("mono") || name.contains("tinted") { score -= 12 }
        if url.pathExtension.lowercased() == "png" { score += 3 }
        if path.contains("/test") || path.contains("fixture") { score -= 25 }
        // Someone else's logo: a payment provider, a wallet pass, a mail template, a partner.
        if ["wallet", "mail", "payment", "partner", "sponsor", "provider", "brands", "third"].contains(where: { path.contains($0) }) { score -= 30 }
        if path.hasSuffix("/app/icon.png") || path.contains("/public/") { score += 5 }
        return score
    }
}

/// Something about a company that needs you soon: work due (or late) and documents running out.
struct CompanyNotice: Identifiable, Hashable, Sendable {
    let id: String
    let company: UUID
    let title: String
    let due: Date
    let late: Bool
}

extension Company {
    /// Open work due within `days` days or already late, and documents running out within 30 days, soonest first.
    func notices(now: Date = Date(), days: Int = 3, calendar: Calendar = .current) -> [CompanyNotice] {
        let today = calendar.startOfDay(for: now)
        let workLimit = calendar.date(byAdding: .day, value: days, to: today) ?? today
        let documentLimit = calendar.date(byAdding: .day, value: 30, to: today) ?? today
        var list: [CompanyNotice] = []
        for task in tasks where task.done == nil {
            guard let due = task.due, calendar.startOfDay(for: due) <= workLimit else { continue }
            list.append(CompanyNotice(id: "t:\(task.id)", company: id, title: task.title, due: due, late: calendar.startOfDay(for: due) < today))
        }
        for (file, date) in expiries where calendar.startOfDay(for: date) <= documentLimit {
            list.append(CompanyNotice(id: "d:\(file)", company: id, title: file, due: date, late: calendar.startOfDay(for: date) < today))
        }
        return list.sorted { $0.due < $1.due }
    }
}

enum CompanyDates {
    /// "today", "tomorrow", "in 3 days", "2 days late", or the date when it's further off.
    static func text(_ date: Date, now: Date = Date(), calendar: Calendar = .current) -> String {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)).day ?? 0
        switch days {
        case 0: return L("bugün", "today")
        case 1: return L("yarın", "tomorrow")
        case -1: return L("dün", "yesterday")
        case 2...14: return L("\(days) gün kaldı", "in \(days) days")
        case ..<(-1): return L("\(-days) gün geçti", "\(-days) days late")
        default: return date.formatted(.dateTime.day().month(.abbreviated).locale(Format.locale))
        }
    }
}

/// A file or folder in a company's documents folder.
struct CompanyDocument: Identifiable, Hashable, Sendable {
    let name: String
    let path: String
    let isFolder: Bool
    let modified: Date?
    var id: String { path }

    /// The top of `folder`, newest first, hidden files left out. Blocking: run it off the main thread.
    nonisolated static func list(_ folder: String, limit: Int = 40) -> [CompanyDocument] {
        let url = URL(fileURLWithPath: folder)
        let keys: [URLResourceKey] = [.isDirectoryKey, .contentModificationDateKey, .isPackageKey]
        guard let items = try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]) else {
            return []
        }
        let documents = items.map { item -> CompanyDocument in
            let values = try? item.resourceValues(forKeys: Set(keys))
            let folder = (values?.isDirectory ?? false) && !(values?.isPackage ?? false)
            return CompanyDocument(name: item.lastPathComponent, path: item.path, isFolder: folder, modified: values?.contentModificationDate)
        }
        return Array(documents.sorted { ($0.modified ?? .distantPast) > ($1.modified ?? .distantPast) }.prefix(limit))
    }
}

/// Your companies, kept encrypted on disk with the clipboard history's Keychain key (they hold tax numbers and IBANs).
@MainActor
@Observable
final class CompanyStore {
    static let shared = CompanyStore()
    private(set) var companies: [Company] = []
    @ObservationIgnored private var loaded = false
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    /// Off for tests, which shouldn't touch your saved companies.
    static var persists = true

    private static var file: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Nabiz").appendingPathComponent("komuta-companies.sealed")
    }

    private struct Saved: Codable {
        var version = 1
        var companies: [Company]
    }

    /// Whether anything opened the companies this run (so quitting doesn't read the Keychain just to save nothing).
    private(set) static var started = false

    init() {
        Self.started = true
        load()
        fillLogos()
    }

    /// Products with code folders but no logo get their app icon, found once each run off the main thread.
    private func fillLogos() {
        guard Self.persists else { return }
        let missing = companies.flatMap { company in
            company.products.filter { $0.logo == nil && !$0.folders.isEmpty }.map { (company: company.id, product: $0.id, folders: $0.folders) }
        }
        guard !missing.isEmpty else { return }
        Task { [weak self] in
            for item in missing {
                let folders = item.folders
                guard let found = await Task.detached(priority: .utility, operation: { LogoFinder.find(in: folders) }).value else { continue }
                self?.changeProduct(item.product, in: item.company) { if $0.logo == nil { $0.logo = found } }
            }
        }
    }

    /// Reads the saved companies. With no Keychain key yet, nothing is read and nothing will be written over the file.
    private func load() {
        guard Self.persists else { loaded = true; return }
        guard let sealed = try? Data(contentsOf: Self.file) else { loaded = true; return }
        guard ClipVault.key != nil else {
            Log.storage.error("companies: the Keychain key couldn't be read; not saving until it can")
            return
        }
        if let data = ClipVault.open(sealed), let saved = try? JSONDecoder().decode(Saved.self, from: data) {
            companies = saved.companies
            loaded = true
            return
        }
        // Couldn't open it (another key, damaged, a newer version): keep it aside so a save never replaces it.
        if let copy = SafeFile.setAside(Self.file) {
            SafeFile.tellKeptAside(L("Şirketler", "Companies"), at: copy)
            loaded = true
        }
    }

    func company(_ id: UUID) -> Company? { companies.first { $0.id == id } }

    func product(_ id: UUID, in company: UUID) -> CompanyProduct? { self.company(company)?.products.first { $0.id == id } }

    @discardableResult
    func add(_ name: String) -> Company {
        let company = Company(name: name.trimmingCharacters(in: .whitespaces))
        companies.append(company)
        scheduleSave()
        return company
    }

    /// Changes one company in place and saves.
    func change(_ id: UUID, _ edit: (inout Company) -> Void) {
        guard let index = companies.firstIndex(where: { $0.id == id }) else { return }
        edit(&companies[index])
        scheduleSave()
    }

    func remove(_ id: UUID) {
        companies.removeAll { $0.id == id }
        scheduleSave()
    }

    @discardableResult
    func addProduct(_ name: String, to company: UUID) -> CompanyProduct {
        let product = CompanyProduct(name: name.trimmingCharacters(in: .whitespaces))
        change(company) { $0.products.append(product) }
        return product
    }

    func changeProduct(_ id: UUID, in company: UUID, _ edit: (inout CompanyProduct) -> Void) {
        change(company) { company in
            guard let index = company.products.firstIndex(where: { $0.id == id }) else { return }
            edit(&company.products[index])
        }
    }

    /// Made-up companies for screenshots (`--demo-companies`); never saved.
    func showDemo(now: Date = Date()) {
        Self.persists = false
        let day: (Int) -> Date = { Calendar.current.date(byAdding: .day, value: $0, to: now) ?? now }
        var acme = Company(name: L("Acme Yazılım", "Acme Software"))
        acme.details.legalName = L("Acme Yazılım ve Danışmanlık Ltd. Şti.", "Acme Software Ltd.")
        acme.details.taxOffice = L("Kadıköy", "Central")
        acme.details.taxNumber = "1234567890"
        acme.details.mersis = "0123456789000015"
        acme.details.address = L("Moda Cad. 1, Kadıköy, İstanbul", "1 Main Street, Springfield")
        acme.details.iban = "TR63 0004 6000 0000 0000 0000 01"
        acme.facts = [CompanyFact(kind: .bank, group: "Akbank · TRY", label: "IBAN", value: "TR63 0004 6000 0000 0000 0000 01"),
                      CompanyFact(kind: .bank, group: "Akbank · TRY", label: "SWIFT/BIC", value: "AKBKTRIS"),
                      CompanyFact(kind: .bank, group: "Wio · AED", label: "IBAN", value: "AE07 0331 2345 6789 0123 456"),
                      CompanyFact(kind: .account, group: "Apple Developer", label: "Team ID", value: "AB12CD34EF"),
                      CompanyFact(kind: .account, group: "D-U-N-S", label: L("Numara", "Number"), value: "123456789"),
                      CompanyFact(kind: .registry, label: L("Ticaret sicil no", "Trade registry no"), value: "123456-5")]
        acme.tasks = [CompanyTask(title: L("KDV beyannamesi", "VAT return"), due: day(1)),
                      CompanyTask(title: L("Muhtasar beyanname", "Payroll tax return"), due: day(-2)),
                      CompanyTask(title: L("Mağaza görsellerini yenile", "Refresh the store pictures"), due: day(5)),
                      CompanyTask(title: L("Sözleşmeyi imzala", "Sign the contract")),
                      CompanyTask(title: L("Faturaları muhasebeye gönder", "Send the invoices to the accountant"), done: day(-1))]
        acme.decisions = [CompanyDecision(date: day(-8), text: L("Yeni ürüne reklam bütçesi açıldı", "An ad budget for the new product")),
                          CompanyDecision(date: day(-20), text: L("Destek e-postası tek adreste toplanacak", "Support mail goes to one address"))]
        acme.people = [CompanyPerson(name: "Ayşe K.", role: L("Mali müşavir", "Accountant"), phone: "+90 555 000 00 00"),
                       CompanyPerson(name: "Mehmet T.", role: L("Avukat", "Lawyer"), email: "avukat@example.com")]
        acme.links = [CompanyLink(title: L("Banka", "Bank"), url: "bank.example.com"),
                      CompanyLink(title: "App Store Connect", url: "appstoreconnect.apple.com")]
        acme.expiries = [L("Kira sözleşmesi.pdf", "Lease.pdf"): day(20)]
        var notes = CompanyProduct(name: "Acme Notes")
        notes.website = "acme.example.com"
        notes.repo = "acme/notes"
        notes.bundleID = "com.example.notes"
        var web = CompanyProduct(name: "Acme Web")
        web.website = "acme.example.org"
        acme.products = [notes, web]
        var studio = Company(name: "Studio")
        studio.details.legalName = "Studio Tasarım A.Ş."
        studio.details.taxNumber = "9876543210"
        studio.products = [CompanyProduct(name: L("Tanıtım sitesi", "Landing site"))]
        studio.tasks = [CompanyTask(title: L("Alan adını yenile", "Renew the domain"), due: day(12))]
        studio.people = [CompanyPerson(name: "Zeynep A.", role: L("Ortak", "Partner"), email: "zeynep@example.com")]
        companies = [acme, studio]
    }

    /// What needs you across every company, soonest first.
    var notices: [CompanyNotice] { companies.flatMap { $0.notices() }.sorted { $0.due < $1.due } }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            self?.save()
        }
    }

    /// Writes now and waits (on quit), so the last change isn't lost.
    func saveNow() {
        saveTask?.cancel()
        save(waiting: true)
    }

    /// One write at a time and in order, so an older copy never lands after a newer one.
    nonisolated private static let writes = DispatchQueue(label: "nabiz.companies.save", qos: .utility)

    private func save(waiting: Bool = false) {
        // Never before the saved file was read, or it would be replaced.
        guard Self.persists, loaded, ClipVault.key != nil else { return }
        let file = Self.file
        guard let data = try? JSONEncoder().encode(Saved(companies: companies)), let sealed = ClipVault.seal(data) else { return }
        let job: @Sendable () -> Void = {
            try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            do {
                try sealed.write(to: file, options: [.atomic, .completeFileProtection])
            } catch {
                Log.storage.error("companies couldn't be saved: \(error.localizedDescription, privacy: .public)")
            }
        }
        if waiting { Self.writes.sync(execute: job) } else { Self.writes.async(execute: job) }
    }
}
