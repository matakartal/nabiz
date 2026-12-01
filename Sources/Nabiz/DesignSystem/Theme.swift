// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import SwiftUI

/// Kartal UI on macOS: the same tokens as the iOS/Android templates, resolved through AppKit appearances.
/// Near-white / near-black surfaces, one accent, orange only for "running low", red only for alarms.
enum Theme {
    /// The one accent, chosen in Settings → Appearance. Read live: never copy it into a stored constant.
    static var accent: Color { AccentChoice.current.color }
    /// Alarms only: critical memory pressure, a hot Mac.
    static let danger = Color(nsColor: .systemRed)
    /// "Running low": high swap, busy CPU. Bars use `fill`, text uses `mark`.
    static let warning = Palette.orange

    static let surface = dynamic(light: .white(0.985), dark: .white(0.09))
    static let surfaceRaised = dynamic(light: .white(1), dark: .white(0.14))
    static let field = dynamic(light: .white(0.94), dark: .white(0.17))
    static let text = dynamic(light: .white(0.07), dark: .white(0.95))
    static let textMuted = dynamic(light: .white(0.42), dark: .white(0.62))
    static let hairline = dynamic(light: .white(0, alpha: 0.08), dark: .white(1, alpha: 0.10))
    /// Fills on the frosted menu material: a row under the pointer, a graph's track.
    static let hover = dynamic(light: .white(0, alpha: 0.07), dark: .white(1, alpha: 0.10))
    static let track = dynamic(light: .white(0, alpha: 0.05), dark: .white(1, alpha: 0.06))
    /// The reader's highlighters: words you painted while reading, and nothing else. Soft enough to read through in
    /// light and dark.
    static func markerNS(_ color: MarkerColor) -> NSColor {
        switch color {
        case .yellow: dynamicNS(light: RGBA(r: 1, g: 0.85, b: 0.2, a: 0.45), dark: RGBA(r: 0.95, g: 0.75, b: 0.1, a: 0.32))
        case .green: dynamicNS(light: RGBA(r: 0.45, g: 0.85, b: 0.4, a: 0.38), dark: RGBA(r: 0.3, g: 0.75, b: 0.35, a: 0.32))
        case .blue: dynamicNS(light: RGBA(r: 0.4, g: 0.7, b: 1, a: 0.35), dark: RGBA(r: 0.3, g: 0.55, b: 0.95, a: 0.35))
        case .pink: dynamicNS(light: RGBA(r: 1, g: 0.5, b: 0.7, a: 0.35), dark: RGBA(r: 0.9, g: 0.4, b: 0.6, a: 0.35))
        }
    }
    static func marker(_ color: MarkerColor) -> Color { Color(nsColor: markerNS(color)) }
    /// A highlighter colour at full strength, for its swatch.
    static func markerSolid(_ color: MarkerColor) -> Color { Color(nsColor: markerNS(color).withAlphaComponent(1)) }

    // Two sizes and two weights per screen, at macOS menu scale (iOS 16/13 → macOS 13/11).
    // "Large text" in Settings → Appearance adds one point to each; the typeface can be rounded or monospaced.
    private static var bump: CGFloat { UserDefaults.standard.string(forKey: "textSize") == "large" ? 1 : 0 }
    /// The AI chat and notes can have a text size of their own ("same" follows the one above).
    private static func bump(for key: String) -> CGFloat {
        switch UserDefaults.standard.string(forKey: key) {
        case "normal": 0
        case "large": 1
        case "larger": 3
        default: bump
        }
    }
    private static var design: Font.Design {
        switch UserDefaults.standard.string(forKey: "fontDesign") {
        case "rounded": .rounded
        case "mono": .monospaced
        default: .default
        }
    }
    static var title: Font { .system(size: 15 + bump, weight: .semibold, design: design) }
    static var body: Font { .system(size: 13 + bump, weight: .regular, design: design) }
    static var bodyStrong: Font { .system(size: 13 + bump, weight: .semibold, design: design) }
    static var small: Font { .system(size: 11 + bump, weight: .regular, design: design) }
    static var smallStrong: Font { .system(size: 11 + bump, weight: .semibold, design: design) }
    /// Copied text and code shown as it is: body size, always monospaced.
    static var code: Font { .system(size: 13 + bump, weight: .regular, design: .monospaced) }
    /// The launcher's input line, Spotlight-sized.
    static var input: Font { .system(size: 20, weight: .regular, design: design) }
    static var inputStrong: Font { .system(size: 20, weight: .semibold, design: design) }
    /// The AI chat's reading size (13 in the launcher), with "Large text" added; its other sizes scale from it.
    static var chatText: CGFloat { 15 + bump(for: "chatTextSize") }
    static var chatCompactText: CGFloat { 13 + bump }
    /// A size worked out from `chatText` (a heading, a caption), in the chosen typeface.
    static func scaled(_ size: CGFloat, weight: Font.Weight = .regular) -> Font { .system(size: size, weight: weight, design: design) }
    /// Code: always monospaced, whatever the typeface.
    static func mono(_ size: CGFloat, weight: Font.Weight = .regular) -> Font { .system(size: size, weight: weight, design: .monospaced) }

