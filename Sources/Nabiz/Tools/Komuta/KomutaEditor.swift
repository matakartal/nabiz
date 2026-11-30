// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import SwiftUI

/// The sheet over Komuta for adding or changing a company, a product or one of a company's things.
struct KomutaEditor: View {
    let edit: KomutaEdit
    let state: KomutaState
    private let store = CompanyStore.shared

    var body: some View {
        switch edit {
        case .newCompany:
            NameSheet(title: L("Yeni şirket", "New company"), placeholder: L("Şirketin adı", "The company's name")) { name in
                let company = store.add(name)
                state.go(.company(company.id))
            }
        case .company(let id):
            CompanySheet(id: id, state: state)
        case .newProduct(let company):
            NameSheet(title: L("Yeni ürün", "New product"), placeholder: L("Ürünün adı (uygulama, site…)", "The product's name (an app, a site…)")) { name in
                let product = store.addProduct(name, to: company)
                state.go(.product(company, product.id))
            }
        case .product(let company, let id):
            ProductSheet(company: company, id: id, state: state)
        case .link(let company, let id):
            LinkSheet(company: company, id: id)
        case .person(let company, let id):
            PersonSheet(company: company, id: id)
        case .task(let company, let id):
            TaskSheet(company: company, id: id)
        case .expiry(let company, let file):
            ExpirySheet(company: company, file: file)
        }
    }
}

/// A sheet's shape: its title, a grouped form, and Cancel / Save (and Delete for something that exists).
struct KomutaSheet<Content: View>: View {
    let title: String
    var height: CGFloat = 320
    var canSave = true
    var delete: (() -> Void)?
    /// Delete that asks first (deleting a whole company or product): the sheet closes only when it went ahead.
    var deleteAsking: (() -> Bool)?
    let save: () -> Void
    @ViewBuilder var content: () -> Content
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            Text(verbatim: title).font(Theme.bodyStrong).foregroundStyle(Theme.text)
                .padding(.top, Theme.Spacing.l)
            Form { content() }
                .formStyle(.grouped)
                .scrollContentBackground(.hidden)
                .scrollIndicators(.never)
            HStack(spacing: Theme.Spacing.s) {
                if let delete {
                    Button(L("Sil", "Delete"), role: .destructive) {
                        delete()
                        dismiss()
                    }
                } else if let deleteAsking {
                    Button(L("Sil…", "Delete…"), role: .destructive) {
                        if deleteAsking() { dismiss() }
                    }
                }
                Spacer()
                Button(L("Vazgeç", "Cancel")) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(L("Kaydet", "Save")) {
                    save()
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!canSave)
            }
            .padding(.horizontal, Theme.Spacing.xl)
            .padding(.bottom, Theme.Spacing.l)
        }
        .frame(width: 480, height: height)
    }
}

private func blank(_ text: String) -> Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

private struct NameSheet: View {
    let title: String
    let placeholder: String
    let save: (String) -> Void
    @State private var name = ""

    var body: some View {
        KomutaSheet(title: title, height: 190, canSave: !blank(name), save: { save(name) }) {
            TextField(L("Ad", "Name"), text: $name, prompt: Text(verbatim: placeholder))
        }
    }
}

private struct CompanySheet: View {
    let id: UUID
    let state: KomutaState
    @State private var company = Company(name: "")
    private let store = CompanyStore.shared

