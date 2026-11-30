// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import SwiftUI

// MARK: - All companies

/// "Companies" in the sidebar while there are none: what goes here and the way to add the first.
struct KomutaCompaniesPage: View {
    let state: KomutaState
    private let store = CompanyStore.shared

    var body: some View {
        KomutaScroll {
            ShellPageHeader(symbol: KomutaPage.companies.symbol, title: KomutaPage.companies.title, subtitle: KomutaPage.companies.subtitle)
            if store.companies.isEmpty {
                KomutaEmpty(symbol: "building.2", title: L("Henüz şirket yok", "No companies yet"),
                            text: L("Şirketini ekle: künyesi, kişileri, toplantı ve kararları, yapılacakları ve belgeleri burada; ürünleri altında.",
                                    "Add your company: its details, people, meetings and decisions, work and documents here, with its products under it."),
                            button: L("Şirket ekle…", "Add a company…")) { state.editing = .newCompany }
            } else {
                KomutaMasonry(items: store.companies.map(\.id), most: 3) { id in
                    if let company = store.company(id) { KomutaCompanySummary(company: company, state: state) }
                }
            }
        }
    }
}

/// A company in a few lines: what needs you, its products and its open work. A click opens its page.
struct KomutaCompanySummary: View {
    let company: Company
    let state: KomutaState

    var body: some View {
        let notices = company.notices()
        KomutaCard(company.name, summary: notices.isEmpty ? nil : "\(notices.count)", summaryColor: Theme.warning.mark) {
            ForEach(notices.prefix(3)) { notice in
                PanelRow(icon: .dot(Theme.warning.fill), title: notice.title, action: { state.go(.company(company.id)) }) { _ in
                    Value(CompanyDates.text(notice.due), color: Theme.warning.mark)
                }
            }
            ForEach(company.products) { product in
                PanelRow(icon: .symbol("app"), title: product.name, action: { state.go(.product(company.id, product.id)) }) { _ in EmptyView() }
            }
            PanelRow(icon: .symbol("building.2"), title: L("Şirket sayfası", "Company page"), titleColor: Theme.textMuted,
                     action: { state.go(.company(company.id)) }) { _ in
                Value(L("\(company.openTasks.count) iş", "\(company.openTasks.count) to do"))
            }
        }
    }
}

// MARK: - A company

struct KomutaCompanyPage: View {
    let id: UUID
    let state: KomutaState
    private let store = CompanyStore.shared
    @State private var documents: [CompanyDocument] = []
    @State private var tab: Tab = .overview
    @State private var fact: FactEdit?
    @State private var group: GroupEdit?

    private enum Card: Hashable { case work, products, meetings, links }

    /// The company page's tabs: the day-to-day first, then each kind of record on its own.
    enum Tab: String, CaseIterable, Identifiable {
        case overview, registry, bank, accounts, documents, people, notes
        var id: String { rawValue }

        var title: String {
            switch self {
            case .overview: L("Genel", "Overview")
            case .registry: L("Künye", "Details")
            case .bank: L("Banka", "Bank")
            case .accounts: L("Hesaplar", "Accounts")
            case .documents: L("Belgeler", "Documents")
            case .people: L("Kişiler", "People")
            case .notes: L("Notlar", "Notes")
            }
        }
    }

    /// A whole card of facts (a bank account, an Apple account…) being added or changed at once.
    struct GroupEdit: Identifiable {
        let id = UUID()
        var kind: CompanyFact.Kind
        /// The card's current name; nil for a new one.
        var group: String?
    }

    /// A fact being added (no id yet) or changed, for the sheet.
    struct FactEdit: Identifiable {
        var fact: CompanyFact
        var isNew: Bool
        var id: UUID { fact.id }
    }