    enum Spacing {
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 16
        static let xl: CGFloat = 24
        static let xxl: CGFloat = 32
    }

    static let radius: CGFloat = 10
    static let fieldRadius: CGFloat = 6
    static let dot: CGFloat = 6
    /// Drawn brand marks (xAI) sit this far inside the 16 pt icon column, to match an SF Symbol's optical size.
    static let xaiInset: CGFloat = 2
    /// Height of a usage bar: thin or thick, from Settings → Appearance.
    /// The pace tick on a limit bar.
    static let meterTick: CGFloat = 2
    static var meter: CGFloat { UserDefaults.standard.string(forKey: "meterStyle") == "thick" ? 5 : 3 }
    /// Menu-panel grid, copied from native macOS menus so every row lines up:
    /// icons start `menuInset` in, text starts `menuTextInset` in, values end `menuInset` before the edge.
    static let menuInset: CGFloat = 16
    static let menuTextInset: CGFloat = 40
    static let menuHighlightInset: CGFloat = 6
    static let menuIcon: CGFloat = 16
    /// The app icon in the panel header, a touch bigger than a row icon.
    static let headerIcon: CGFloat = 18
    /// Vertical padding inside a small pill (the status pill, the update button), half the smallest spacing.
    static let pillPadding: CGFloat = 2
    /// Compact, normal or roomy, from Settings → Appearance.
    static var menuRow: CGFloat {
        switch UserDefaults.standard.string(forKey: "density") {
        case "compact": 22
        case "roomy": 28
        default: 24
        }
    }
    static let menuValueColumn: CGFloat = 76
    /// AI limit rows: "Weekly ▬▬▬|▭▭ 55%  5d 3h" — label, bar, percent and time to reset in fixed columns.
    static let limitLabelColumn: CGFloat = 52
    static let limitPercentColumn: CGFloat = 40
    static let limitResetColumn: CGFloat = 56
    /// A short row under a heading row (AI limit lines).
    static let menuLine: CGFloat = 20
    /// A tool tile in the panel's grid: one line of symbol, title and an optional value.
    static var toolTile: CGFloat { menuRow + 6 }
    static let toolColumns = 2
    /// Settings sidebar icon tile.
    static let settingsIcon: CGFloat = 22
    /// The sidebar list's own row inset, so the search field lines up with the selection highlight.
    static let sidebarInset: CGFloat = 10
    /// The strip at the foot of every sidebar column, under its hairline: a bar button and 8 pt above and below.
    /// Columns side by side use this same height so their hairlines meet in one line.
    static let sidebarFooter: CGFloat = 40
    static let sidebarSearch: CGFloat = 28
    /// The icon tile in a Settings page's header.
    static let settingsHeaderIcon: CGFloat = 40
    /// One chart in the History window.
    static let historyChart: CGFloat = 80
    /// Komuta's pages: the reading page's insets (20 from the line plus the form's own).
    static let komutaInset: CGFloat = 30
    static let komutaTop: CGFloat = 20
    /// The narrowest a column of cards may get: a wider window gets more columns, a narrower one fewer.
    static let komutaColumn: CGFloat = 300
    /// The narrowest an overview number may get before four in a row become two.
    static let komutaTile: CGFloat = 150
    /// A row in a window's sidebar, as tall as the native sidebar list's (Settings).
    static let shellRow: CGFloat = 30
    /// The reading page's own column (chapters) inside Komuta, beside Komuta's sidebar.
    static let readerColumn: CGFloat = 250
    /// Komuta's calendar: an hour in the day and week grids, the hours' column, the side column, and the shortest an
    /// event block may be drawn so its title still fits.
    static let calendarHour: CGFloat = 48
    static let calendarGutter: CGFloat = 58
    static let calendarSide: CGFloat = 300
    static let calendarBlock: CGFloat = 20
    /// One line of an event in a month's day square.
    static let calendarChip: CGFloat = 17
    /// A day's square in the habits grid (GitHub-style), the gap between squares and their small rounding.
    static let dayCell: CGFloat = 11
    /// The panel row's strip of the last seven days: smaller squares, so it fits the value column.
    static let dayCellSmall: CGFloat = 8
    static let dayGap: CGFloat = 3
    static let dayRadius: CGFloat = 2
    /// The launcher: a Spotlight-wide field over a list, with a key hint footer.
    static let launcherWidth: CGFloat = 680
    static let launcherHeight: CGFloat = 440
    static let launcherField: CGFloat = 52
    static let launcherFooter: CGFloat = 32
    static let launcherRow: CGFloat = 34
    static let launcherIcon: CGFloat = 20
    /// The list beside the clipboard preview.
    static let launcherList: CGFloat = 300
    /// The ⌘K actions palette over the launcher.
    static let paletteWidth: CGFloat = 320
    static let paletteRow: CGFloat = 28
    static let paletteMaxList: CGFloat = 264
    /// The dictation bar at the bottom of the screen: launcher-field high.
    static let dictationWidth: CGFloat = 460
    /// Notes: a header row, and text a little bigger than menu text for writing.
    static let noteHeader: CGFloat = 36
    static var noteText: CGFloat { 14 + bump(for: "noteTextSize") }
    static var noteHeading: CGFloat { 20 + bump(for: "noteTextSize") }
    static var noteSubheading: CGFloat { 16 + bump(for: "noteTextSize") }

