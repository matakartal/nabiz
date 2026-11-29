// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Settings → Appearance: a live preview, themes, the accent, the app icon, and how each part of Nabız looks.
struct AppearancePage: View {
    @AppStorage(Prefs.accentColor) private var accent = "green"
    @AppStorage(Prefs.customAccent) private var customHex = "#1DB954"
    @AppStorage(Prefs.wallpaperAccent) private var wallpaperHex = ""
    @AppStorage(Prefs.panelStyle) private var style = "material"
    @AppStorage(Prefs.panelOpacity) private var opacity = 0.0
    @AppStorage(Prefs.panelWidth) private var width = 320
    @AppStorage(Prefs.textSize) private var textSize = "normal"
    @AppStorage(Prefs.fontDesign) private var fontDesign = "standard"
    @AppStorage(Prefs.density) private var density = "normal"
    @AppStorage(Prefs.meterStyle) private var meterStyle = "thin"
    @AppStorage(Prefs.appearanceMode) private var mode = "system"
    @AppStorage(Prefs.barColors) private var barColors = false
    @AppStorage(Prefs.barAnimate) private var barAnimate = true
    @AppStorage(Prefs.appIconStyle) private var iconStyle = "classic"

    var body: some View {
        Form {
            Section {} header: { PageHeader(page: .appearance) }
            SettingsSection("appearance.preview") {
                AppearancePreview()
            } header: {
                SectionTitle(L("Önizleme", "Preview"))
            }
            ThemesSection()
            accentSection
            iconSection
            SettingsSection("appearance.theme", title: L("Tema", "Theme")) {
                Picker(L("Görünüm", "Appearance"), selection: $mode) {
                    Text(L("Sistem", "System")).tag("system")
                    Text(L("Açık", "Light")).tag("light")
                    Text(L("Koyu", "Dark")).tag("dark")
                }
                .pickerStyle(.segmented)
                Picker(L("Arka plan", "Background"), selection: $style) {
                    Text(L("Buzlu cam", "Frosted")).tag("material")
                    Text(L("Opak", "Opaque")).tag("opaque")
                }
                .pickerStyle(.segmented)
                if style == "material" {
                    LabeledContent(L("Doluluk", "Fill")) {
                        HStack(spacing: Theme.Spacing.m) {
                            Slider(value: $opacity, in: 0...0.9, step: 0.05).frame(maxWidth: 200)
                                .accessibilityValue(Text(verbatim: Format.percent(opacity)))
                            Text(verbatim: Format.percent(opacity)).font(Theme.small).monospacedDigit().foregroundStyle(Theme.textMuted)
                                .frame(width: Theme.limitPercentColumn, alignment: .trailing)
                        }
                    }
                }
            }
            SettingsSection("appearance.text", title: L("Yazı", "Text")) {
                Picker(L("Yazı tipi", "Typeface"), selection: $fontDesign) {
                    Text(L("Standart", "Standard")).tag("standard")
                    Text(L("Yuvarlak", "Rounded")).font(.system(.body, design: .rounded)).tag("rounded")
                    Text(L("Eşit aralıklı", "Monospaced")).font(.system(.body, design: .monospaced)).tag("mono")
                }
                .pickerStyle(.segmented)
                Picker(L("Yazı boyutu", "Text size"), selection: $textSize) {
                    Text(L("Normal", "Normal")).tag("normal")
                    Text(L("Büyük", "Large")).tag("large")
                }
                .pickerStyle(.segmented)
            }
            SettingsSection("appearance.panel", title: L("Panel", "Panel")) {
                Picker(L("Genişlik", "Width"), selection: $width) {
                    Text(L("Dar", "Narrow")).tag(300)
                    Text(L("Normal", "Normal")).tag(320)
                    Text(L("Geniş", "Wide")).tag(360)
                }
                .pickerStyle(.segmented)
                Picker(L("Satırlar", "Rows"), selection: $density) {
                    Text(L("Sıkı", "Compact")).tag("compact")
                    Text(L("Normal", "Normal")).tag("normal")
                    Text(L("Ferah", "Roomy")).tag("roomy")
                }
                .pickerStyle(.segmented)
                Picker(L("Çubuklar", "Bars"), selection: $meterStyle) {
                    Text(L("İnce", "Thin")).tag("thin")
                    Text(L("Kalın", "Thick")).tag("thick")
                }
                .pickerStyle(.segmented)
            }
            WindowsSection()
            ThemeScheduleSection()
            SettingsSection("appearance.menuBar") {
                Toggle(L("Değerleri renklendir", "Colour the values"), isOn: $barColors)
                Toggle(L("Değişen rakamları kaydır", "Roll changing digits"), isOn: $barAnimate)
            } header: {
                SectionTitle(L("Menü çubuğu", "Menu bar"))
            } footer: {
                Footnote(L("Dikkat isteyen değer turuncu ya da kırmızı olur (yoğun CPU, sıkışık bellek, azalan pil, biten AI limiti); bol kalan AI limiti yeşil, piyasalar yükselişte yeşil, düşüşte kırmızı. Her şey yolundaysa menü çubuğu sade kalır. Simge biçimi, sıra ve etiketler Menü çubuğu sayfasında.",
                           "A value that needs attention turns orange or red (busy CPU, tight memory, low battery, an AI limit running out); an AI limit with plenty left is green, markets go green when up and red when down. When all is well the menu bar stays plain. The icon style, order and labels are on the Menu Bar page."))
            }
            SettingsSection("appearance.reset") {
                Button(L("Görünümü sıfırla", "Reset appearance")) {
                    let keys = ThemePreset.keys + [Prefs.barColors, Prefs.barAnimate, Prefs.themeAuto, Prefs.themeFocus, Prefs.themeAutoLast,
                                                   Prefs.chatTextSize, Prefs.noteTextSize, Prefs.chatBackground, Prefs.noteBackground,
                                                   Prefs.launcherBackground]
                    for key in keys { UserDefaults.standard.removeObject(forKey: key) }
                }
            } footer: {
                Footnote(L("Kaydettiğin temalar silinmez.", "Your saved themes stay."))
            }
        }
        .formStyle(.grouped)
    }