    var body: some View {
        if let company = store.company(id) {
            KomutaScroll {
                HStack(alignment: .center, spacing: Theme.Spacing.m) {
                    KomutaLogoHeader(symbol: "building.2", logo: company.logo, title: company.name, subtitle: subtitle(company))
                    Menu {
                        Button(L("Logo seç…", "Choose a logo…")) { if let path = KomutaLogoCache.pick() { store.change(id) { $0.logo = path } } }
                        Button(L("Logoyu otomatik bul", "Find the logo")) { KomutaLogoCache.findForCompany(id) }
                        if company.logo != nil { Button(L("Logoyu kaldır", "Remove the logo")) { store.change(id) { $0.logo = nil } } }
                    } label: { Text(L("Logo", "Logo")) }
                    .fixedSize()
                    Button(L("Düzenle…", "Edit…")) { state.editing = .company(id) }
                }
                Picker(L("Bölüm", "Section"), selection: $tab) {
                    ForEach(Tab.allCases) { Text(verbatim: $0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                switch tab {
                case .overview: overview(company)
                case .registry: registryTab(company)
                case .bank: factsTab(company, kind: .bank, empty: L("Banka hesabı ekle…", "Add a bank account…"),
                                     groupPrompt: L("Banka ve para birimi (Akbank · TRY)", "Bank and currency"))
                case .accounts: factsTab(company, kind: .account, empty: L("Hesap bilgisi ekle…", "Add an account detail…"),
                                         groupPrompt: L("Apple, Paddle, D-U-N-S…", "Apple, Paddle, D-U-N-S…"))
                case .documents: documentsCard(company, limit: 60)
                case .people: peopleCard(company)
                case .notes: KomutaNotesCard(text: company.notes) { text in store.change(id) { $0.notes = text } }
                }
            }
            .sheet(item: $fact) { edit in CompanyFactSheet(company: id, edit: edit) }
            .sheet(item: $group) { edit in CompanyFactGroupSheet(company: id, edit: edit) }
            .task(id: company.documents) { await loadDocuments(company.documents) }
        } else {
            KomutaEmpty(symbol: "building.2", title: L("Bu şirket artık yok", "This company is gone"), text: "")
        }
    }

    private func overview(_ company: Company) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.l) {
            KomutaTiles {
                StatTile(label: L("Ürünler", "Products"), value: "\(company.products.count)",
                         detail: company.products.map(\.name).joined(separator: " · ")) { state.editing = .newProduct(id) }
                let next = company.openTasks.compactMap(\.due).min()
                StatTile(label: L("Yapılacak", "To do"), value: "\(company.openTasks.count)",
                         detail: next.map { L("ilki \(CompanyDates.text($0))", "next \(CompanyDates.text($0))") } ?? "") {}
                let expiring = company.notices().filter { $0.id.hasPrefix("d:") }.count
                StatTile(label: L("Belgeler", "Documents"), value: company.documents == nil ? "—" : "\(documents.count)",
                         detail: expiring > 0 ? L("\(expiring) tanesinin süresi doluyor", "\(expiring) running out")
                            : company.documents == nil ? L("klasör seçilmedi", "no folder yet") : "",
                         valueColor: expiring > 0 ? Theme.warning.mark : Theme.text) { tab = .documents }
                let meeting = meetings(company).first
                StatTile(label: L("Toplantı", "Meeting"), value: meeting.map { CompanyDates.text($0.start) } ?? "—",
                         detail: meeting?.title ?? L("yaklaşan yok", "none coming")) {}
            }
            KomutaMasonry(items: [Card.work, .meetings, .products, .links], most: 2) { card in
                switch card {
                case .work: workCard(company)
                case .products: productsCard(company)
                case .meetings: meetingsCard(company)
                case .links: linksCard(company)
                }
            }
        }
    }

    // MARK: Record tabs

    /// The registered details: the fixed fields first, then any more (sicil, D-U-N-S, ETBİS, licence…), and other groups.
    private func registryTab(_ company: Company) -> some View {
        let groups = company.factGroups(.registry)
        let own = groups.first { $0.group.isEmpty }?.facts ?? []
        let rest = groups.filter { !$0.group.isEmpty }
        return VStack(alignment: .leading, spacing: Theme.Spacing.l) {
            KomutaCard(L("Resmî bilgiler", "Registered details")) {
                ForEach(company.details.filled, id: \.label) { item in
                    valueRow(item.label, item.value, edit: { state.editing = .company(id) })
                }
                ForEach(own) { fact in factRow(fact) }
                addFactRow(L("Bilgi ekle…", "Add a detail…"), kind: .registry, group: "")
            }
            ForEach(rest, id: \.group) { item in
                KomutaCard(item.group) {
                    ForEach(item.facts) { fact in factRow(fact) }
                    PanelRow(icon: .symbol("pencil"), title: L("Kartı düzenle…", "Edit this card…"), titleColor: Theme.textMuted,
                             action: { group = GroupEdit(kind: .registry, group: item.group) }) { _ in EmptyView() }
                }
            }
            addGroupButton(L("Yeni kart", "New card"), kind: .registry)
        }
        .frame(maxWidth: Theme.komutaColumn * 2, alignment: .leading)
    }

    /// Bank accounts or other accounts: one card per group (a bank, Apple…), each value copied with one click.
    private func factsTab(_ company: Company, kind: CompanyFact.Kind, empty: String, groupPrompt: String) -> some View {
        let groups = company.factGroups(kind)
        let iban = kind == .bank ? company.details.iban.trimmingCharacters(in: .whitespacesAndNewlines) : ""
        let shown = !iban.isEmpty && !company.facts.contains { $0.kind == .bank && $0.value == iban }
        return VStack(alignment: .leading, spacing: Theme.Spacing.l) {
            if groups.isEmpty && !shown {
                KomutaEmpty(symbol: kind == .bank ? "building.columns" : "person.badge.key", title: kind.title,
                            text: groupPrompt, button: empty) { group = GroupEdit(kind: kind) }
            } else {
                if shown {
                    KomutaCard(L("Ana hesap", "Main account")) {
                        valueRow("IBAN", iban, edit: { state.editing = .company(id) })
                    }
                }
                KomutaMasonry(items: groups.map(\.group), most: 2) { name in
                    let facts = groups.first { $0.group == name }?.facts ?? []
                    KomutaCard(name.isEmpty ? kind.title : name) {
                        ForEach(facts) { fact in factRow(fact) }
                        PanelRow(icon: .symbol("pencil"), title: L("Kartı düzenle…", "Edit this card…"), titleColor: Theme.textMuted,
                                 action: { group = GroupEdit(kind: kind, group: name) }) { _ in EmptyView() }
                    }
                }
                addGroupButton(kind == .bank ? L("Banka hesabı ekle", "Add a bank account") : L("Hesap ekle", "Add an account"), kind: kind)
            }
        }
    }

    private func valueRow(_ label: String, _ value: String, edit: @escaping () -> Void) -> some View {
        PanelRow(icon: .none, title: label, hoverable: true, action: { KomutaFolders.copy(value) }) { hovering in
            if hovering {
                HStack(spacing: Theme.Spacing.m) {
                    InlineButton(L("Kopyala", "Copy")) { KomutaFolders.copy(value) }
                    InlineButton(L("Düzenle", "Edit"), action: edit)
                }
            } else {
                Value(value.replacingOccurrences(of: "\n", with: " "))
            }
        }
        .help(value)
    }

    private func factRow(_ item: CompanyFact) -> some View {
        valueRow(item.label, item.value) { fact = FactEdit(fact: item, isNew: false) }
    }

    private func addFactRow(_ title: String, kind: CompanyFact.Kind, group: String) -> some View {
        PanelRow(icon: .symbol("plus.circle"), title: title, titleColor: Theme.textMuted,
                 action: { fact = FactEdit(fact: CompanyFact(kind: kind, group: group, label: "", value: ""), isNew: true) }) { _ in EmptyView() }
    }

    private func addGroupButton(_ title: String, kind: CompanyFact.Kind) -> some View {
        Button { group = GroupEdit(kind: kind) } label: { Label(title, systemImage: "plus") }
            .controlSize(.regular)
    }

    private func subtitle(_ company: Company) -> String {
        let legal = company.details.legalName
        let products = L("\(company.products.count) ürün", "\(company.products.count) \(company.products.count == 1 ? "product" : "products")")
        return legal.isEmpty ? products : "\(legal) · \(products)"
    }

    private func loadDocuments(_ folder: String?) async {
        guard let folder else { documents = []; return }
        documents = await Task.detached(priority: .utility) { CompanyDocument.list(folder) }.value
    }

    // MARK: Cards

    private func workCard(_ company: Company) -> some View {
        let open = company.openTasks.sorted { ($0.due ?? .distantFuture) < ($1.due ?? .distantFuture) }
        let done = company.tasks.filter { $0.done != nil }.count
        return KomutaCard(L("Yapılacaklar", "To do"), summary: done > 0 ? L("\(done) bitti", "\(done) done") : nil) {
            ForEach(open) { task in
                PanelRow(icon: .symbol("circle"), title: task.title, hoverable: true) { hovering in
                    if hovering {
                        HStack(spacing: Theme.Spacing.m) {
                            InlineButton(L("Bitti", "Done")) { store.change(id) { setDone(&$0, task.id) } }
                            InlineButton(L("Tarih…", "Date…")) { state.editing = .task(id, task.id) }
                            InlineButton(L("Sil", "Delete"), role: .destructive) { store.change(id) { $0.tasks.removeAll { $0.id == task.id } } }
                        }
                    } else if let due = task.due {
                        Value(CompanyDates.text(due), color: soon(due) ? Theme.warning.mark : Theme.textMuted)
                    }
                }
            }
            KomutaAddRow(placeholder: L("Yapılacak ekle…", "Add something to do…")) { text in
                store.change(id) { $0.tasks.append(CompanyTask(title: text)) }
            }
        }
    }

    private func setDone(_ company: inout Company, _ task: UUID) {
        guard let index = company.tasks.firstIndex(where: { $0.id == task }) else { return }
        company.tasks[index].done = Date()
    }

    private func soon(_ date: Date) -> Bool {
        let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: Date()), to: Calendar.current.startOfDay(for: date)).day ?? 0
        return days <= 1
    }

    private func productsCard(_ company: Company) -> some View {
        KomutaCard(L("Ürünler", "Products")) {
            ForEach(company.products) { product in
                PanelRow(icon: .symbol("app"), title: product.name, subtitle: product.website.isEmpty ? nil : product.website,
                         action: { state.go(.product(id, product.id)) }) { _ in
                    Value(L("\(product.folders.count) klasör", "\(product.folders.count) \(product.folders.count == 1 ? "folder" : "folders")"))
                }
            }
            KomutaAddRow(placeholder: L("Ürün ekle…", "Add a product…")) { name in
                let product = store.addProduct(name, to: id)
                state.go(.product(id, product.id))
            }
        }
    }

    /// The calendar's events for the next month with the company's name (or chosen word) in their title.
    private func meetings(_ company: Company) -> [CalendarAgenda.Event] {
        let agenda = CalendarAgenda.shared
        guard Prefs.bool(Prefs.calendarEnabled), agenda.authorized else { return [] }
        let key = company.meetingKey
        guard !key.isEmpty else { return [] }
        return agenda.events(days: 30).filter { $0.title.localizedStandardContains(key) && $0.end > Date() }
    }

    private func meetingsCard(_ company: Company) -> some View {
        let events = meetings(company)
        let decisions = company.decisions.sorted { $0.date > $1.date }
        return KomutaCard(L("Toplantı ve kararlar", "Meetings and decisions")) {
            ForEach(events.prefix(4)) { event in
                PanelRow(icon: .dot(event.color), title: event.title,
                         action: { event.meetingURL != nil ? CalendarAgenda.shared.join(event) : CalendarAgenda.shared.openInCalendar() }) { _ in
                    Value(event.allDay ? CompanyDates.text(event.start)
                          : "\(CompanyDates.text(event.start)) \(event.start.formatted(date: .omitted, time: .shortened))")
                }
            }
            ForEach(decisions.prefix(8)) { decision in
                PanelRow(icon: .symbol("checkmark.seal"), title: decision.text, hoverable: true) { hovering in
                    if hovering {
                        InlineButton(L("Sil", "Delete"), role: .destructive) { store.change(id) { $0.decisions.removeAll { $0.id == decision.id } } }
                    } else {
                        Value(decision.date.formatted(.dateTime.day().month(.abbreviated).locale(Format.locale)))
                    }
                }
                .help(decision.text)
            }
            KomutaAddRow(placeholder: L("Alınan bir kararı yaz…", "Write down a decision…")) { text in
                store.change(id) { $0.decisions.append(CompanyDecision(date: Date(), text: text)) }
            }
        }
    }

    private func documentsCard(_ company: Company, limit: Int = 10) -> some View {
        KomutaCard(L("Belgeler", "Documents"), summary: company.documents.map { ($0 as NSString).lastPathComponent }) {
            if let folder = company.documents {
                ForEach(documents.prefix(limit)) { document in
                    let expiry = company.expiries[document.name]
                    PanelRow(icon: .app(document.path), title: document.name, hoverable: true,
                             action: { NSWorkspace.shared.open(URL(fileURLWithPath: document.path)) }) { hovering in
                        if hovering {
                            HStack(spacing: Theme.Spacing.m) {
                                InlineButton(L("Göster", "Show")) { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: document.path)]) }
                                if !document.isFolder { InlineButton(L("Son tarih…", "Expires…")) { state.editing = .expiry(id, document.name) } }
                            }
                        } else if let expiry {
                            Value(CompanyDates.text(expiry), color: expiringSoon(expiry) ? Theme.warning.mark : Theme.textMuted)
                        } else if let modified = document.modified {
                            Value(modified.formatted(.dateTime.day().month(.abbreviated).locale(Format.locale)))
                        }
                    }
                }
                if documents.isEmpty {
                    PanelRow(icon: .symbol("doc"), title: L("Klasör boş", "The folder is empty"), titleColor: Theme.textMuted) { _ in EmptyView() }
                }
                PanelRow(icon: .symbol("folder"), title: L("Klasörü Finder'da aç", "Open the folder in Finder"), titleColor: Theme.textMuted,
                         action: { NSWorkspace.shared.open(URL(fileURLWithPath: folder)) }) { _ in
                    Value(documents.count > limit ? L("+\(documents.count - limit) daha", "+\(documents.count - limit) more") : "")
                }
            } else {
                PanelRow(icon: .symbol("folder.badge.plus"), title: L("Belge klasörü seç…", "Choose the documents folder…"),
                         subtitle: L("dosyalar yerinde kalır", "files stay where they are"),
                         action: { KomutaFolders.pickDocuments(for: id) }) { _ in EmptyView() }
            }
        }
    }

    private func expiringSoon(_ date: Date) -> Bool {
        let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: Date()), to: Calendar.current.startOfDay(for: date)).day ?? 0
        return days <= 30
    }

    private func linksCard(_ company: Company) -> some View {
        KomutaCard(L("Bağlantılar", "Links")) {
            ForEach(company.links) { link in
                PanelRow(icon: .symbol("link"), title: link.title, subtitle: link.address?.host(), hoverable: true,
                         action: { if let url = link.address { NSWorkspace.shared.open(url) } }) { hovering in
                    if hovering {
                        HStack(spacing: Theme.Spacing.m) {
                            InlineButton(L("Kopyala", "Copy")) { KomutaFolders.copy(link.url) }
                            InlineButton(L("Düzenle", "Edit")) { state.editing = .link(id, link.id) }
                        }
                    }
                }
            }
            PanelRow(icon: .symbol("plus.circle"), title: L("Bağlantı ekle…", "Add a link…"), titleColor: Theme.textMuted,
                     action: { state.editing = .link(id, nil) }) { _ in EmptyView() }
        }
    }

    private func peopleCard(_ company: Company) -> some View {
        KomutaCard(L("Kişiler", "People")) {
            ForEach(company.people) { person in
                PanelRow(icon: .symbol("person.crop.circle"), title: person.name, subtitle: person.role.isEmpty ? nil : person.role, hoverable: true,
                         action: { state.editing = .person(id, person.id) }) { hovering in
                    if hovering {
                        HStack(spacing: Theme.Spacing.m) {
                            if let phone = KomutaFolders.url("tel:", person.phone) { InlineButton(L("Ara", "Call")) { NSWorkspace.shared.open(phone) } }
                            if let mail = KomutaFolders.url("mailto:", person.email) { InlineButton(L("E-posta", "Email")) { NSWorkspace.shared.open(mail) } }
                            InlineButton(L("Düzenle", "Edit")) { state.editing = .person(id, person.id) }
                        }
                    } else {
                        Value(person.phone.isEmpty ? person.email : person.phone)
                    }
                }
            }
            PanelRow(icon: .symbol("plus.circle"), title: L("Kişi ekle…", "Add a person…"), titleColor: Theme.textMuted,
                     action: { state.editing = .person(id, nil) }) { _ in EmptyView() }
        }
    }
}

