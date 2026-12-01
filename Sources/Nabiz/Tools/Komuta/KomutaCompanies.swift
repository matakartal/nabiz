// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import SwiftUI

// MARK: - All companies

/// "Companies": each company as a card with what needs it, its products and its tax number; or, with none yet, what
/// goes here and the way to add the first.
struct KomutaCompaniesPage: View {
    let state: KomutaState
    private let store = CompanyStore.shared

    var body: some View {
        KomutaScroll {
            HStack(alignment: .center, spacing: Theme.Spacing.m) {
                ShellPageHeader(symbol: KomutaPage.companies.symbol, title: KomutaPage.companies.title, subtitle: subtitle)
                if !store.companies.isEmpty {
                    Button { state.editing = .newCompany } label: { Label(L("Şirket ekle", "Add a company"), systemImage: "plus") }
                }
            }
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

    /// How many companies and products, and how many things need you soon.
    private var subtitle: String {
        let companies = store.companies.count
        guard companies > 0 else { return KomutaPage.companies.subtitle }
        let products = store.companies.reduce(0) { $0 + $1.products.count }
        let waiting = store.notices.count
        return [L("\(companies) şirket", "\(companies) \(companies == 1 ? "company" : "companies")"),
                L("\(products) ürün", "\(products) \(products == 1 ? "product" : "products")"),
                waiting > 0 ? L("\(waiting) iş yaklaşıyor", "\(waiting) coming up") : nil].compactMap { $0 }.joined(separator: " · ")
    }
}

/// A company in a few lines under its logo and name: what needs you, its products, its tax number to copy and its open
/// work. The name opens its page; right-click offers the rest.
struct KomutaCompanySummary: View {
    let company: Company
    let state: KomutaState
    @State private var hovering = false

    var body: some View {
        let notices = company.notices()
        let open = company.openTasks.count
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            Button { state.go(.company(company.id)) } label: {
                HStack(spacing: Theme.Spacing.s) {
                    KomutaLogo(symbol: "building.2", logo: company.logo, size: Theme.menuRow)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(verbatim: company.name).font(Theme.bodyStrong).foregroundStyle(Theme.text).lineLimit(1)
                        // Always a second line, so the boxes of cards side by side start level.
                        Text(verbatim: secondLine).font(Theme.small).foregroundStyle(Theme.textMuted).lineLimit(1)
                    }
                    Spacer(minLength: Theme.Spacing.s)
                    Image(systemName: "chevron.right").font(Theme.small).foregroundStyle(Theme.textMuted)
                        .opacity(hovering ? 1 : 0)
                }
                .padding(.horizontal, Theme.formInset)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { hovering = $0 }
            .help(L("Şirket sayfasını aç", "Open the company's page"))
            KomutaCard {
                ForEach(notices.prefix(3)) { notice in
                    PanelRow(icon: .dot(Theme.warning.fill), title: notice.title, action: { state.go(.company(company.id)) }) { _ in
                        Value(CompanyDates.text(notice.due), color: Theme.warning.mark)
                    }
                }
                if notices.count > 3 {
                    PanelRow(icon: .none, title: L("+\(notices.count - 3) daha", "+\(notices.count - 3) more"), titleColor: Theme.textMuted,
                             action: { state.go(.company(company.id)) }) { _ in EmptyView() }
                }
                ForEach(company.products) { product in KomutaProductRow(company: company.id, product: product, state: state) }
                if company.products.isEmpty {
                    PanelRow(icon: .symbol("plus.circle"), title: L("Ürün ekle…", "Add a product…"), titleColor: Theme.textMuted,
                             action: { state.editing = .newProduct(company.id) }) { _ in EmptyView() }
                }
                if let tax = company.quickCopies.first(where: { $0.kind == .tax }) {
                    KomutaCopyRow(label: tax.label, value: tax.value, icon: .symbol("doc.text"), edit: { state.editing = .company(company.id) })
                }
                PanelRow(icon: .symbol("checklist"), title: L("Yapılacaklar", "To do"), titleColor: Theme.textMuted,
                         action: { state.go(.company(company.id)) }) { _ in
                    Value(open == 0 ? L("yok", "none") : "\(open)")
                }
            }
        }
        .contextMenu {
            Button(L("Aç", "Open"), systemImage: "arrow.right.circle") { state.go(.company(company.id)) }
            Button(L("Düzenle…", "Edit…"), systemImage: "pencil") { state.editing = .company(company.id) }
            Button(L("Ürün ekle…", "Add a product…"), systemImage: "plus") { state.editing = .newProduct(company.id) }
            if let folder = company.documents {
                Button(L("Belgeleri Finder'da aç", "Open the documents in Finder"), systemImage: "folder") {
                    NSWorkspace.shared.open(URL(fileURLWithPath: folder))
                }
            }
            Divider()
            Button(L("Şirketi sil…", "Delete company…"), systemImage: "trash", role: .destructive) { KomutaFolders.deleteCompany(company.id, state: state) }
        }
    }

    private var secondLine: String {
        let legal = company.details.legalName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !legal.isEmpty { return legal }
        let count = company.products.count
        return L("\(count) ürün", "\(count) \(count == 1 ? "product" : "products")")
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
    @State private var showDone = false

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
                    KomutaLogoHeader(symbol: "building.2", logo: company.logo, title: company.name, subtitle: subtitle(company)) {
                        Button(L("Logo seç…", "Choose a logo…")) { if let path = KomutaLogoCache.pick() { store.change(id) { $0.logo = path } } }
                        Button(L("Logoyu otomatik bul", "Find the logo")) { KomutaLogoCache.findForCompany(id) }
                        if company.logo != nil { Button(L("Logoyu kaldır", "Remove the logo")) { store.change(id) { $0.logo = nil } } }
                    }
                    Button(L("Düzenle…", "Edit…")) { state.editing = .company(id) }
                }
                quickCopies(company)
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
                                     groupPrompt: L("IBAN'ı kontrol edilir ve bankası adından bulunur; her değer tek tıkla kopyalanır.",
                                                    "The IBAN is checked and its bank named; every value is copied with one click."))
                case .accounts: factsTab(company, kind: .account, empty: L("Hesap bilgisi ekle…", "Add an account detail…"),
                                         groupPrompt: L("Apple Developer, Google Play, D-U-N-S, Paddle, alan adı… Hazır şablonlardan seç.",
                                                        "Apple Developer, Google Play, D-U-N-S, Paddle, a domain… Pick a ready template."))
                case .documents: documentsCard(company, limit: 60).frame(maxWidth: Theme.komutaColumn * 2, alignment: .leading)
                case .people: peopleCard(company).frame(maxWidth: Theme.komutaColumn * 2, alignment: .leading)
                case .notes:
                    KomutaNotesCard(text: company.notes) { text in store.change(id) { $0.notes = text } }
                        .frame(maxWidth: Theme.komutaColumn * 2, alignment: .leading)
                }
            }
            .sheet(item: $fact) { edit in CompanyFactSheet(company: id, edit: edit) }
            .sheet(item: $group) { edit in CompanyFactGroupSheet(company: id, edit: edit) }
            .task(id: company.documents) { await loadDocuments(company.documents) }
        } else {
            KomutaEmpty(symbol: "building.2", title: L("Bu şirket artık yok", "This company is gone"), text: "")
        }
    }

    /// The tax number, MERSİS and IBANs as pills to copy from any tab; a way to fill them in while there are none.
    @ViewBuilder private func quickCopies(_ company: Company) -> some View {
        let copies = company.quickCopies
        if copies.isEmpty {
            Button { state.editing = .company(id) } label: {
                Label(L("Vergi no, MERSİS ve IBAN ekle…", "Add the tax number, MERSİS and IBAN…"), systemImage: "plus.circle")
                    .font(Theme.small)
                    .foregroundStyle(Theme.textMuted)
            }
            .buttonStyle(.plain)
        } else {
            KomutaCopyChips(items: copies)
        }
    }

    private func overview(_ company: Company) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.l) {
            KomutaTiles {
                let open = company.openTasks
                let late = lateCount(company)
                let next = open.compactMap(\.due).min()
                StatTile(label: L("Yapılacak", "To do"), value: "\(open.count)",
                         detail: late > 0 ? L("\(late) tanesi gecikti", "\(late) late")
                            : next.map { L("ilki \(CompanyDates.text($0))", "next \(CompanyDates.text($0))") }
                            ?? (open.isEmpty ? L("hepsi bitti", "all done") : L("tarihsiz", "no dates")),
                         valueColor: late > 0 ? Theme.warning.mark : Theme.text) {}
                let calendarOn = calendarReady
                let meeting = meetings(company).first
                StatTile(label: L("Toplantı", "Meeting"), value: meeting.map { CompanyDates.text($0.start) } ?? "—",
                         detail: meeting?.title ?? (calendarOn ? L("yaklaşan yok", "none coming") : L("takvim kapalı", "calendar off"))) {
                    state.go(.calendar)
                }
                let expiring = company.notices().filter { $0.id.hasPrefix("d:") }.count
                let hasFolder = company.documents != nil
                StatTile(label: L("Belgeler", "Documents"), value: hasFolder ? "\(documents.count)" : "—",
                         detail: expiring > 0 ? L("\(expiring) tanesinin süresi doluyor", "\(expiring) running out")
                            : hasFolder ? "" : L("klasör seçilmedi", "no folder yet"),
                         valueColor: hasFolder && expiring > 0 ? Theme.warning.mark : Theme.text) { tab = .documents }
                StatTile(label: L("Kişiler", "People"), value: "\(company.people.count)",
                         detail: company.people.isEmpty ? L("müşavir, avukat, ortak…", "accountant, lawyer, partner…")
                            : company.people.map(\.name).joined(separator: " · ")) { tab = .people }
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

    private func lateCount(_ company: Company) -> Int {
        let today = Calendar.current.startOfDay(for: Date())
        return company.openTasks.filter { $0.due.map { Calendar.current.startOfDay(for: $0) < today } ?? false }.count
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
                    KomutaCopyRow(label: item.label, value: item.value, edit: { state.editing = .company(id) })
                }
                if company.details.filled.isEmpty {
                    PanelRow(icon: .symbol("pencil"), title: L("Unvan, vergi no, MERSİS ve adres…", "Legal name, tax number, MERSİS and address…"),
                             titleColor: Theme.textMuted, action: { state.editing = .company(id) }) { _ in EmptyView() }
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
        let shown = !iban.isEmpty && !company.facts.contains { $0.kind == .bank && IBAN.compact($0.value) == IBAN.compact(iban) }
        return VStack(alignment: .leading, spacing: Theme.Spacing.l) {
            if groups.isEmpty && !shown {
                KomutaEmpty(symbol: kind == .bank ? "building.columns" : "person.badge.key", title: kind.title,
                            text: groupPrompt, button: empty) { group = GroupEdit(kind: kind) }
            } else {
                if shown {
                    KomutaCard(L("Ana hesap", "Main account"), summary: IBAN.turkishBank(iban)) {
                        KomutaCopyRow(label: "IBAN", value: IBAN.spaced(iban), edit: { state.editing = .company(id) })
                    }
                    .frame(maxWidth: Theme.komutaColumn * 2, alignment: .leading)
                }
                KomutaMasonry(items: groups.map(\.group), most: 2) { name in
                    let facts = groups.first { $0.group == name }?.facts ?? []
                    KomutaCard(name.isEmpty ? kind.title : name) {
                        ForEach(facts) { fact in factRow(fact) }
                        PanelRow(icon: .symbol("pencil"), title: L("Kartı düzenle…", "Edit this card…"), titleColor: Theme.textMuted,
                                 action: { group = GroupEdit(kind: kind, group: name) }) { _ in EmptyView() }
                    }
                    .contextMenu {
                        Button(L("Hepsini kopyala", "Copy all"), systemImage: "doc.on.doc") {
                            KomutaFolders.copy(([name] + facts.map { "\($0.label): \($0.value)" }).filter { !$0.isEmpty }.joined(separator: "\n"))
                        }
                        Button(L("Kartı düzenle…", "Edit this card…"), systemImage: "pencil") { group = GroupEdit(kind: kind, group: name) }
                    }
                }
                addGroupButton(kind == .bank ? L("Banka hesabı ekle", "Add a bank account") : L("Hesap ekle", "Add an account"), kind: kind)
            }
        }
    }

    private func factRow(_ item: CompanyFact) -> some View {
        KomutaCopyRow(label: item.label, value: item.value, edit: { fact = FactEdit(fact: item, isNew: false) },
                      delete: { store.change(id) { $0.facts.removeAll { $0.id == item.id } } })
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
        let open = company.sortedOpenTasks
        let done = company.doneTasks
        let late = lateCount(company)
        return KomutaCard(L("Yapılacaklar", "To do"), summary: late > 0 ? L("\(late) gecikti", "\(late) late") : nil,
                          summaryColor: Theme.warning.mark) {
            ForEach(open) { task in openRow(task) }
            KomutaAddRow(placeholder: L("Yapılacak ekle…", "Add something to do…")) { text in
                store.change(id) { $0.tasks.append(CompanyTask(title: text)) }
            }
            if !done.isEmpty {
                PanelRow(icon: .symbol(showDone ? "chevron.down" : "chevron.right"),
                         title: showDone ? L("Bitenleri gizle", "Hide what's done") : L("Bitenler", "Done"), titleColor: Theme.textMuted,
                         action: { withAnimation(.easeOut(duration: 0.15)) { showDone.toggle() } }) { _ in
                    Value("\(done.count)")
                }
                if showDone {
                    ForEach(done.prefix(12)) { task in doneRow(task) }
                }
            }
        }
    }

    private func openRow(_ task: CompanyTask) -> some View {
        PanelRow(icon: .symbol("circle"), title: task.title, hoverable: true, action: { state.editing = .task(id, task.id) }) { hovering in
            if hovering {
                HStack(spacing: Theme.Spacing.m) {
                    InlineButton(L("Bitti", "Done")) { setDone(task.id, true) }
                    InlineButton(L("Düzenle", "Edit")) { state.editing = .task(id, task.id) }
                    InlineButton(L("Sil", "Delete"), role: .destructive) { store.change(id) { $0.tasks.removeAll { $0.id == task.id } } }
                }
            } else if let due = task.due {
                Value(CompanyDates.text(due), color: soon(due) ? Theme.warning.mark : Theme.textMuted)
            }
        }
        .help(task.title)
        .contextMenu {
            Button(L("Bitti", "Done"), systemImage: "checkmark.circle") { setDone(task.id, true) }
            Button(L("Düzenle…", "Edit…"), systemImage: "pencil") { state.editing = .task(id, task.id) }
            Button(L("Kopyala", "Copy"), systemImage: "doc.on.doc") { KomutaFolders.copy(task.title) }
            Divider()
            Button(L("Sil", "Delete"), systemImage: "trash", role: .destructive) { store.change(id) { $0.tasks.removeAll { $0.id == task.id } } }
        }
    }

    private func doneRow(_ task: CompanyTask) -> some View {
        PanelRow(icon: .symbol("checkmark.circle"), title: task.title, titleColor: Theme.textMuted, hoverable: true) { hovering in
            if hovering {
                HStack(spacing: Theme.Spacing.m) {
                    InlineButton(L("Geri al", "Undo")) { setDone(task.id, false) }
                    InlineButton(L("Sil", "Delete"), role: .destructive) { store.change(id) { $0.tasks.removeAll { $0.id == task.id } } }
                }
            } else if let done = task.done {
                Value(done.formatted(.dateTime.day().month(.abbreviated).locale(Format.locale)))
            }
        }
        .help(task.title)
    }

    private func setDone(_ task: UUID, _ done: Bool) {
        store.change(id) { company in
            guard let index = company.tasks.firstIndex(where: { $0.id == task }) else { return }
            company.tasks[index].done = done ? Date() : nil
        }
    }

    private func soon(_ date: Date) -> Bool {
        let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: Date()), to: Calendar.current.startOfDay(for: date)).day ?? 0
        return days <= 1
    }

    private func productsCard(_ company: Company) -> some View {
        KomutaCard(L("Ürünler", "Products")) {
            ForEach(company.products) { product in KomutaProductRow(company: id, product: product, state: state) }
            KomutaAddRow(placeholder: L("Ürün ekle…", "Add a product…")) { name in
                let product = store.addProduct(name, to: id)
                state.go(.product(id, product.id))
            }
        }
    }

    private var calendarReady: Bool { Prefs.bool(Prefs.calendarEnabled) && CalendarAgenda.shared.authorized }

    /// The calendar's events for the next month with the company's name (or chosen word) in their title.
    private func meetings(_ company: Company) -> [CalendarAgenda.Event] {
        guard calendarReady else { return [] }
        let key = company.meetingKey
        guard !key.isEmpty else { return [] }
        return CalendarAgenda.shared.events(days: 30).filter { $0.title.localizedStandardContains(key) && $0.end > Date() }
    }

    private func meetingsCard(_ company: Company) -> some View {
        let events = meetings(company)
        let decisions = company.decisions.sorted { $0.date > $1.date }
        return KomutaCard(L("Toplantı ve kararlar", "Meetings and decisions")) {
            if !calendarReady {
                PanelRow(icon: .symbol("calendar"), title: L("Toplantılar için takvimi aç", "Turn on the calendar for meetings"),
                         titleColor: Theme.textMuted, action: { state.go(.calendar) }) { _ in EmptyView() }
            }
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
                        HStack(spacing: Theme.Spacing.m) {
                            InlineButton(L("Kopyala", "Copy")) { KomutaFolders.copy(decision.text) }
                            InlineButton(L("Sil", "Delete"), role: .destructive) { removeDecision(decision.id) }
                        }
                    } else {
                        Value(decision.date.formatted(.dateTime.day().month(.abbreviated).locale(Format.locale)))
                    }
                }
                .help(decision.text)
                .contextMenu {
                    Button(L("Kopyala", "Copy"), systemImage: "doc.on.doc") { KomutaFolders.copy(decision.text) }
                    Divider()
                    Button(L("Sil", "Delete"), systemImage: "trash", role: .destructive) { removeDecision(decision.id) }
                }
            }
            KomutaAddRow(placeholder: L("Alınan bir kararı yaz…", "Write down a decision…")) { text in
                store.change(id) { $0.decisions.append(CompanyDecision(date: Date(), text: text)) }
            }
        }
    }

    private func removeDecision(_ decision: UUID) {
        store.change(id) { $0.decisions.removeAll { $0.id == decision } }
    }

    private func documentsCard(_ company: Company, limit: Int = 10) -> some View {
        KomutaCard(L("Belgeler", "Documents"), summary: company.documents.map { ($0 as NSString).lastPathComponent }) {
            if let folder = company.documents {
                ForEach(documents.prefix(limit)) { document in documentRow(company, document) }
                if documents.isEmpty {
                    PanelRow(icon: .symbol("doc"), title: L("Klasör boş", "The folder is empty"), titleColor: Theme.textMuted) { _ in EmptyView() }
                }
                PanelRow(icon: .symbol("folder"), title: L("Klasörü Finder'da aç", "Open the folder in Finder"), titleColor: Theme.textMuted,
                         hoverable: true, action: { NSWorkspace.shared.open(URL(fileURLWithPath: folder)) }) { hovering in
                    if hovering {
                        InlineButton(L("Değiştir…", "Change…")) { KomutaFolders.pickDocuments(for: id) }
                    } else {
                        Value(documents.count > limit ? L("+\(documents.count - limit) daha", "+\(documents.count - limit) more") : "")
                    }
                }
                .help(folder)
            } else {
                PanelRow(icon: .symbol("folder.badge.plus"), title: L("Belge klasörü seç…", "Choose the documents folder…"),
                         subtitle: L("dosyalar yerinde kalır", "files stay where they are"),
                         action: { KomutaFolders.pickDocuments(for: id) }) { _ in EmptyView() }
            }
        }
    }

    private func documentRow(_ company: Company, _ document: CompanyDocument) -> some View {
        let expiry = company.expiries[document.name]
        let url = URL(fileURLWithPath: document.path)
        return PanelRow(icon: .app(document.path), title: document.name, hoverable: true, action: { NSWorkspace.shared.open(url) }) { hovering in
            if hovering {
                HStack(spacing: Theme.Spacing.m) {
                    InlineButton(L("Göster", "Show")) { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                    if !document.isFolder { InlineButton(L("Son tarih…", "Expires…")) { state.editing = .expiry(id, document.name) } }
                }
            } else if let expiry {
                Value(CompanyDates.text(expiry), color: expiringSoon(expiry) ? Theme.warning.mark : Theme.textMuted)
            } else if let modified = document.modified {
                Value(modified.formatted(.dateTime.day().month(.abbreviated).locale(Format.locale)))
            }
        }
        .help(document.name)
        .contextMenu {
            Button(L("Aç", "Open"), systemImage: "arrow.up.forward.app") { NSWorkspace.shared.open(url) }
            Button(L("Finder'da göster", "Show in Finder"), systemImage: "folder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
            if !document.isFolder {
                Button(expiry == nil ? L("Son tarih ekle…", "Add an expiry date…") : L("Son tarihi değiştir…", "Change the expiry date…"),
                       systemImage: "calendar.badge.clock") { state.editing = .expiry(id, document.name) }
            }
            Button(L("Yolu kopyala", "Copy the path"), systemImage: "doc.on.doc") { KomutaFolders.copy(document.path) }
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
                .help(link.url)
                .contextMenu {
                    if let url = link.address { Button(L("Aç", "Open"), systemImage: "safari") { NSWorkspace.shared.open(url) } }
                    Button(L("Adresi kopyala", "Copy the address"), systemImage: "doc.on.doc") { KomutaFolders.copy(link.url) }
                    Button(L("Düzenle…", "Edit…"), systemImage: "pencil") { state.editing = .link(id, link.id) }
                    Divider()
                    Button(L("Sil", "Delete"), systemImage: "trash", role: .destructive) { store.change(id) { $0.links.removeAll { $0.id == link.id } } }
                }
            }
            PanelRow(icon: .symbol("plus.circle"), title: L("Bağlantı ekle…", "Add a link…"), titleColor: Theme.textMuted,
                     action: { state.editing = .link(id, nil) }) { _ in EmptyView() }
        }
    }

    private func peopleCard(_ company: Company) -> some View {
        KomutaCard(L("Kişiler", "People")) {
            ForEach(company.people) { person in
                let phone = KomutaFolders.url("tel:", person.phone)
                let mail = KomutaFolders.url("mailto:", person.email)
                PanelRow(icon: .symbol("person.crop.circle"), title: person.name, subtitle: person.role.isEmpty ? nil : person.role, hoverable: true,
                         action: { state.editing = .person(id, person.id) }) { hovering in
                    if hovering {
                        HStack(spacing: Theme.Spacing.m) {
                            if let phone { InlineButton(L("Ara", "Call")) { NSWorkspace.shared.open(phone) } }
                            if let mail { InlineButton(L("E-posta", "Email")) { NSWorkspace.shared.open(mail) } }
                            InlineButton(L("Düzenle", "Edit")) { state.editing = .person(id, person.id) }
                        }
                    } else {
                        Value(person.phone.isEmpty ? person.email : person.phone)
                    }
                }
                .contextMenu {
                    if let phone { Button(L("Ara", "Call"), systemImage: "phone") { NSWorkspace.shared.open(phone) } }
                    if let mail { Button(L("E-posta yaz", "Write an email"), systemImage: "envelope") { NSWorkspace.shared.open(mail) } }
                    if !person.phone.isEmpty { Button(L("Telefonu kopyala", "Copy the phone"), systemImage: "doc.on.doc") { KomutaFolders.copy(person.phone) } }
                    if !person.email.isEmpty { Button(L("E-postayı kopyala", "Copy the email"), systemImage: "doc.on.doc") { KomutaFolders.copy(person.email) } }
                    Button(L("Düzenle…", "Edit…"), systemImage: "pencil") { state.editing = .person(id, person.id) }
                    Divider()
                    Button(L("Sil", "Delete"), systemImage: "trash", role: .destructive) { store.change(id) { $0.people.removeAll { $0.id == person.id } } }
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

    private enum Card: Hashable { case folders, links, github, notes }

    var body: some View {
        if let product = store.product(id, in: company) {
            KomutaScroll {
                HStack(alignment: .center, spacing: Theme.Spacing.m) {
                    KomutaLogoHeader(symbol: "cube", logo: product.logo, title: product.name, subtitle: subtitle(product)) {
                        Button(L("Logo seç…", "Choose a logo…")) { if let path = KomutaLogoCache.pick() { store.changeProduct(id, in: company) { $0.logo = path } } }
                        Button(L("Logoyu otomatik bul", "Find the logo")) { KomutaLogoCache.findForProduct(id, in: company) }
                        if product.logo != nil { Button(L("Logoyu kaldır", "Remove the logo")) { store.changeProduct(id, in: company) { $0.logo = nil } } }
                    }
                    Button(L("Düzenle…", "Edit…")) { state.editing = .product(company, id) }
                }
                let cards: [Card] = [.folders, .links] + (product.repoPath != nil || !product.bundleID.isEmpty ? [.github] : []) + [.notes]
                KomutaMasonry(items: cards, most: 2) { card in
                    switch card {
                    case .folders: foldersCard(product)
                    case .links: linksCard(product)
                    case .github: storesCard(product)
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
            KomutaEmpty(symbol: "cube", title: L("Bu ürün artık yok", "This product is gone"), text: "")
        }
    }

    /// Its company and its site, so the header says whose it is and where it lives.
    private func subtitle(_ product: CompanyProduct) -> String {
        [store.company(company)?.name, CompanyLink(title: "", url: product.website).address?.host()]
            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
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
        let unpushed = product.folders.compactMap { project($0) }.reduce(0) { $0 + $1.ahead }
        return KomutaCard(L("Kod klasörleri", "Code folders"),
                          summary: unpushed > 0 ? L("\(unpushed) gönderilmedi", "\(unpushed) not pushed") : nil, summaryColor: Theme.warning.mark) {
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
                            InlineButton(L("Çıkar", "Remove"), role: .destructive) { removeFolder(path) }
                        }
                    } else if let project, project.ahead > 0 {
                        Value(L("\(project.ahead) gönderilmedi", "\(project.ahead) not pushed"), color: Theme.warning.mark)
                    } else if let project, project.changes > 0 {
                        Value(L("\(project.changes) değişiklik", "\(project.changes) changed"))
                    }
                }
                .help(path)
                .contextMenu {
                    if let project {
                        Button(L("Düzenleyicide aç", "Open in the editor"), systemImage: "chevron.left.forwardslash.chevron.right") { ProjectActions.openInEditor(project) }
                        Button(L("Terminalde aç", "Open in Terminal"), systemImage: "terminal") { ProjectActions.terminal(project) }
                    }
                    Button(L("Finder'da göster", "Show in Finder"), systemImage: "folder") { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)]) }
                    Button(L("Yolu kopyala", "Copy the path"), systemImage: "doc.on.doc") { KomutaFolders.copy(path) }
                    Divider()
                    Button(L("Üründen çıkar", "Remove from the product"), systemImage: "minus.circle", role: .destructive) { removeFolder(path) }
                }
            }
            if product.folders.isEmpty {
                PanelRow(icon: .symbol("info.circle"), title: L("Henüz kod klasörü yok", "No code folder yet"),
                         subtitle: L("dalı ve değişiklikleri burada görünür", "its branch and changes show here"),
                         titleColor: Theme.textMuted) { _ in EmptyView() }
            }
            KomutaFolderMenu(taken: product.folders) { path in
                store.changeProduct(id, in: company) { if !$0.folders.contains(path) { $0.folders.append(path) } }
            }
        }
    }

    private func removeFolder(_ path: String) {
        store.changeProduct(id, in: company) { $0.folders.removeAll { $0 == path } }
    }

    private func status(_ project: Project) -> String {
        [project.branch, project.changes == 0 && project.ahead == 0 ? L("temiz", "clean") : nil].compactMap { $0 }.joined(separator: " · ")
    }

    private func linksCard(_ product: CompanyProduct) -> some View {
        KomutaCard(L("Bağlantılar", "Links")) {
            if let site = CompanyLink(title: "", url: product.website).address {
                linkRow(symbol: "globe", title: site.host() ?? product.website, subtitle: L("Site", "Website"), copy: site.absoluteString) {
                    NSWorkspace.shared.open(site)
                }
            }
            if let path = product.repoPath, let repo = URL(string: "https://github.com/\(path)") {
                linkRow(symbol: "chevron.left.forwardslash.chevron.right", title: path, subtitle: "GitHub", copy: repo.absoluteString) {
                    NSWorkspace.shared.open(repo)
                }
            }
            if !product.bundleID.isEmpty {
                KomutaCopyRow(label: L("Paket kimliği", "Bundle ID"), value: product.bundleID, icon: .symbol("app.badge"),
                              edit: { state.editing = .product(company, id) })
            }
            PanelRow(icon: .symbol("pencil"), title: L("Site, depo ve paket kimliği…", "Site, repository and bundle ID…"), titleColor: Theme.textMuted,
                     action: { state.editing = .product(company, id) }) { _ in EmptyView() }
        }
    }

    private func linkRow(symbol: String, title: String, subtitle: String, copy: String, open: @escaping () -> Void) -> some View {
        PanelRow(icon: .symbol(symbol), title: title, subtitle: subtitle, hoverable: true, action: open) { hovering in
            if hovering {
                HStack(spacing: Theme.Spacing.m) {
                    InlineButton(L("Aç", "Open"), action: open)
                    InlineButton(L("Kopyala", "Copy")) { KomutaFolders.copy(copy) }
                }
            }
        }
        .help(copy)
        .contextMenu {
            Button(L("Aç", "Open"), systemImage: "safari", action: open)
            Button(L("Adresi kopyala", "Copy the address"), systemImage: "doc.on.doc") { KomutaFolders.copy(copy) }
        }
    }

    /// The repository's pages (pull requests, issues, builds, releases) and App Store Connect, a click away.
    private func storesCard(_ product: CompanyProduct) -> some View {
        let pages = product.githubPages.filter { $0.page != .code }
        let title = [pages.isEmpty ? nil : "GitHub", product.bundleID.isEmpty ? nil : "App Store"].compactMap { $0 }.joined(separator: " · ")
        return KomutaCard(title) {
            ForEach(pages, id: \.url) { item in
                PanelRow(icon: .symbol(item.page.symbol), title: item.page.title, action: { NSWorkspace.shared.open(item.url) }) { _ in EmptyView() }
                    .help(item.url.absoluteString)
            }
            if !product.bundleID.isEmpty, let connect = URL(string: "https://appstoreconnect.apple.com/apps") {
                PanelRow(icon: .symbol("app.badge"), title: "App Store Connect", subtitle: product.bundleID,
                         action: { NSWorkspace.shared.open(connect) }) { _ in EmptyView() }
            }
        }
    }
}

