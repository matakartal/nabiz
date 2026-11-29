// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import SwiftUI

/// Settings → Panel → Bottom line: which readings take turns at the bottom of the panel, and how fast.
struct FooterSettingsSection: View {
    @AppStorage(Prefs.footerRotate) private var rotate = true
    @AppStorage(Prefs.footerSeconds) private var seconds = 6
    @AppStorage(Prefs.footerOff) private var off = ""
    @AppStorage(Prefs.footerCities) private var cities = ""

    var body: some View {
        SettingsSection("panel.footer") {
            Toggle(L("Satırlar sırayla dönsün", "Lines take turns"), isOn: $rotate)
            Picker(L("Her satır", "Each line"), selection: $seconds) {
                Text(L("4 saniye", "4 seconds")).tag(4)
                Text(L("6 saniye", "6 seconds")).tag(6)
                Text(L("10 saniye", "10 seconds")).tag(10)
            }
            .disabled(!rotate)
            ForEach(FooterLine.allCases) { line in
                Toggle(isOn: Binding(get: { !offSet.contains(line.rawValue) }, set: { FooterLine.set(line, on: $0) })) {
                    Label {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(verbatim: line.title)
                            Text(verbatim: line.example).font(Theme.small).foregroundStyle(Theme.textMuted)
                        }
                    } icon: {
                        Image(systemName: line.symbol)
                    }
                }
                if line == .clock && !offSet.contains(line.rawValue) { cityPicker }
            }
        } header: {
            SectionTitle(L("Alt satır", "Bottom line"))
        } footer: {
            Footnote(L("Panelin altındaki satır bunları sırayla gösterir. Üstüne gelince durur, tıklayınca ilgili yeri açar ya da sonrakine geçer. Yaklaşan toplantı ve biten pil beklemeden öne çıkar.",
                       "The line at the bottom of the panel shows these in turn. It stops while you point at it; a click opens what it's about or moves on. A meeting about to start and a nearly empty battery come first."))
        }
    }

    private var offSet: Set<String> { Set(off.split(separator: ",").map(String.init)) }

    private var chosen: [String] { cities.split(separator: ",").map(String.init) }

    /// Up to three cities, each removable, and a menu to add one.
    @ViewBuilder private var cityPicker: some View {
        ForEach(chosen, id: \.self) { id in
            HStack {
                Text(verbatim: WorldCity.name(id))
                Spacer()
                Button(L("Kaldır", "Remove")) { WorldCity.set(chosen.filter { $0 != id }) }
                    .buttonStyle(.borderless)
            }
            .padding(.leading, Theme.Spacing.xl)
        }
        if chosen.count < 3 {
            Menu(L("Şehir ekle…", "Add a city…")) {
                ForEach(WorldCity.all.filter { !chosen.contains($0.id) }, id: \.id) { city in
                    Button(L(city.tr, city.en)) { WorldCity.set(chosen + [city.id]) }
                }
            }
            .padding(.leading, Theme.Spacing.xl)
        }
    }
}