    var body: some View {
        KomutaSheet(title: L("Şirketi düzenle", "Edit company"), height: 660, canSave: !blank(company.name),
                    deleteAsking: { KomutaFolders.deleteCompany(id, state: state) }, save: {
            let edited = company
            store.change(id) { $0 = edited }
        }) {
            Section {
                TextField(L("Ad", "Name"), text: $company.name)
            }
            Section {
                TextField(L("Unvan", "Legal name"), text: $company.details.legalName)
                TextField(L("Vergi dairesi", "Tax office"), text: $company.details.taxOffice)
                TextField(L("Vergi no", "Tax number"), text: $company.details.taxNumber)
                TextField("MERSİS", text: $company.details.mersis)
                TextField(L("Adres", "Address"), text: $company.details.address, axis: .vertical)
                TextField("IBAN", text: $company.details.iban)
                    .onChange(of: company.details.iban) { _, value in
                        // Spaced as banks print it, the same as on a bank card.
                        let spaced = IBAN.spaced(value)
                        if spaced != value { company.details.iban = spaced }
                    }
            } header: {
                Text(L("Künye", "Details"))
            } footer: {
                Text(L("Bu Mac'te şifreli durur; şirket sayfasında tek tıkla kopyalanır.", "Kept encrypted on this Mac; copied with one click on the company's page."))
            }
            Section {
                LabeledContent(L("Belge klasörü", "Documents folder")) {
                    HStack(spacing: Theme.Spacing.s) {
                        Text(verbatim: company.documents.map { ($0 as NSString).abbreviatingWithTildeInPath } ?? L("seçilmedi", "none"))
                            .foregroundStyle(Theme.textMuted).lineLimit(1).truncationMode(.middle)
                            .help(company.documents ?? "")
                        Button(company.documents == nil ? L("Seç…", "Choose…") : L("Değiştir…", "Change…")) {
                            if let path = KomutaFolders.pickFolder(message: L("Şirketin belgelerinin durduğu klasörü seç; dosyalar yerinde kalır.",
                                                                              "Choose the folder the company's documents are in; the files stay where they are.")) {
                                company.documents = path
                            }
                        }
                    }
                }
                TextField(L("Takvimde aranacak kelime", "Word to look for in the calendar"), text: $company.meetingWord,
                          prompt: Text(verbatim: company.name))
            } header: {
                Text(L("Belgeler ve toplantılar", "Documents and meetings"))
            } footer: {
                Text(L("Dosyalar yerinde kalır. Başlığında bu kelime geçen takvim etkinlikleri şirketin toplantısı sayılır.",
                       "Files stay where they are. Calendar events with this word in their title count as the company's meetings."))
            }
        }
        .onAppear { if let saved = store.company(id) { company = saved } }
    }
}

private struct ProductSheet: View {
    let company: UUID
    let id: UUID
    let state: KomutaState
    @State private var product = CompanyProduct(name: "")
    private let store = CompanyStore.shared

    var body: some View {
        KomutaSheet(title: L("Ürünü düzenle", "Edit product"), height: 400, canSave: !blank(product.name),
                    deleteAsking: { KomutaFolders.deleteProduct(id, in: company, state: state) }, save: {
            let edited = product
            store.changeProduct(id, in: company) { $0 = edited }
        }) {
            Section {
                TextField(L("Ad", "Name"), text: $product.name)
                TextField(L("Site", "Website"), text: $product.website, prompt: Text(verbatim: "ornek.com"))
            }
            Section {
                TextField(L("GitHub deposu", "GitHub repository"), text: $product.repo, prompt: Text(verbatim: L("sahip/depo", "owner/repo")))
                TextField(L("Paket kimliği", "Bundle ID"), text: $product.bundleID, prompt: Text(verbatim: "com.ornek.uygulama"))
            } footer: {
                if !blank(product.repo) && product.repoPath == nil {
                    Text(L("Depoyu sahip/depo diye ya da GitHub adresiyle yaz.", "Type the repository as owner/repo or its GitHub address."))
                        .foregroundStyle(Theme.warning.mark)
                } else {
                    Text(L("Ürün sayfası bunlarla GitHub'ın sayfalarını ve App Store Connect'i açar.",
                           "The product's page opens its GitHub pages and App Store Connect with these."))
                }
            }
        }
        .onAppear { if let saved = store.product(id, in: company) { product = saved } }
    }
}

private struct LinkSheet: View {
    let company: UUID
    let id: UUID?
    @State private var link = CompanyLink(title: "", url: "")
    private let store = CompanyStore.shared