    private var accentSection: some View {
        SettingsSection("appearance.accent") {
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(Theme.settingsIcon + Theme.Spacing.s), spacing: Theme.Spacing.s),
                                     count: 9), alignment: .leading, spacing: Theme.Spacing.s) {
                ForEach(AccentChoice.swatches) { Swatch(choice: $0, selected: accent == $0.rawValue) { accent = $0.rawValue } }
            }
            .padding(.vertical, Theme.Spacing.xs)
            LabeledContent(L("Sistemin vurgu rengi", "System accent colour")) {
                Swatch(choice: .system, selected: accent == AccentChoice.system.rawValue) { accent = $0.rawValue }
            }
            LabeledContent(L("Duvar kağıdından", "From the wallpaper")) {
                Swatch(choice: .wallpaper, selected: accent == AccentChoice.wallpaper.rawValue) {
                    accent = $0.rawValue
                    WallpaperAccent.refresh()
                }
                .id(wallpaperHex)
            }
            LabeledContent(L("Kendi rengin", "Your own colour")) {
                HStack(spacing: Theme.Spacing.m) {
                    if accent == AccentChoice.custom.rawValue {
                        Text(verbatim: customHex.uppercased()).font(Theme.small).monospacedDigit().foregroundStyle(Theme.textMuted)
                    }
                    ColorPicker("", selection: customBinding, supportsOpacity: false).labelsHidden()
                }
            }
        } header: {
            SectionTitle(L("Vurgu rengi", "Accent colour"))
        } footer: {
            Footnote(customWasAdjusted
                ? L("Seçtiğin renk yazılarda okunabilsin diye biraz koyulaştırıldı ya da açıldı. Turuncu ve kırmızı uyarılar için ayrıldı.",
                    "Your colour is made a little darker or lighter in text so it stays readable. Orange and red are kept for warnings.")
                : L("Göstergeler, düğmeler, açık araçlar, başlatıcı, grafikler ve uygulama simgesi bu rengi alır. Duvar kağıdından seçince masaüstün değiştikçe renk de değişir. Turuncu ve kırmızı uyarılar için ayrıldı.",
                    "Meters, buttons, active tools, the launcher, charts and the app icon take this colour. From the wallpaper, it changes when your desktop picture does. Orange and red are kept for warnings."))
        }
    }

    /// True when the picked colour is drawn a little differently so text stays readable.
    private var customWasAdjusted: Bool {
        let hex = accent == AccentChoice.custom.rawValue ? customHex : accent == AccentChoice.wallpaper.rawValue ? wallpaperHex : ""
        return Theme.RGBA(hex: hex).map { !Readable.isReadable($0) } ?? false
    }

    private var iconSection: some View {
        SettingsSection("appearance.icon") {
            HStack(spacing: Theme.Spacing.l) {
                ForEach(AppIconStyle.allCases) { style in
                    IconChoice(style: style, selected: iconStyle == style.rawValue) { iconStyle = style.rawValue }
                }
            }
            .padding(.vertical, Theme.Spacing.xs)
        } header: {
            SectionTitle(L("Uygulama simgesi", "App icon"))
        } footer: {
            Footnote(L("Simge vurgu rengini alır; Dock'ta, uygulama değiştiricide ve Nabız'ın pencerelerinde görünür. Finder kutudaki simgeyi göstermeye devam eder, çünkü onu değiştirmek uygulamanın imzasını bozar.",
                       "The icon takes the accent colour and shows in the Dock, the app switcher and Nabız's windows. Finder keeps showing the original one, because changing it would break the app's signature."))
        }
    }

    /// The colour well: picking a colour also makes it the accent.
    private var customBinding: Binding<Color> {
        Binding(get: { Color(hex: customHex) ?? Palette.green.fill }, set: { color in
            guard let rgba = Theme.RGBA(NSColor(color)) else { return }
            customHex = rgba.hexString
            accent = AccentChoice.custom.rawValue
        })
    }
}