    /// `body` and `small` as point sizes, for text drawn by AppKit text views.
    static var bodySize: CGFloat { 13 + bump }
    static var smallSize: CGFloat { 11 + bump }

    /// An AppKit font in the chosen typeface (standard, rounded or monospaced), for text views.
    static func nsFont(size: CGFloat, weight: NSFont.Weight = .regular) -> NSFont {
        let font = NSFont.systemFont(ofSize: size, weight: weight)
        let design: NSFontDescriptor.SystemDesign = switch UserDefaults.standard.string(forKey: "fontDesign") {
        case "rounded": .rounded
        case "mono": .monospaced
        default: .default
        }
        return font.fontDescriptor.withDesign(design).flatMap { NSFont(descriptor: $0, size: size) } ?? font
    }
    /// Where text starts inside a grouped form row, so footers line up with it.
    static let formInset: CGFloat = 10
    /// The menu bar panel: one narrow column.
    /// Narrow, normal or wide, from Settings → Appearance.
    static var menuPanelWidth: CGFloat {
        let width = UserDefaults.standard.integer(forKey: "panelWidth")
        return [300, 320, 360].contains(width) ? CGFloat(width) : 320
    }
    /// Never taller than the screen below the menu bar.
    @MainActor static var menuPanelMaxHeight: CGFloat {
        (NSScreen.main?.visibleFrame.height ?? 720) - Spacing.xxl
    }

    struct RGBA: Sendable {
        var r, g, b, a: CGFloat
        static func white(_ w: CGFloat, alpha: CGFloat = 1) -> RGBA { RGBA(r: w, g: w, b: w, a: alpha) }
        static func hex(_ v: UInt32) -> RGBA {
            RGBA(r: CGFloat((v >> 16) & 0xFF) / 255, g: CGFloat((v >> 8) & 0xFF) / 255, b: CGFloat(v & 0xFF) / 255, a: 1)
        }
        var nsColor: NSColor { NSColor(srgbRed: r, green: g, blue: b, alpha: a) }