/// "Add a folder…": your recent projects first, or any folder from Finder. A plain button style keeps its icon and
/// text on the rows' grid (the borderless menu style adds an inset of its own).
private struct KomutaFolderMenu: View {
    let taken: [String]
    let add: (String) -> Void
    @State private var hovering = false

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
                    .frame(width: Theme.menuIcon, height: Theme.menuIcon)
                    .frame(width: Theme.menuTextInset - Theme.menuInset, alignment: .leading)
                Text(L("Klasör ekle…", "Add a folder…")).font(Theme.body).foregroundStyle(Theme.textMuted)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Theme.menuInset - Theme.menuHighlightInset)
            .frame(height: Theme.menuRow)
            .background(hovering ? Theme.hover : .clear, in: RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous))
            .padding(.horizontal, Theme.menuHighlightInset)
            .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .onHover { hovering = $0 }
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

    /// Asks first, naming what goes; nothing on disk is touched (documents stay in their folder). True when it went.
    @discardableResult
    static func deleteCompany(_ id: UUID, state: KomutaState) -> Bool {
        guard let company = CompanyStore.shared.company(id),
              confirm(L("\(company.name) silinsin mi?", "Delete \(company.name)?"),
                      L("Künyesi, kişileri, kararları, yapılacakları ve \(company.products.count) ürünü Komuta'dan silinir. Belgelerin ve kod klasörlerin yerinde kalır.",
                        "Its details, people, decisions, work and \(company.products.count) products are deleted from Komuta. Your documents and code folders stay where they are.")) else { return false }
        CompanyStore.shared.remove(id)
        state.forget { page in
            switch page {
            case .company(id), .product(id, _): true
            default: false
            }
        }
        return true
    }

    @discardableResult
    static func deleteProduct(_ id: UUID, in company: UUID, state: KomutaState) -> Bool {
        guard let product = CompanyStore.shared.product(id, in: company),
              confirm(L("\(product.name) silinsin mi?", "Delete \(product.name)?"),
                      L("Ürün Komuta'dan silinir; kod klasörleri yerinde kalır.", "The product is deleted from Komuta; its code folders stay where they are.")) else { return false }
        CompanyStore.shared.change(company) { $0.products.removeAll { $0.id == id } }
        state.forget { $0 == .product(company, id) }
        return true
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