    var body: some View {
        KomutaSheet(title: id == nil ? L("Yeni bağlantı", "New link") : L("Bağlantıyı düzenle", "Edit link"), height: 250,
                    canSave: !blank(link.title) && link.address != nil,
                    delete: id.map { id in { store.change(company) { $0.links.removeAll { $0.id == id } } } },
                    save: {
                        let edited = link
                        store.change(company) { company in
                            if let index = company.links.firstIndex(where: { $0.id == edited.id }) { company.links[index] = edited } else { company.links.append(edited) }
                        }
                    }) {
            TextField(L("Ad", "Name"), text: $link.title, prompt: Text(L("Banka, e-Devlet, GİB…", "Bank, tax office portal…")))
            TextField(L("Adres", "Address"), text: $link.url, prompt: Text(verbatim: "https://"))
        }
        .onAppear { if let id, let saved = store.company(company)?.links.first(where: { $0.id == id }) { link = saved } }
    }
}

private struct PersonSheet: View {
    let company: UUID
    let id: UUID?
    @State private var person = CompanyPerson(name: "")
    private let store = CompanyStore.shared

    var body: some View {
        KomutaSheet(title: id == nil ? L("Yeni kişi", "New person") : L("Kişiyi düzenle", "Edit person"), height: 330,
                    canSave: !blank(person.name),
                    delete: id.map { id in { store.change(company) { $0.people.removeAll { $0.id == id } } } },
                    save: {
                        let edited = person
                        store.change(company) { company in
                            if let index = company.people.firstIndex(where: { $0.id == edited.id }) { company.people[index] = edited } else { company.people.append(edited) }
                        }
                    }) {
            TextField(L("Ad", "Name"), text: $person.name)
            TextField(L("Görevi", "Role"), text: $person.role, prompt: Text(L("Mali müşavir, avukat, ortak…", "Accountant, lawyer, partner…")))
            TextField(L("Telefon", "Phone"), text: $person.phone)
            TextField(L("E-posta", "Email"), text: $person.email)
        }
        .onAppear { if let id, let saved = store.company(company)?.people.first(where: { $0.id == id }) { person = saved } }
    }
}

private struct TaskSheet: View {
    let company: UUID
    let id: UUID
    @State private var task = CompanyTask(title: "")
    @State private var hasDate = false
    @State private var date = Date()
    private let store = CompanyStore.shared

    var body: some View {
        KomutaSheet(title: L("Yapılacak", "To do"), height: 260, canSave: !blank(task.title),
                    delete: { store.change(company) { $0.tasks.removeAll { $0.id == id } } }, save: {
            var edited = task
            edited.due = hasDate ? date : nil
            store.change(company) { company in
                if let index = company.tasks.firstIndex(where: { $0.id == edited.id }) { company.tasks[index] = edited }
            }
        }) {
            TextField(L("Ne yapılacak", "What to do"), text: $task.title)
            Toggle(L("Son tarihi var", "Has a due date"), isOn: $hasDate)
            if hasDate {
                DatePicker(L("Son tarih", "Due"), selection: $date, displayedComponents: .date)
            }
        }
        .onAppear {
            guard let saved = store.company(company)?.tasks.first(where: { $0.id == id }) else { return }
            task = saved
            hasDate = saved.due != nil
            date = saved.due ?? Date()
        }
    }
}

private struct ExpirySheet: View {
    let company: UUID
    let file: String
    @State private var date = Date()
    @State private var existing = false
    private let store = CompanyStore.shared

    var body: some View {
        KomutaSheet(title: L("Son geçerlilik tarihi", "Expiry date"), height: 230,
                    delete: existing ? { store.change(company) { $0.expiries[file] = nil } } : nil,
                    save: {
                        let chosen = date
                        store.change(company) { $0.expiries[file] = chosen }
                    }) {
            LabeledContent(L("Belge", "Document")) { Text(verbatim: file).lineLimit(1) }
            DatePicker(L("Bitiyor", "Runs out"), selection: $date, displayedComponents: .date)
        }
        .onAppear {
            if let saved = store.company(company)?.expiries[file] {
                date = saved
                existing = true
            }
        }
    }
}

/// Adding or changing one of a company's facts: the card it sits in, what it's called and its value.
struct CompanyFactSheet: View {
    let company: UUID
    let edit: KomutaCompanyPage.FactEdit
    @State private var fact = CompanyFact(kind: .registry, label: "", value: "")
    private let store = CompanyStore.shared