// MARK: - A product

struct KomutaProductPage: View {
    let company: UUID
    let id: UUID
    let state: KomutaState
    private let store = CompanyStore.shared
    @State private var read: [String: Project] = [:]
    @State private var looked = false

    private enum Card: Hashable { case folders, links, connections, notes }

    var body: some View {
        if let product = store.product(id, in: company) {
            KomutaScroll {
                HStack(alignment: .center, spacing: Theme.Spacing.m) {
                    KomutaLogoHeader(symbol: "app", logo: product.logo, title: product.name, subtitle: store.company(company)?.name ?? "")
                    Menu {
                        Button(L("Logo seç…", "Choose a logo…")) { if let path = KomutaLogoCache.pick() { store.changeProduct(id, in: company) { $0.logo = path } } }
                        Button(L("Logoyu otomatik bul", "Find the logo")) { KomutaLogoCache.findForProduct(id, in: company) }
                        if product.logo != nil { Button(L("Logoyu kaldır", "Remove the logo")) { store.changeProduct(id, in: company) { $0.logo = nil } } }
                    } label: { Text(L("Logo", "Logo")) }
                    .fixedSize()
                    Button(L("Düzenle…", "Edit…")) { state.editing = .product(company, id) }
                }
                KomutaMasonry(items: [Card.folders, .links, .connections, .notes], most: 2) { card in
                    switch card {
                    case .folders: foldersCard(product)
                    case .links: linksCard(product)
                    case .connections:
                        KomutaCard("App Store · GitHub") {
                            PanelRow(icon: .symbol("arrow.triangle.2.circlepath"), title: L("Sıradaki adım", "Coming next"),
                                     subtitle: L("indirme, gelir, yorumlar, inceleme, PR ve CI", "downloads, revenue, reviews, review status, PRs and CI"),
                                     titleColor: Theme.textMuted) { _ in EmptyView() }
                        }
                    case .notes:
                        KomutaNotesCard(text: product.notes) { text in store.changeProduct(id, in: company) { $0.notes = text } }
                    }
                }
            }
            .task(id: product.folders) {
                await readFolders(product.folders)
                // A product with code but no logo gets its app icon on its own, once.
                if product.logo == nil, !product.folders.isEmpty, !looked {
                    looked = true
                    KomutaLogoCache.findForProduct(id, in: company, quiet: true)
                }
            }
        } else {
            KomutaEmpty(symbol: "app", title: L("Bu ürün artık yok", "This product is gone"), text: "")
        }
    }