        /// "#1DB954" or "#FFF"; nil for anything else.
        init?(hex: String) {
            var value = hex.trimmingCharacters(in: .whitespacesAndNewlines)
            if value.hasPrefix("#") { value.removeFirst() }
            if value.count == 3 { value = value.map { "\($0)\($0)" }.joined() }
            guard value.count == 6, let number = UInt32(value, radix: 16) else { return nil }
            self = .hex(number)
        }

        init(r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat) {
            self.r = r
            self.g = g
            self.b = b
            self.a = a
        }

        /// The sRGB components of an AppKit colour (light appearance for a dynamic one).
        init?(_ color: NSColor) {
            guard let c = color.usingColorSpace(.sRGB) else { return nil }
            self.init(r: c.redComponent, g: c.greenComponent, b: c.blueComponent, a: c.alphaComponent)
        }

        var hexString: String {
            String(format: "#%02X%02X%02X", Int((min(max(r, 0), 1) * 255).rounded()), Int((min(max(g, 0), 1) * 255).rounded()),
                   Int((min(max(b, 0), 1) * 255).rounded()))
        }

        func mixed(with other: RGBA, _ amount: CGFloat) -> RGBA {
            RGBA(r: r + (other.r - r) * amount, g: g + (other.g - g) * amount, b: b + (other.b - b) * amount, a: a)
        }
    }

    static func dynamic(light: RGBA, dark: RGBA) -> Color { Color(nsColor: dynamicNS(light: light, dark: dark)) }

    static func dynamicNS(light: RGBA, dark: RGBA) -> NSColor {
        NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark.nsColor : light.nsColor
        }
    }
}

/// Palette colours: `fill` carries white glyphs or fills a bar; `mark` is for text and lines.
struct Tone: Sendable {
    let fill: Color
    let mark: Color
}

enum Palette {
    static let green = Tone(fill: Theme.dynamic(light: .hex(0x1DB954), dark: .hex(0x1DB954)),
                            mark: Theme.dynamic(light: .hex(0x0F8038), dark: .hex(0x3DDC74)))
    static let orange = Tone(fill: Theme.dynamic(light: .hex(0xEE7A2A), dark: .hex(0xEE7A2A)),
                             mark: Theme.dynamic(light: .hex(0xB5500A), dark: .hex(0xF79A5C)))
}

struct TextButtonStyle: ButtonStyle {
    var font: Font = Theme.body
    var color: Color?
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(font)
            .foregroundStyle(configuration.role == .destructive ? Theme.danger : (color ?? Theme.text))
            .opacity(isEnabled ? (configuration.isPressed ? 0.5 : 1) : 0.4)
            .contentShape(Rectangle())
    }
}

extension ButtonStyle where Self == TextButtonStyle {
    static var text: TextButtonStyle { TextButtonStyle() }
}

/// A thin usage bar on the field track.
struct MeterBar: View {
    let value: Double
    let fill: Color
    /// The smallest visible fill, so a tiny value still shows; 0 lets an empty bar look empty.
    var minimum: CGFloat = Theme.meter
    /// A tick across the bar (0...1): where an even pace would be now.
    var mark: Double?

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.field).frame(height: Theme.meter)
                if value > 0 || minimum > 0 {
                    Capsule().fill(fill).frame(width: max(minimum, geo.size.width * min(max(value, 0), 1)), height: Theme.meter)
                }
                if let mark {
                    let width = Theme.meterTick
                    Capsule().fill(Theme.text)
                        .frame(width: width, height: Theme.meter + Theme.Spacing.s)
                        .offset(x: min(max(geo.size.width * mark - width / 2, 0), geo.size.width - width))
                }
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: mark == nil ? Theme.meter : Theme.meter + Theme.Spacing.s)
    }
}