    var body: some View {
        let groups = (store.company(company)?.factGroups(fact.kind).map(\.group) ?? []).filter { !$0.isEmpty }
        KomutaSheet(title: edit.isNew ? L("Yeni bilgi", "New detail") : L("Bilgiyi düzenle", "Edit detail"), height: 330,
                    canSave: !blank(fact.label) && !blank(fact.value),
                    delete: edit.isNew ? nil : { store.change(company) { $0.facts.removeAll { $0.id == edit.fact.id } } },
                    save: {
                        var edited = fact
                        edited.group = edited.group.trimmingCharacters(in: .whitespaces)
                        edited.label = edited.label.trimmingCharacters(in: .whitespaces)
                        edited.value = edited.value.trimmingCharacters(in: .whitespacesAndNewlines)
                        store.change(company) { company in
                            if let index = company.facts.firstIndex(where: { $0.id == edited.id }) { company.facts[index] = edited } else { company.facts.append(edited) }
                        }
                    }) {
            Section {
                Picker(L("Sekme", "Tab"), selection: $fact.kind) {
                    ForEach(CompanyFact.Kind.allCases, id: \.self) { Text(verbatim: $0.title).tag($0) }
                }
                HStack {
                    TextField(L("Grup", "Group"), text: $fact.group, prompt: Text(L("boş: sekmenin kendi kartı", "empty: the tab's own card")))
                    if !groups.isEmpty {
                        Menu {
                            ForEach(groups, id: \.self) { group in Button(group) { fact.group = group } }
                        } label: { Image(systemName: "chevron.down") }
                        .menuStyle(.borderlessButton)
                        .menuIndicator(.hidden)
                        .fixedSize()
                    }
                }
            }
            Section {
                TextField(L("Ad", "Name"), text: $fact.label, prompt: Text(L("SWIFT, Team ID, Sicil no…", "SWIFT, Team ID, registry no…")))
                TextField(L("Değer", "Value"), text: $fact.value, axis: .vertical)
            }
        }
        .onAppear { fact = edit.fact }
    }
}

/// A whole card of facts at once: a bank account with its own form (IBAN checked and spaced, the bank named from a
/// Turkish IBAN), or an account picked from a few ready shapes (Apple Developer, D-U-N-S, a domain…), each line a name
/// and a value.
struct CompanyFactGroupSheet: View {
    let company: UUID
    let edit: KomutaCompanyPage.GroupEdit
    private let store = CompanyStore.shared

    private struct Line: Identifiable, Hashable {
        var id = UUID()
        var label: String
        var value: String
    }

    @State private var name = ""
    @State private var bank = ""
    @State private var currency = "TRY"
    @State private var iban = ""
    @State private var lines: [Line] = []

    private static let currencies = ["TRY", "USD", "EUR", "GBP", "AED"]
    private static let bankLines = ["SWIFT/BIC", L("Hesap sahibi", "Account holder"), L("Şube", "Branch"), L("Hesap no", "Account no"), L("Müşteri no", "Customer no")]

    /// Ready shapes for an account card: its name and the lines it usually has.
    private static let templates: [(name: String, lines: [String])] = [
        ("Apple Developer", ["Team ID", L("Apple hesabı", "Apple account"), "Enrollment ID", L("Yenileme", "Renews")]),
        ("Google Play", [L("Geliştirici hesabı ID", "Developer account ID"), L("E-posta", "Email")]),
        ("D-U-N-S", [L("Numara", "Number")]),
        ("Paddle", ["Vendor ID", L("E-posta", "Email")]),
        ("Stripe", [L("Hesap ID", "Account ID"), L("E-posta", "Email")]),
        (L("Alan adı", "Domain"), [L("Alan adı", "Domain"), L("Kayıt firması", "Registrar"), L("Bitiş", "Expires")]),
        (L("İletişim", "Contact"), [L("E-posta", "Email"), L("Telefon", "Phone")]),
    ]

    private var isBank: Bool { edit.kind == .bank }
    private var groupName: String {
        isBank ? [bank.trimmingCharacters(in: .whitespaces), currency].filter { !$0.isEmpty }.joined(separator: " · ") : name.trimmingCharacters(in: .whitespaces)
    }
    private var canSave: Bool {
        if isBank { return !blank(bank) && (IBAN.isValid(iban) || (blank(iban) && lines.contains { !blank($0.value) })) }
        return !blank(name) && lines.contains { !blank($0.label) && !blank($0.value) }
    }