    /// Folders the project scan doesn't cover are read here, off the main thread.
    private func readFolders(_ folders: [String]) async {
        let known = Set(ProjectStore.shared.projects.map(\.path))
        let missing = folders.filter { !known.contains($0) }
        guard !missing.isEmpty else { return }
        let found = await Task.detached(priority: .utility) { missing.map { Projects.read($0) } }.value
        for project in found { read[project.path] = project }
    }

    private func project(_ path: String) -> Project? {
        ProjectStore.shared.projects.first { $0.path == path } ?? read[path]
    }

    private func foldersCard(_ product: CompanyProduct) -> some View {
        KomutaCard(L("Klasörler", "Folders")) {
            ForEach(product.folders, id: \.self) { path in
                let project = project(path)
                PanelRow(icon: .symbol("folder"), title: (path as NSString).lastPathComponent, subtitle: project.map(status), hoverable: true,
                         action: { if let project { ProjectActions.openInEditor(project) } }) { hovering in
                    if hovering {
                        HStack(spacing: Theme.Spacing.m) {
                            if let project {
                                InlineButton(L("Aç", "Open")) { ProjectActions.openInEditor(project) }
                                InlineButton("Terminal") { ProjectActions.terminal(project) }
                            }
                            InlineButton(L("Göster", "Show")) { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)]) }
                            InlineButton(L("Çıkar", "Remove"), role: .destructive) {
                                store.changeProduct(id, in: company) { $0.folders.removeAll { $0 == path } }
                            }
                        }
                    } else if let project, project.ahead > 0 {
                        Value(L("\(project.ahead) gönderilmedi", "\(project.ahead) not pushed"), color: Theme.warning.mark)
                    } else if let project, project.changes > 0 {
                        Value(L("\(project.changes) değişiklik", "\(project.changes) changed"))
                    }
                }
                .help(path)
            }
            KomutaFolderMenu(taken: product.folders) { path in
                store.changeProduct(id, in: company) { if !$0.folders.contains(path) { $0.folders.append(path) } }
            }
        }
    }

    private func status(_ project: Project) -> String {
        [project.branch, project.changes == 0 && project.ahead == 0 ? L("temiz", "clean") : nil].compactMap { $0 }.joined(separator: " · ")
    }

    private func linksCard(_ product: CompanyProduct) -> some View {
        KomutaCard(L("Bağlantılar", "Links")) {
            if let site = CompanyLink(title: "", url: product.website).address {
                PanelRow(icon: .symbol("globe"), title: site.host() ?? product.website, action: { NSWorkspace.shared.open(site) }) { _ in EmptyView() }
            }
            if !product.repo.isEmpty, let repo = URL(string: "https://github.com/\(product.repo)") {
                PanelRow(icon: .symbol("chevron.left.forwardslash.chevron.right"), title: product.repo, subtitle: "GitHub",
                         action: { NSWorkspace.shared.open(repo) }) { _ in EmptyView() }
            }
            if !product.bundleID.isEmpty {
                PanelRow(icon: .symbol("app.badge"), title: product.bundleID, subtitle: "App Store", hoverable: true,
                         action: { KomutaFolders.copy(product.bundleID) }) { hovering in
                    if hovering { InlineButton(L("Kopyala", "Copy")) { KomutaFolders.copy(product.bundleID) } }
                }
            }
            PanelRow(icon: .symbol("pencil"), title: L("Site, depo ve paket kimliği…", "Site, repository and bundle ID…"), titleColor: Theme.textMuted,
                     action: { state.editing = .product(company, id) }) { _ in EmptyView() }
        }
    }
}