/// One icon style: the icon as it would look, ticked when chosen.
private struct IconChoice: View {
    let style: AppIconStyle
    let selected: Bool
    let pick: () -> Void
    @AppStorage(Prefs.accentColor) private var accent = "green"
    @AppStorage(Prefs.customAccent) private var customAccent = "#1DB954"
    @AppStorage(Prefs.wallpaperAccent) private var wallpaperAccent = ""

    var body: some View {
        Button(action: pick) {
            VStack(spacing: Theme.Spacing.xs) {
                Image(nsImage: AppIconArt.image(style: style, accent: AppIconArt.accentShades()))
                    .resizable()
                    .frame(width: Theme.settingsHeaderIcon + Theme.Spacing.m, height: Theme.settingsHeaderIcon + Theme.Spacing.m)
                    .id("\(accent)-\(customAccent)-\(wallpaperAccent)")
                    .padding(Theme.Spacing.xs)
                    .background(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
                        .strokeBorder(selected ? Theme.accent : .clear, lineWidth: 2))
                Text(style.title).font(selected ? Theme.smallStrong : Theme.small)
                    .foregroundStyle(selected ? Theme.text : Theme.textMuted)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(style.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - Themes

/// Ready-made and saved themes, saving the current look, and theme files.
private struct ThemesSection: View {
    // Read so the list re-ticks when any setting a theme covers changes.
    @AppStorage(Prefs.accentColor) private var accent = "green"
    @AppStorage(Prefs.customAccent) private var customAccent = "#1DB954"
    @AppStorage(Prefs.appearanceMode) private var mode = "system"
    @AppStorage(Prefs.panelStyle) private var style = "material"
    @AppStorage(Prefs.panelOpacity) private var opacity = 0.0
    @AppStorage(Prefs.fontDesign) private var fontDesign = "standard"
    @AppStorage(Prefs.textSize) private var textSize = "normal"
    @AppStorage(Prefs.density) private var density = "normal"
    @AppStorage(Prefs.meterStyle) private var meterStyle = "thin"
    @AppStorage(Prefs.panelWidth) private var width = 320
    @AppStorage(Prefs.appIconStyle) private var icon = "classic"
    @AppStorage(Prefs.savedThemes) private var savedData = Data()
    @State private var naming = false
    @State private var newName = ""
    @State private var message: String?

    var body: some View {
        let active = ThemePreset.active?.id
        SettingsSection("appearance.themes") {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Theme.Spacing.s), count: 2), alignment: .leading,
                      spacing: Theme.Spacing.s) {
                ForEach(ThemePreset.all) { theme in
                    ThemeTile(theme: theme, selected: theme.id == active)
                }
            }
            .padding(.vertical, Theme.Spacing.xs)
            .id(savedData)
            HStack(spacing: Theme.Spacing.m) {
                Button(L("Bu görünümü kaydet…", "Save this look…")) {
                    newName = ""
                    naming = true
                }
                Button(L("Dosyaya aktar…", "Export…")) { export(ThemePreset.active ?? ThemePreset.current) }
                Button(L("Dosyadan al…", "Import…")) { importTheme() }
                Spacer()
                if let message { Text(message).font(Theme.small).foregroundStyle(Theme.textMuted).lineLimit(1) }
            }
        } header: {
            SectionTitle(L("Temalar", "Themes"))
        } footer: {
            Footnote(L("Tema renk, arka plan, yazı, satırlar ve simgeyi birlikte değiştirir. Kendi temanı kaydedip dosya olarak paylaşabilirsin; kaydedilenleri sağ tıklayıp silebilir ya da dışa aktarabilirsin.",
                       "A theme changes the colour, background, text, rows and icon together. Save your own and share it as a file; right-click a saved one to delete or export it."))
        }
        .alert(L("Temaya bir ad ver", "Name this theme"), isPresented: $naming) {
            TextField(L("Ad", "Name"), text: $newName)
            Button(L("Kaydet", "Save")) { save() }
            Button(L("Vazgeç", "Cancel"), role: .cancel) {}
        }
    }

    private func save() {
        var theme = ThemePreset.current
        theme.id = "user." + UUID().uuidString
        theme.name = newName
        theme = theme.validated()
        if theme.name.isEmpty { theme.name = L("Benim temam", "My theme") }
        ThemePreset.saved.append(theme)
        message = L("Kaydedildi", "Saved")
    }

    private func export(_ theme: ThemePreset) {
        ThemeFiles.export(theme) { message = $0 }
    }

    private func importTheme() {
        ThemeFiles.importTheme { message = $0 }
    }
}

@MainActor
enum ThemeFiles {
    static var type: UTType { UTType(filenameExtension: ThemePreset.fileExtension, conformingTo: .json) ?? .json }

    static func export(_ theme: ThemePreset, done: @escaping (String) -> Void) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [type]
        let name = theme.name.isEmpty ? L("Nabız teması", "Nabız theme") : theme.name
        panel.nameFieldStringValue = name.replacingOccurrences(of: "/", with: "-") + "." + ThemePreset.fileExtension
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        var named = theme
        named.name = name
        do {
            guard let data = named.fileData() else { throw CocoaError(.fileWriteUnknown) }
            try data.write(to: url, options: .atomic)
            done(L("Dışa aktarıldı", "Exported"))
        } catch {
            done(L("Yazılamadı", "Couldn't save"))
        }
    }

    static func importTheme(done: @escaping (String) -> Void) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [type, .json]
        panel.allowsMultipleSelection = false
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let data = try? Data(contentsOf: url), let theme = ThemePreset.from(fileData: data) else {
            done(L("Bu bir Nabız teması değil", "That isn't a Nabız theme"))
            return
        }
        ThemePreset.saved.append(theme)
        theme.apply()
        done(L("\(theme.name) eklendi", "Added \(theme.name)"))
    }
}