/// Hides every scroller in the window it lands in, even with "Show scroll bars: Always" on.
/// SwiftUI's `.scrollIndicators(.never)` is overridden by that system setting; the scroll views still scroll.
struct HiddenScrollers: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { Probe() }
    func updateNSView(_ nsView: NSView, context: Context) { (nsView as? Probe)?.hideSoon() }

    final class Probe: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            hideSoon()
        }

        func hideSoon() {
            // Pages lay out their scroll views a moment after they appear.
            DispatchQueue.main.async { [weak self] in
                MainActor.assumeIsolated { self?.hide() }
            }
        }

        private func hide() {
            guard let root = window?.contentView else { return }
            var stack: [NSView] = [root]
            while let view = stack.popLast() {
                if let scroll = view as? NSScrollView {
                    scroll.hasVerticalScroller = false
                    scroll.hasHorizontalScroller = false
                    scroll.scrollerStyle = .overlay
                }
                stack.append(contentsOf: view.subviews)
            }
        }
    }
}

/// The frosted material native menus use; the panel, calculator and Settings all sit on it.
struct MenuMaterial: NSViewRepresentable {
    /// `.withinWindow` for a layer floating over other content in the same window (the actions palette).
    var blending: NSVisualEffectView.BlendingMode = .behindWindow

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .menu
        view.blendingMode = blending
        view.state = .active
        // `--snapshot … --clear`: no material, so a picture can lay its own frosted glass under the content.
        view.isHidden = Snapshot.clear
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

/// The accent colours on offer, plus the system accent, one taken from the wallpaper and one of your own.
/// Orange and red are left out on purpose: they mean "running low" and "danger".
enum AccentChoice: String, CaseIterable, Identifiable {
    case green, mint, lime, teal, cyan, sky, blue, cobalt, indigo, violet, purple, magenta, pink, gold, cocoa, slate, graphite
    case system, wallpaper, custom

    var id: String { rawValue }

    /// The swatches in the grid; system, wallpaper and custom have their own rows.
    static var swatches: [AccentChoice] { allCases.filter { ![.system, .wallpaper, .custom].contains($0) } }

    static var current: AccentChoice {
        AccentChoice(rawValue: UserDefaults.standard.string(forKey: "accentColor") ?? "") ?? .green
    }

    /// A swatch's light and dark shades; nil for the ones worked out at run time.
    var shades: (light: Theme.RGBA, dark: Theme.RGBA)? {
        switch self {
        case .green: (.hex(0x1DB954), .hex(0x1DB954))
        case .mint: (.hex(0x00B386), .hex(0x34D3A6))
        case .lime: (.hex(0x6BA80F), .hex(0x9AD62E))
        case .teal: (.hex(0x14A89A), .hex(0x2DC4B4))
        case .cyan: (.hex(0x0AA3BF), .hex(0x32C5DD))
        case .sky: (.hex(0x0A9BD8), .hex(0x38B6EE))
        case .blue: (.hex(0x2F6FEB), .hex(0x4C8BFF))
        case .cobalt: (.hex(0x1F4FC2), .hex(0x5A7EF0))
        case .indigo: (.hex(0x5350D6), .hex(0x7471F0))
        case .violet: (.hex(0x8A4FE0), .hex(0xA374F2))
        case .purple: (.hex(0xA43FC4), .hex(0xC265E0))
        case .magenta: (.hex(0xC2389E), .hex(0xE25DBE))
        case .pink: (.hex(0xDB3E8A), .hex(0xF060A6))
        case .gold: (.hex(0xB8901A), .hex(0xE0B83E))
        case .cocoa: (.hex(0x8B6346), .hex(0xB78B6A))
        case .slate: (.hex(0x4F6B84), .hex(0x7F9AB3))
        case .graphite: (.hex(0x6E6E73), .hex(0x98989D))
        case .system, .wallpaper, .custom: nil
        }
    }

    /// The accent as an AppKit colour that follows light and dark.
    var nsColor: NSColor {
        if let shades { return Theme.dynamicNS(light: shades.light, dark: shades.dark) }
        switch self {
        case .system: return .controlAccentColor
        case .wallpaper:
            // A wallpaper's colour can be anything: keep it readable on both backgrounds.
            let picked = Theme.RGBA(hex: UserDefaults.standard.string(forKey: "wallpaperAccent") ?? "") ?? .hex(0x1DB954)
            return Theme.dynamicNS(light: Readable.adjust(picked, dark: false), dark: Readable.adjust(picked, dark: true))
        default:
            let picked = Theme.RGBA(hex: UserDefaults.standard.string(forKey: "customAccent") ?? "") ?? .hex(0x1DB954)
            return Theme.dynamicNS(light: Readable.adjust(picked, dark: false), dark: Readable.adjust(picked, dark: true))
        }
    }