/// "Add a folder…": your recent projects first, or any folder from Finder.
private struct KomutaFolderMenu: View {
    let taken: [String]
    let add: (String) -> Void

    var body: some View {
        let recent = ProjectStore.shared.recent.filter { !taken.contains($0.path) }.prefix(12)
        Menu {
            ForEach(Array(recent)) { project in
                Button(project.displayName) { add(project.path) }
            }
            if !recent.isEmpty { Divider() }
            Button(L("Başka bir klasör…", "Another folder…")) { if let path = KomutaFolders.pickFolder() { add(path) } }
        } label: {
            HStack(spacing: 0) {
                Image(systemName: "plus.circle").font(Theme.body).foregroundStyle(Theme.textMuted)
                    .frame(width: Theme.menuTextInset - Theme.menuInset, alignment: .leading)
                Text(L("Klasör ekle…", "Add a folder…")).font(Theme.body).foregroundStyle(Theme.textMuted)
                Spacer(minLength: 0)
            }
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .tint(Theme.textMuted)
        .padding(.horizontal, Theme.menuInset)
        .frame(height: Theme.menuRow)
    }
}

// MARK: - Shared pieces

/// A row you type into to add one more (work, a decision, a product): ↩ adds it and clears the line.
struct KomutaAddRow: View {
    let placeholder: String
    let add: (String) -> Void
    @State private var text = ""