/// One theme: its icon, its name and a tick when it's the look in use. Saved themes can be deleted or exported.
private struct ThemeTile: View {
    let theme: ThemePreset
    let selected: Bool
    @State private var hovering = false

    private var saved: Bool { theme.id.hasPrefix("user.") }

    var body: some View {
        Button { theme.apply() } label: {
            HStack(spacing: Theme.Spacing.s) {
                Image(nsImage: AppIconArt.image(style: AppIconStyle(rawValue: theme.icon) ?? .classic, accent: shades))
                    .resizable()
                    .frame(width: Theme.settingsIcon + Theme.Spacing.s, height: Theme.settingsIcon + Theme.Spacing.s)
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: theme.name).font(Theme.bodyStrong).foregroundStyle(Theme.text).lineLimit(1)
                    Text(summary).font(Theme.small).foregroundStyle(Theme.textMuted).lineLimit(1)
                }
                Spacer(minLength: 0)
                if selected { Image(systemName: "checkmark").font(Theme.smallStrong).foregroundStyle(Theme.accent) }
            }
            .padding(.horizontal, Theme.Spacing.s)
            .padding(.vertical, Theme.Spacing.xs)
            .background(RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous)
                .fill(hovering || selected ? Theme.hover : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(summary)
        .accessibilityLabel(theme.name)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .contextMenu {
            Button(L("Dışa aktar…", "Export…")) { ThemeFiles.export(theme) { _ in } }
            if saved {
                Button(L("Sil", "Delete"), role: .destructive) { ThemePreset.saved.removeAll { $0.id == theme.id } }
            }
        }
    }