    var color: Color { Color(nsColor: nsColor) }

    var title: String {
        switch self {
        case .green: L("Yeşil", "Green")
        case .mint: L("Nane", "Mint")
        case .lime: L("Limon", "Lime")
        case .teal: L("Turkuaz", "Teal")
        case .cyan: L("Camgöbeği", "Cyan")
        case .sky: L("Gök mavisi", "Sky")
        case .blue: L("Mavi", "Blue")
        case .cobalt: L("Kobalt", "Cobalt")
        case .indigo: L("Çivit", "Indigo")
        case .violet: L("Menekşe", "Violet")
        case .purple: L("Mor", "Purple")
        case .magenta: L("Eflatun", "Magenta")
        case .pink: L("Pembe", "Pink")
        case .gold: L("Altın", "Gold")
        case .cocoa: L("Kakao", "Cocoa")
        case .slate: L("Arduvaz", "Slate")
        case .graphite: L("Grafit", "Graphite")
        case .system: L("Sistem", "System")
        case .wallpaper: L("Duvar kağıdı", "Wallpaper")
        case .custom: L("Özel", "Custom")
        }
    }
}

/// Re-renders a window's content when anything in Settings → Appearance (or the language) changes, and gives it
/// the chosen background: the frosted menu material, or opaque.
struct AppearanceRoot: ViewModifier {
    @AppStorage("language") private var language = "system"
    @AppStorage("accentColor") private var accent = "green"
    @AppStorage("customAccent") private var customAccent = "#1DB954"
    @AppStorage("textSize") private var textSize = "normal"
    @AppStorage("fontDesign") private var fontDesign = "standard"
    @AppStorage("density") private var density = "normal"
    @AppStorage("meterStyle") private var meterStyle = "thin"
    @AppStorage("panelWidth") private var width = 320
    @AppStorage("panelStyle") private var style = "material"
    @AppStorage("panelOpacity") private var opacity = 0.0
    @AppStorage("wallpaperAccent") private var wallpaperAccent = ""
    @AppStorage("chatTextSize") private var chatTextSize = "same"
    @AppStorage("noteTextSize") private var noteTextSize = "same"
    @AppStorage private var windowStyle: String
    var opaqueFill = Theme.surfaceRaised

    /// `backgroundKey`: a window with a background setting of its own ("same", "material" or "opaque").
    init(opaqueFill: Color, backgroundKey: String?) {
        self.opaqueFill = opaqueFill
        // Without a key of its own, a key nobody writes: always "same".
        _windowStyle = AppStorage(wrappedValue: "same", backgroundKey ?? "appearanceRoot.none")
    }

    private var effectiveStyle: String { windowStyle == "same" ? style : windowStyle }

    func body(content: Content) -> some View {
        content
            // Frosted glass can carry some of the solid colour, for a calmer look over a busy desktop.
            .background(effectiveStyle == "opaque" ? opaqueFill : opaqueFill.opacity(min(max(opacity, 0), 0.9)))
            .tint(Theme.accent)
            .id("\(language)-\(accent)-\(customAccent)-\(wallpaperAccent)-\(textSize)-\(fontDesign)-\(density)-\(meterStyle)-\(width)-\(effectiveStyle)-\(opacity)-\(chatTextSize)-\(noteTextSize)")
    }
}

/// Light, dark or follow macOS, for Nabız's own windows.
@MainActor
enum AppearanceMode {
    static func apply() {
        let wanted: NSAppearance.Name? = switch UserDefaults.standard.string(forKey: "appearanceMode") {
        case "light": .aqua
        case "dark": .darkAqua
        default: nil
        }
        // Setting it again, even to the same, redraws every window.
        guard NSApp.appearance?.name != wanted else { return }
        NSApp.appearance = wanted.flatMap { NSAppearance(named: $0) }
    }
}

extension View {
    func appearanceRoot(opaqueFill: Color = Theme.surfaceRaised, backgroundKey: String? = nil) -> some View {
        modifier(AppearanceRoot(opaqueFill: opaqueFill, backgroundKey: backgroundKey))
    }
}