    var body: some View {
        HStack(spacing: 0) {
            Image(systemName: "plus.circle").font(Theme.body).foregroundStyle(Theme.textMuted)
                .frame(width: Theme.menuTextInset - Theme.menuInset, alignment: .leading)
            TextField(placeholder, text: $text)
                .textFieldStyle(.plain)
                .font(Theme.body)
                .onSubmit {
                    let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !value.isEmpty else { return }
                    add(value)
                    text = ""
                }
        }
        .padding(.horizontal, Theme.menuInset)
        .frame(height: Theme.menuRow)
    }
}

/// Free notes, saved as you type.
struct KomutaNotesCard: View {
    let text: String
    let save: (String) -> Void
    @State private var draft = ""

    var body: some View {
        KomutaCard(L("Notlar", "Notes")) {
            TextField(L("Not yaz…", "Write a note…"), text: $draft, axis: .vertical)
                .textFieldStyle(.plain)
                .font(Theme.body)
                .lineLimit(3...14)
                .padding(.horizontal, Theme.menuInset)
                .padding(.vertical, Theme.Spacing.xs)
                .onAppear { draft = text }
                .onChange(of: draft) { _, value in if value != text { save(value) } }
        }
    }
}

/// Finder, the clipboard and confirmations for the company pages.
@MainActor
enum KomutaFolders {
    static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        Monitor.panelActions.flash(L("Kopyalandı", "Copied"))
    }