    private var shades: (light: Theme.RGBA, dark: Theme.RGBA) {
        if theme.accent == AccentChoice.custom.rawValue, let hex = theme.customAccent, let rgba = Theme.RGBA(hex: hex) {
            return (Readable.adjust(rgba, dark: false), Readable.adjust(rgba, dark: true))
        }
        return AppIconArt.accentShades(AccentChoice(rawValue: theme.accent) ?? .green)
    }

    /// "Indigo · dark · rounded" in a few words.
    private var summary: String {
        let accent = (AccentChoice(rawValue: theme.accent) ?? .green).title
        let mode = switch theme.mode {
        case "light": L("açık", "light")
        case "dark": L("koyu", "dark")
        default: L("sistem", "system")
        }
        let font = switch theme.typeface {
        case "rounded": L("yuvarlak", "rounded")
        case "mono": L("eşit aralıklı", "monospaced")
        default: L("standart", "standard")
        }
        return "\(accent) · \(mode) · \(font)"
    }
}

// MARK: - Windows

/// Text size and background for the AI chat, notes and the launcher, apart from the panel's.
private struct WindowsSection: View {
    @AppStorage(Prefs.chatTextSize) private var chatText = "same"
    @AppStorage(Prefs.noteTextSize) private var noteText = "same"
    @AppStorage(Prefs.chatBackground) private var chatBackground = "same"
    @AppStorage(Prefs.noteBackground) private var noteBackground = "same"
    @AppStorage(Prefs.launcherBackground) private var launcherBackground = "same"

    var body: some View {
        SettingsSection("appearance.windows") {
            sizePicker(L("AI sohbet yazısı", "AI chat text"), $chatText)
            backgroundPicker(L("AI sohbet arka planı", "AI chat background"), $chatBackground)
            sizePicker(L("Not yazısı", "Note text"), $noteText)
            backgroundPicker(L("Not arka planı", "Note background"), $noteBackground)
            backgroundPicker(L("Başlatıcı arka planı", "Launcher background"), $launcherBackground)
        } header: {
            SectionTitle(L("Pencereler", "Windows"))
        } footer: {
            Footnote(L("\"Panel gibi\" yukarıdaki ayarları izler.", "\"Like the panel\" follows the settings above."))
        }
    }

    private func sizePicker(_ title: String, _ value: Binding<String>) -> some View {
        Picker(title, selection: value) {
            Text(L("Panel gibi", "Like the panel")).tag("same")
            Text(L("Normal", "Normal")).tag("normal")
            Text(L("Büyük", "Large")).tag("large")
            Text(L("Daha büyük", "Larger")).tag("larger")
        }
    }

    private func backgroundPicker(_ title: String, _ value: Binding<String>) -> some View {
        Picker(title, selection: value) {
            Text(L("Panel gibi", "Like the panel")).tag("same")
            Text(L("Buzlu cam", "Frosted")).tag("material")
            Text(L("Opak", "Opaque")).tag("opaque")
        }
    }
}

// MARK: - Automatic themes

/// Day and night themes (by the clock or with macOS), and a theme for focus mode.
private struct ThemeScheduleSection: View {
    @AppStorage(Prefs.themeAuto) private var auto = "off"
    @AppStorage(Prefs.themeDay) private var day = "nabiz"
    @AppStorage(Prefs.themeNight) private var night = "night"
    @AppStorage(Prefs.themeDayStart) private var dayStart = 420
    @AppStorage(Prefs.themeNightStart) private var nightStart = 1140
    @AppStorage(Prefs.themeFocus) private var focus = ""
    @AppStorage(Prefs.savedThemes) private var savedData = Data()

