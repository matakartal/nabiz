// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import SwiftUI

/// Settings → Komuta: opening it, the Dock icon and the morning, and where the companies are kept.
struct KomutaSettingsPage: View {
    @AppStorage(Prefs.komutaDock) private var dock = true
    @AppStorage(Prefs.komutaMorning) private var morning = false
    @AppStorage(Prefs.komutaBrief) private var brief = true
    @AppStorage(Prefs.komutaBriefModel) private var briefModel = true
    @AppStorage(Prefs.komutaWeekly) private var weekly = false

    var body: some View {
        Form {
            Section {} header: { PageHeader(page: .komuta) }
            SettingsSection("komuta.main") {
                HStack {
                    Text(L("Genel bakış, sohbet, hayat, şirketler, Mac ve para", "Overview, chat, life, companies, the Mac and money"))
                    Spacer()
                    Button(L("Komuta'yı aç", "Open Komuta")) { KomutaWindow.show(.overview) }
                }
            } footer: {
                Footnote(L("Panelin altındaki dört kareli düğme, menü çubuğu simgesinin sağ tık menüsü ve başlatıcıda \"komuta\" da açar.",
                           "The four-squares button at the bottom of the panel, the menu bar icon's right-click menu and \"komuta\" in the launcher open it too."))
            }
            SettingsSection("komuta.open") {
                Toggle(L("Dock simgesi Komuta'yı açsın", "The Dock icon opens Komuta"), isOn: $dock)
                Toggle(L("Her sabah kendiliğinden aç", "Open on its own each morning"), isOn: $morning)
            } footer: {
                Footnote(L("Dock simgesi, Genel'de \"Dock'ta göster\" açıkken görünür; kapalıysa simgeye tıklamak paneli açar. Sabah: saat 5'ten sonra Mac'i ilk açtığında, uyandırdığında ya da kilidini açtığında, günde bir kez.",
                           "The Dock icon shows while \"Show in Dock\" is on in General; with this off, clicking it opens the panel. Morning: the first time after 5 a.m. you start, wake or unlock the Mac, once a day."))
            }
            SettingsSection("komuta.brief") {
                Toggle(L("Genel bakışta günün özeti", "The day's brief on the overview"), isOn: $brief)
                Toggle(L("Apple'ın cihaz içi modeliyle yaz", "Written up by Apple's on-device model"), isOn: $briefModel)
                    .disabled(!brief)
                Toggle(L("Pazar akşamı haftalık raporu bildir", "Tell me on Sunday evening the weekly report is ready"), isOn: $weekly)
                    .onChange(of: weekly) { KomutaWeeklyReminder.update() }
            } footer: {
                Footnote(L("Özet; toplantılar, yaklaşan işler, alışkanlıklar, okuma ve Mac'ten kurulur. Cihaz içi model yoksa ya da kapalıysa olduğu gibi gösterilir; başka hiçbir modele gönderilmez.",
                           "The brief is built from meetings, what's due, habits, reading and the Mac. Without the on-device model (or with it off) it shows as it is; it's never sent to any other model."))
            }
            SettingsSection("komuta.companies") {
                HStack {
                    Text(L("Şirketlerin ve ürünlerin", "Your companies and products"))
                    Spacer()
                    Button(L("Şirket ekle…", "Add a company…")) {
                        KomutaWindow.show(.companies)
                        KomutaWindow.state.editing = .newCompany
                    }
                }
            } footer: {
                Footnote(L("Künye, kişiler, kararlar ve yapılacaklar bu Mac'te, Keychain'deki anahtarla şifreli durur. Belgeler kendi klasörlerinde kalır; Komuta onları yalnızca listeler.",
                           "Details, people, decisions and work stay on this Mac, encrypted with a key in your Keychain. Documents stay in their own folders; Komuta only lists them."))
            }
        }
        .formStyle(.grouped)
    }
}