    /// A tel: or mailto: link for what was typed, without spaces; nil when there is nothing.
    static func url(_ scheme: String, _ value: String) -> URL? {
        let clean = value.filter { !$0.isWhitespace }
        return clean.isEmpty ? nil : URL(string: scheme + clean)
    }

    static func pickFolder(message: String = L("Bir klasör seç", "Choose a folder")) -> String? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.message = message
        panel.prompt = L("Seç", "Choose")
        NSApp.activate()
        return panel.runModal() == .OK ? panel.url?.path : nil
    }

    static func pickDocuments(for company: UUID) {
        guard let path = pickFolder(message: L("Şirketin belgelerinin durduğu klasörü seç; dosyalar yerinde kalır.",
                                               "Choose the folder the company's documents are in; the files stay where they are.")) else { return }
        CompanyStore.shared.change(company) { $0.documents = path }
    }

    /// Asks first, naming what goes; nothing on disk is touched (documents stay in their folder).
    static func deleteCompany(_ id: UUID, state: KomutaState) {
        guard let company = CompanyStore.shared.company(id),
              confirm(L("\(company.name) silinsin mi?", "Delete \(company.name)?"),
                      L("Künyesi, kişileri, kararları, yapılacakları ve \(company.products.count) ürünü Komuta'dan silinir. Belgelerin ve kod klasörlerin yerinde kalır.",
                        "Its details, people, decisions, work and \(company.products.count) products are deleted from Komuta. Your documents and code folders stay where they are.")) else { return }
        CompanyStore.shared.remove(id)
        state.forget { page in
            switch page {
            case .company(id), .product(id, _): true
            default: false
            }
        }
    }

    static func deleteProduct(_ id: UUID, in company: UUID, state: KomutaState) {
        guard let product = CompanyStore.shared.product(id, in: company),
              confirm(L("\(product.name) silinsin mi?", "Delete \(product.name)?"),
                      L("Ürün Komuta'dan silinir; kod klasörleri yerinde kalır.", "The product is deleted from Komuta; its code folders stay where they are.")) else { return }
        CompanyStore.shared.change(company) { $0.products.removeAll { $0.id == id } }
        state.forget { $0 == .product(company, id) }
    }

    private static func confirm(_ title: String, _ text: String) -> Bool {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        alert.alertStyle = .warning
        alert.addButton(withTitle: L("Sil", "Delete")).hasDestructiveAction = true
        alert.addButton(withTitle: L("Vazgeç", "Cancel"))
        return alert.runModal() == .alertFirstButtonReturn
    }
}