    var body: some View {
        KomutaSheet(title: title, height: 560, canSave: canSave, delete: edit.group == nil ? nil : { remove() }, save: save) {
            if isBank {
                Section {
                    TextField(L("Banka", "Bank"), text: $bank, prompt: Text(verbatim: "Akbank, Wio…"))
                    Picker(L("Para birimi", "Currency"), selection: $currency) {
                        ForEach(Self.currencies + (Self.currencies.contains(currency) ? [] : [currency]), id: \.self) { Text(verbatim: $0).tag($0) }
                    }
                    TextField("IBAN", text: $iban, prompt: Text(verbatim: "TR00 0000 0000 0000 0000 0000 00"))
                        .font(Theme.body.monospacedDigit())
                        .onChange(of: iban) { _, value in
                            let spaced = IBAN.spaced(value)
                            if spaced != value { iban = spaced }
                            if blank(bank), let found = IBAN.turkishBank(value) { bank = found }
                        }
                } footer: {
                    if !blank(iban) {
                        Text(IBAN.isValid(iban) ? L("IBAN doğru", "The IBAN checks out") : L("Bu IBAN'ın kontrol hanesi tutmuyor", "This IBAN's check digits don't match"))
                            .foregroundStyle(IBAN.isValid(iban) ? Theme.textMuted : Theme.danger)
                    }
                }
            } else {
                Section {
                    TextField(L("Kartın adı", "Card name"), text: $name, prompt: Text(L("Apple Developer, Paddle…", "Apple Developer, Paddle…")))
                    if edit.group == nil && edit.kind == .account {
                        Picker(L("Hazır şablon", "Template"), selection: Binding(get: { "" }, set: { apply($0) })) {
                            Text(L("Seç…", "Choose…")).tag("")
                            ForEach(Self.templates, id: \.name) { Text(verbatim: $0.name).tag($0.name) }
                        }
                    }
                }
            }
            Section {
                ForEach($lines) { $line in
                    HStack(spacing: Theme.Spacing.s) {
                        TextField(L("Ad", "Name"), text: $line.label).frame(width: 140)
                        TextField(L("Değer", "Value"), text: $line.value)
                        Button { lines.removeAll { $0.id == line.id } } label: { Image(systemName: "minus.circle") }
                            .buttonStyle(.borderless)
                            .help(L("Satırı sil", "Remove the line"))
                    }
                    .labelsHidden()
                }
                Button { lines.append(Line(label: "", value: "")) } label: { Label(L("Satır ekle", "Add a line"), systemImage: "plus") }
                    .buttonStyle(.borderless)
            } header: {
                Text(isBank ? L("Diğer bilgiler", "More") : L("Bilgiler", "Details"))
            } footer: {
                Text(L("Boş bırakılan satırlar kaydedilmez. Her değer şirket sayfasında tek tıkla kopyalanır.",
                       "Empty lines aren't saved. Each value is copied with one click on the company's page."))
            }
        }
        .onAppear(perform: load)
    }

    private var title: String {
        switch (edit.kind, edit.group == nil) {
        case (.bank, true): L("Banka hesabı ekle", "Add a bank account")
        case (.bank, false): L("Banka hesabını düzenle", "Edit the bank account")
        case (_, true): L("Yeni kart", "New card")
        case (_, false): L("Kartı düzenle", "Edit the card")
        }
    }

    private func apply(_ template: String) {
        guard let found = Self.templates.first(where: { $0.name == template }) else { return }
        if blank(name) { name = found.name }
        let filled = lines.filter { !blank($0.value) }
        lines = filled + found.lines.filter { label in !filled.contains { $0.label == label } }.map { Line(label: $0, value: "") }
    }