    var body: some View {
        SettingsSection("appearance.schedule") {
            Picker(L("Temayı değiştir", "Change the theme"), selection: $auto) {
                Text(L("Hiçbir zaman", "Never")).tag("off")
                Text(L("macOS açık/koyu olunca", "With macOS light/dark")).tag("appearance")
                Text(L("Saatle", "By the clock")).tag("hours")
            }
            if auto != "off" {
                themePicker(L("Gündüz", "Day"), $day)
                if auto == "hours" { timePicker(L("Gündüz başlar", "Day starts"), $dayStart) }
                themePicker(L("Gece", "Night"), $night)
                if auto == "hours" { timePicker(L("Gece başlar", "Night starts"), $nightStart) }
            }
            Picker(L("Odak modunda", "In focus mode"), selection: $focus) {
                Text(L("Değiştirme", "Don't change")).tag("")
                ForEach(ThemePreset.all) { Text(verbatim: $0.name).tag($0.id) }
            }
        } header: {
            SectionTitle(L("Kendiliğinden değişsin", "Change by itself"))
        } footer: {
            Footnote(L("Tema yalnızca geçiş anında değişir; arada elle yaptığın değişiklik bir sonraki geçişe kadar kalır. Odak modu Nabız'ın Odak ve Pomodoro'sudur; bitince, açıksa gündüz/gece teması geri gelir.",
                       "The theme changes only at the switch; anything you change in between stays until the next one. Focus mode is Nabız's Focus and Pomodoro; when it ends, the day/night theme takes over again if it's on."))
        }
        .id(savedData)
    }

    private func themePicker(_ title: String, _ value: Binding<String>) -> some View {
        Picker(title, selection: value) {
            ForEach(ThemePreset.all) { Text(verbatim: $0.name).tag($0.id) }
        }
    }

    /// Minutes since midnight shown as a time.
    private func timePicker(_ title: String, _ minutes: Binding<Int>) -> some View {
        let date = Binding<Date>(
            get: { Calendar.current.date(bySettingHour: minutes.wrappedValue / 60, minute: minutes.wrappedValue % 60, second: 0, of: Date()) ?? Date() },
            set: {
                let parts = Calendar.current.dateComponents([.hour, .minute], from: $0)
                minutes.wrappedValue = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
            })
        return DatePicker(title, selection: date, displayedComponents: .hourAndMinute)
    }
}

// MARK: - Preview

/// A few panel rows drawn with the real components, so every change above shows at once.
struct AppearancePreview: View {
    @AppStorage(Prefs.panelWidth) private var width = 320

    var body: some View {
        HStack {
            Spacer(minLength: 0)
            VStack(spacing: 0) {
                HStack(spacing: Theme.Spacing.s) {
                    AppIconView(size: Theme.headerIcon)
                    Text(verbatim: "Nabız").font(Theme.bodyStrong).foregroundStyle(Theme.text)
                    Spacer(minLength: 0)
                    Text(L("Her şey yolunda", "All good")).font(Theme.small).foregroundStyle(Theme.accent)
                }
                .padding(.horizontal, Theme.menuInset)
                .frame(height: Theme.menuRow)
                PanelDivider()
                SectionHeader(L("Sistem", "System"), summary: "CPU 23%")
                PanelRow(icon: .symbol("cpu"), title: L("İşlemci", "Processor"), subtitle: L("8 çekirdek", "8 cores")) { _ in
                    Value(Format.percent(0.23))
                }
                PanelRow(icon: .symbol("memorychip"), title: L("Bellek", "Memory"), hoverable: true) { hovering in
                    if hovering { InlineButton(L("Boşalt", "Free up")) {} } else { Value(Format.percent(0.64)) }
                }
                MeterBar(value: 0.64, fill: Theme.accent)
                    .padding(.leading, Theme.menuTextInset)
                    .padding(.trailing, Theme.menuInset)
                    .padding(.vertical, Theme.Spacing.xs)
                PanelRow(icon: .symbol("internaldrive"), title: L("Disk", "Disk")) { _ in
                    Value(L("212 GB boş", "212 GB free"))
                }
                PanelRow(icon: .symbol("thermometer.medium"), title: L("Sıcaklık", "Temperature")) { _ in
                    Value(L("Isınıyor", "Warming up"), color: Palette.orange.mark)
                }
            }
            .padding(.vertical, Theme.Spacing.xs)
            .frame(width: Theme.menuPanelWidth)
            .background(MenuMaterial(blending: .withinWindow))
            .appearanceRoot()
            .clipShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).strokeBorder(Theme.hairline))
            .environment(\.panelOpen, true)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(L("Panel önizlemesi", "Panel preview"))
            Spacer(minLength: 0)
        }
        .padding(.vertical, Theme.Spacing.s)
        .id(width)
    }
}
