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
            CompanySheet(id: id)
        case .newProduct(let company):
            NameSheet(title: L("Yeni ürün", "New product"), placeholder: L("Ürünün adı (uygulama, site…)", "The product's name (an app, a site…)")) { name in
                let product = store.addProduct(name, to: company)
                state.go(.product(company, product.id))
            }
        case .product(let company, let id):
            ProductSheet(company: company, id: id)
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
private struct KomutaSheet<Content: View>: View {
    let title: String
    var height: CGFloat = 320
    var canSave = true
    var delete: (() -> Void)?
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
            HStack(spacing: Theme.Spacing.s) {
                if let delete {
                    Button(L("Sil", "Delete"), role: .destructive) {
                        delete()
                        dismiss()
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
    @State private var company = Company(name: "")
    private let store = CompanyStore.shared

    var body: some View {
        KomutaSheet(title: L("Şirketi düzenle", "Edit company"), height: 600, canSave: !blank(company.name), save: {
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
            } header: {
                Text(L("Künye", "Details"))
            } footer: {
                Text(L("Bu Mac'te şifreli durur; şirket sayfasında tek tıkla kopyalanır.", "Kept encrypted on this Mac; copied with one click on the company's page."))
            }
            Section {
                TextField(L("Takvimde aranacak kelime", "Word to look for in the calendar"), text: $company.meetingWord,
                          prompt: Text(verbatim: company.name))
            } header: {
                Text(L("Toplantılar", "Meetings"))
            } footer: {
                Text(L("Başlığında bu kelime geçen takvim etkinlikleri şirketin toplantısı sayılır.",
                       "Calendar events with this word in their title count as the company's meetings."))
            }
        }
        .onAppear { if let saved = store.company(id) { company = saved } }
    }
}

private struct ProductSheet: View {
    let company: UUID
    let id: UUID
    @State private var product = CompanyProduct(name: "")
    private let store = CompanyStore.shared

    var body: some View {
        KomutaSheet(title: L("Ürünü düzenle", "Edit product"), height: 400, canSave: !blank(product.name), save: {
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
                Text(L("App Store ve GitHub verileri sıradaki adımda bunlarla bağlanacak.", "App Store and GitHub data will be linked with these in the next step."))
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
        KomutaSheet(title: L("Yapılacak", "To do"), height: 260, canSave: !blank(task.title), save: {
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