    private func load() {
        let existing = edit.group.flatMap { group in store.company(company)?.facts.filter { $0.kind == edit.kind && $0.group == group } } ?? []
        var rest = existing.map { Line(id: $0.id, label: $0.label, value: $0.value) }
        if isBank {
            if let group = edit.group {
                let parts = group.components(separatedBy: " · ")
                bank = parts.first ?? group
                if parts.count > 1 { currency = parts[1] }
            }
            if let index = rest.firstIndex(where: { $0.label.uppercased() == "IBAN" }) {
                iban = IBAN.spaced(rest[index].value)
                rest.remove(at: index)
            }
            if edit.group == nil {
                rest = Self.bankLines.map { Line(label: $0, value: "") }
            }
        } else {
            name = edit.group ?? ""
            if rest.isEmpty { rest = [Line(label: "", value: "")] }
        }
        lines = rest
    }

    private func save() {
        var facts: [CompanyFact] = []
        let group = groupName
        if isBank, !blank(iban) { facts.append(CompanyFact(kind: .bank, group: group, label: "IBAN", value: IBAN.spaced(iban))) }
        for line in lines where !blank(line.label) && !blank(line.value) {
            facts.append(CompanyFact(id: line.id, kind: edit.kind, group: group,
                                     label: line.label.trimmingCharacters(in: .whitespaces), value: line.value.trimmingCharacters(in: .whitespacesAndNewlines)))
        }
        let old = edit.group
        let kind = edit.kind
        store.change(company) { company in
            let at = old.flatMap { group in company.facts.firstIndex { $0.kind == kind && $0.group == group } } ?? company.facts.endIndex
            if let old { company.facts.removeAll { $0.kind == kind && $0.group == old } }
            company.facts.insert(contentsOf: facts, at: min(at, company.facts.endIndex))
        }
    }

    private func remove() {
        guard let old = edit.group else { return }
        let kind = edit.kind
        store.change(company) { $0.facts.removeAll { $0.kind == kind && $0.group == old } }
    }
}

/// Checking and spacing IBANs.
enum IBAN {
    /// The letters and digits alone, upper-cased.
    static func compact(_ text: String) -> String { text.uppercased().filter { $0.isLetter || $0.isNumber } }

    /// In groups of four, the way banks print it.
    static func spaced(_ text: String) -> String {
        let clean = compact(text)
        guard !clean.isEmpty else { return text.trimmingCharacters(in: .whitespaces).isEmpty ? "" : text }
        return stride(from: 0, to: clean.count, by: 4).map { start -> String in
            let from = clean.index(clean.startIndex, offsetBy: start)
            let to = clean.index(from, offsetBy: min(4, clean.count - start))
            return String(clean[from..<to])
        }.joined(separator: " ")
    }

    /// The ISO 13616 check (mod 97 = 1).
    static func isValid(_ text: String) -> Bool {
        let clean = compact(text)
        guard clean.count >= 15, clean.count <= 34, clean.prefix(2).allSatisfy(\.isLetter) else { return false }
        let moved = clean.dropFirst(4) + clean.prefix(4)
        var remainder = 0
        for character in moved {
            let digits: String
            if let digit = character.wholeNumberValue { digits = String(digit) } else if let ascii = character.asciiValue { digits = String(Int(ascii) - 55) } else { return false }
            for digit in digits { remainder = (remainder * 10 + Int(String(digit))!) % 97 }
        }
        return remainder == 1
    }

    /// The bank's name from a Turkish IBAN's bank code, for the common ones.
    static func turkishBank(_ text: String) -> String? {
        let clean = compact(text)
        guard clean.hasPrefix("TR"), clean.count >= 9 else { return nil }
        let code = String(clean.dropFirst(4).prefix(5))
        let banks = ["00010": "Ziraat Bankası", "00012": "Halkbank", "00015": "VakıfBank", "00032": "TEB", "00046": "Akbank", "00059": "Şekerbank",
                     "00062": "Garanti BBVA", "00064": "İş Bankası", "00067": "Yapı Kredi", "00099": "ING", "00111": "QNB", "00123": "HSBC",
                     "00134": "DenizBank", "00135": "Anadolubank", "00146": "Odeabank", "00203": "Albaraka Türk", "00205": "Kuveyt Türk",
                     "00206": "Türkiye Finans", "00209": "Ziraat Katılım", "00210": "Vakıf Katılım"]
        return banks[code]
    }
}
