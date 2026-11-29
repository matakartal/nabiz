// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import ImageIO
import SwiftUI

// MARK: - Readable accents

/// Keeps a colour the user (or their wallpaper) picked readable as text and lines on Nabız's backgrounds:
/// too light on white is darkened, too dark on black is lightened, the hue stays.
enum Readable {
    /// WCAG's minimum for large text and UI marks; accent text is short and semibold.
    static let minimumContrast: CGFloat = 3

    static func luminance(_ c: Theme.RGBA) -> CGFloat {
        func linear(_ v: CGFloat) -> CGFloat { v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(c.r) + 0.7152 * linear(c.g) + 0.0722 * linear(c.b)
    }

    static func contrast(_ a: Theme.RGBA, _ b: Theme.RGBA) -> CGFloat {
        let (x, y) = (luminance(a), luminance(b))
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }

    /// The panel's background in each appearance, roughly where the frosted material lands.
    static func background(dark: Bool) -> Theme.RGBA { dark ? .white(0.12) : .white(0.97) }

    static func adjust(_ color: Theme.RGBA, dark: Bool) -> Theme.RGBA {
        let background = background(dark: dark)
        let toward: Theme.RGBA = dark ? .white(1) : .white(0)
        var amount: CGFloat = 0
        var result = color
        // Small steps, so the colour moves only as far as it has to.
        while contrast(result, background) < minimumContrast && amount < 1 {
            amount += 0.05
            result = color.mixed(with: toward, amount)
        }
        return result
    }

    static func isReadable(_ color: Theme.RGBA) -> Bool {
        contrast(color, background(dark: false)) >= minimumContrast && contrast(color, background(dark: true)) >= minimumContrast
    }
}

// MARK: - Accent from the wallpaper

/// The accent taken from the desktop picture: its strongest colour, never orange or red (those mean warnings).
/// Worked out again only when the picture changes; stored as "#RRGGBB" in `wallpaperAccent`.
@MainActor
enum WallpaperAccent {
    private static var started = false
    private static var working = false

    static func start() {
        guard !started else { return }
        started = true
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didWakeNotification] {
            center.addObserver(forName: name, object: nil, queue: .main) { _ in MainActor.assumeIsolated { refreshIfUsed() } }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { refreshIfUsed() }
        }
        refreshIfUsed()
    }

    /// Only while the wallpaper accent (or a theme using it) is chosen: otherwise the picture is never read.
    static func refreshIfUsed() {
        if AccentChoice.current == .wallpaper { refresh() }
    }

    static func refresh() {
        guard !working, let screen = NSScreen.main ?? NSScreen.screens.first,
              let url = NSWorkspace.shared.desktopImageURL(for: screen) else { return }
        let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)?.timeIntervalSince1970 ?? 0
        let source = "\(url.path)|\(Int(modified))"
        guard source != Prefs.string(Prefs.wallpaperAccentSource) || Prefs.string(Prefs.wallpaperAccent).isEmpty else { return }
        working = true
        Task.detached(priority: .utility) {
            let hex = pixels(of: url).flatMap(dominant)?.hexString
            await MainActor.run {
                working = false
                UserDefaults.standard.set(source, forKey: Prefs.wallpaperAccentSource)
                if let hex, hex != Prefs.string(Prefs.wallpaperAccent) { UserDefaults.standard.set(hex, forKey: Prefs.wallpaperAccent) }
            }
        }
    }

    /// A 48-pixel thumbnail is plenty to find the main colour, and cheap even for a 6K or dynamic (HEIC) picture.
    nonisolated static func pixels(of url: URL) -> [Theme.RGBA]? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                                                          kCGImageSourceThumbnailMaxPixelSize: 48] as CFDictionary)
        else { return nil }
        let (width, height) = (image.width, image.height)
        guard width > 0, height > 0 else { return nil }
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                          space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return nil }
        var result: [Theme.RGBA] = []
        result.reserveCapacity(width * height)
        for index in stride(from: 0, to: bytes.count, by: 4) {
            let red = CGFloat(bytes[index]) / 255
            let green = CGFloat(bytes[index + 1]) / 255
            let blue = CGFloat(bytes[index + 2]) / 255
            result.append(Theme.RGBA(r: red, g: green, b: blue, a: 1))
        }
        return result
    }

    /// The colour most of the picture is made of, weighted towards vivid pixels. Greys win only when there's
    /// nothing colourful; orange becomes gold and red becomes pink, so the accent never reads as a warning.
    nonisolated static func dominant(_ pixels: [Theme.RGBA]) -> Theme.RGBA? {
        guard !pixels.isEmpty else { return nil }
        let buckets = 24
        var weight = [CGFloat](repeating: 0, count: buckets)
        var sum = [Theme.RGBA](repeating: .white(0), count: buckets)
        var vivid: CGFloat = 0
        for pixel in pixels {
            let (hue, saturation, brightness) = hsb(pixel)
            guard saturation > 0.2, brightness > 0.2 else { continue }
            let w = saturation * brightness
            let index = min(Int(hue * CGFloat(buckets)), buckets - 1)
            weight[index] += w
            sum[index].r += pixel.r * w
            sum[index].g += pixel.g * w
            sum[index].b += pixel.b * w
            vivid += w
        }
        // A grey, black or white picture: a quiet slate rather than an invented colour.
        guard vivid > CGFloat(pixels.count) * 0.03, let best = weight.indices.max(by: { weight[$0] < weight[$1] }) else {
            return AccentChoice.slate.shades?.light
        }
        let w = weight[best]
        let color = Theme.RGBA(r: sum[best].r / w, g: sum[best].g / w, b: sum[best].b / w, a: 1)
        let (hue, saturation, _) = hsb(color)
        if saturation > 0.3 {
            if hue < 20 / 360 || hue > 345 / 360 { return AccentChoice.pink.shades?.light }
            if hue < 42 / 360 { return AccentChoice.gold.shades?.light }
        }
        return color
    }

    nonisolated static func hsb(_ c: Theme.RGBA) -> (CGFloat, CGFloat, CGFloat) {
        let high = max(c.r, c.g, c.b), low = min(c.r, c.g, c.b), delta = high - low
        guard delta > 0.0001 else { return (0, 0, high) }
        var hue: CGFloat
        if high == c.r { hue = (c.g - c.b) / delta } else if high == c.g { hue = 2 + (c.b - c.r) / delta } else { hue = 4 + (c.r - c.g) / delta }
        hue /= 6
        if hue < 0 { hue += 1 }
        return (hue, delta / high, high)
    }
}

// MARK: - App icon

/// The look of Nabız's icon. The heartbeat line never changes; its colours follow the accent.
enum AppIconStyle: String, CaseIterable, Identifiable {
    case classic, dark, glass, mono

    var id: String { rawValue }

    static var current: AppIconStyle { AppIconStyle(rawValue: Prefs.string(Prefs.appIconStyle)) ?? .classic }

    var title: String {
        switch self {
        case .classic: L("Klasik", "Classic")
        case .dark: L("Koyu", "Dark")
        case .glass: L("Cam", "Glass")
        case .mono: L("Tek renk", "Mono")
        }
    }
}

/// Draws Nabız's icon at any size, the way `scripts/make-icon.swift` draws the one in the app bundle.
/// Finder keeps showing the bundle's icon: changing that file would break the app's signature.
@MainActor
enum AppIconArt {
    /// The accent in its light and dark shades, as the icon uses it.
    static func accentShades(_ choice: AccentChoice = .current) -> (light: Theme.RGBA, dark: Theme.RGBA) {
        func resolved(_ name: NSAppearance.Name) -> Theme.RGBA {
            var result = Theme.RGBA.hex(0x1DB954)
            NSAppearance(named: name)?.performAsCurrentDrawingAppearance {
                if let c = Theme.RGBA(choice.nsColor) { result = c }
            }
            return result
        }
        return (resolved(.aqua), resolved(.darkAqua))
    }

    /// True when the icon looks just like the one in the bundle, so macOS can keep drawing that one.
    static var isStock: Bool { AppIconStyle.current == .classic && AccentChoice.current == .green }

    static func current() -> NSImage {
        isStock ? NSWorkspace.shared.icon(forFile: Bundle.main.bundlePath) : image(style: .current, accent: accentShades())
    }

    /// Puts the chosen icon in the Dock, the app switcher and Nabız's own windows. Back to the bundle's when stock.
    static func apply() {
        NSApp.applicationIconImage = isStock ? nil : image(style: .current, accent: accentShades())
    }

    static func image(style: AppIconStyle, accent: (light: Theme.RGBA, dark: Theme.RGBA)) -> NSImage {
        NSImage(size: NSSize(width: 1024, height: 1024), flipped: false) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.scaleBy(x: rect.width / 1024, y: rect.height / 1024)
            // How big one canvas point is on the screen: 1024 drawn at 40 pt is ~0.08.
            let scale = abs(context.userSpaceToDeviceSpaceTransform.a)
            draw(style: style, accent: accent, scale: scale, in: context)
            return true
        }
    }

    /// Shadows are measured in device pixels, not in the scaled canvas: `scale` keeps them the right size at 18 pt.
    private static func draw(style: AppIconStyle, accent: (light: Theme.RGBA, dark: Theme.RGBA), scale: CGFloat, in context: CGContext) {
        // The macOS icon grid: an 824 pt squircle in the 1024 canvas.
        let shapeRect = CGRect(x: 100, y: 100, width: 824, height: 824)
        let shape = CGPath(roundedRect: shapeRect, cornerWidth: 185, cornerHeight: 185, transform: nil)
        let base = accent.light
        let (top, bottom, line, lineShadow): (Theme.RGBA, Theme.RGBA, Theme.RGBA, Theme.RGBA) = switch style {
        case .classic: (base.mixed(with: .white(1), 0.18), base.mixed(with: .white(0), 0.1), .white(1), base.mixed(with: .white(0), 0.6))
        case .dark: (.white(0.24), .white(0.11), accent.dark, .white(0))
        case .glass: (.white(1, alpha: 0.78), .white(1, alpha: 0.5), base, base.mixed(with: .white(0), 0.4))
        case .mono: (.white(0.99), .white(0.88), .white(0.15), .white(0))
        }

        context.saveGState()
        context.setShadow(offset: CGSize(width: 0, height: -10 * scale), blur: 28 * scale, color: NSColor.black.withAlphaComponent(0.35).cgColor)
        context.addPath(shape)
        context.setFillColor(style == .glass ? NSColor.black.withAlphaComponent(0.25).cgColor : NSColor.black.cgColor)
        context.fillPath()
        context.restoreGState()

        context.saveGState()
        context.addPath(shape)
        context.clip()
        if style == .glass { context.clear(shapeRect) }
        if let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [top.nsColor.cgColor, bottom.nsColor.cgColor] as CFArray,
                                     locations: [0, 1]) {
            context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: shapeRect.maxY), end: CGPoint(x: 0, y: shapeRect.minY), options: [])
        }
        // Glass: a bright rim like light on an edge.
        if style == .glass {
            context.addPath(CGPath(roundedRect: shapeRect.insetBy(dx: 3, dy: 3), cornerWidth: 182, cornerHeight: 182, transform: nil))
            context.setStrokeColor(NSColor.white.withAlphaComponent(0.9).cgColor)
            context.setLineWidth(6)
            context.strokePath()
        }

        let points: [CGPoint] = [
            CGPoint(x: 230, y: 500), CGPoint(x: 395, y: 500), CGPoint(x: 455, y: 650),
            CGPoint(x: 545, y: 330), CGPoint(x: 615, y: 560), CGPoint(x: 650, y: 500), CGPoint(x: 794, y: 500),
        ]
        let path = CGMutablePath()
        path.addLines(between: points)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        context.setShadow(offset: CGSize(width: 0, height: -6 * scale), blur: 14 * scale, color: lineShadow.nsColor.withAlphaComponent(0.35).cgColor)
        context.addPath(path)
        context.setStrokeColor(line.nsColor.cgColor)
        context.setLineWidth(58)
        context.strokePath()
        context.restoreGState()
    }
}

/// Nabız's icon as it is set now (style and accent), redrawn when either changes.
struct AppIconView: View {
    var size: CGFloat
    @AppStorage(Prefs.appIconStyle) private var style = "classic"
    @AppStorage(Prefs.accentColor) private var accent = "green"
    @AppStorage(Prefs.customAccent) private var customAccent = "#1DB954"
    @AppStorage(Prefs.wallpaperAccent) private var wallpaperAccent = ""

    var body: some View {
        Image(nsImage: AppIconArt.current())
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
            .id("\(style)-\(accent)-\(customAccent)-\(wallpaperAccent)")
            .accessibilityHidden(true)
    }
}

// MARK: - Themes

/// Everything in Settings → Appearance in one value: a ready-made theme, one the user saved, or one from a file.
struct ThemePreset: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    var accent: String
    var customAccent: String?
    var mode: String
    var background: String
    var opacity: Double
    var typeface: String
    var textSize: String
    var density: String
    var bars: String
    var width: Int
    var icon: String

    /// The keys a theme sets, so applying, saving and resetting all cover the same ones.
    static let keys = [Prefs.accentColor, Prefs.customAccent, Prefs.appearanceMode, Prefs.panelStyle, Prefs.panelOpacity, Prefs.fontDesign,
                       Prefs.textSize, Prefs.density, Prefs.meterStyle, Prefs.panelWidth, Prefs.appIconStyle]

    static var current: ThemePreset {
        ThemePreset(id: "current", name: "", accent: Prefs.string(Prefs.accentColor), customAccent: Prefs.string(Prefs.customAccent),
                    mode: Prefs.string(Prefs.appearanceMode), background: Prefs.string(Prefs.panelStyle),
                    opacity: UserDefaults.standard.double(forKey: Prefs.panelOpacity), typeface: Prefs.string(Prefs.fontDesign),
                    textSize: Prefs.string(Prefs.textSize), density: Prefs.string(Prefs.density), bars: Prefs.string(Prefs.meterStyle),
                    width: Prefs.int(Prefs.panelWidth), icon: Prefs.string(Prefs.appIconStyle)).validated()
    }

    @MainActor
    func apply() {
        let theme = validated()
        let defaults = UserDefaults.standard
        defaults.set(theme.accent, forKey: Prefs.accentColor)
        if let custom = theme.customAccent { defaults.set(custom, forKey: Prefs.customAccent) }
        defaults.set(theme.mode, forKey: Prefs.appearanceMode)
        defaults.set(theme.background, forKey: Prefs.panelStyle)
        defaults.set(theme.opacity, forKey: Prefs.panelOpacity)
        defaults.set(theme.typeface, forKey: Prefs.fontDesign)
        defaults.set(theme.textSize, forKey: Prefs.textSize)
        defaults.set(theme.density, forKey: Prefs.density)
        defaults.set(theme.bars, forKey: Prefs.meterStyle)
        defaults.set(theme.width, forKey: Prefs.panelWidth)
        defaults.set(theme.icon, forKey: Prefs.appIconStyle)
        if theme.accent == AccentChoice.wallpaper.rawValue { WallpaperAccent.refresh() }
    }

    /// Same look, whatever the name: so the list can tick the theme that is on now.
    func looksLike(_ other: ThemePreset) -> Bool {
        let (a, b) = (validated(), other.validated())
        return a.accent == b.accent && (a.accent != "custom" || a.customAccent?.uppercased() == b.customAccent?.uppercased())
            && a.mode == b.mode && a.background == b.background && abs(a.opacity - b.opacity) < 0.01 && a.typeface == b.typeface
            && a.textSize == b.textSize && a.density == b.density && a.bars == b.bars && a.width == b.width && a.icon == b.icon
    }

    /// Anything unknown (a hand-edited or older file) falls back to the default for that one setting.
    func validated() -> ThemePreset {
        func pick(_ value: String, _ allowed: [String], _ fallback: String) -> String { allowed.contains(value) ? value : fallback }
        var theme = self
        theme.name = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
        theme.accent = pick(accent, AccentChoice.allCases.map(\.rawValue), "green")
        theme.customAccent = customAccent.flatMap { Theme.RGBA(hex: $0)?.hexString }
        theme.mode = pick(mode, ["system", "light", "dark"], "system")
        theme.background = pick(background, ["material", "opaque"], "material")
        theme.opacity = opacity.isFinite ? min(max(opacity, 0), 0.9) : 0
        theme.typeface = pick(typeface, ["standard", "rounded", "mono"], "standard")
        theme.textSize = pick(textSize, ["normal", "large"], "normal")
        theme.density = pick(density, ["compact", "normal", "roomy"], "normal")
        theme.bars = pick(bars, ["thin", "thick"], "thin")
        theme.width = [300, 320, 360].contains(width) ? width : 320
        theme.icon = pick(icon, AppIconStyle.allCases.map(\.rawValue), "classic")
        return theme
    }

    private static func make(_ id: String, _ name: String, _ accent: AccentChoice, mode: String = "system", background: String = "material",
                             typeface: String = "standard", textSize: String = "normal", density: String = "normal",
                             bars: String = "thin", width: Int = 320, icon: AppIconStyle) -> ThemePreset {
        ThemePreset(id: id, name: name, accent: accent.rawValue, customAccent: nil, mode: mode, background: background, opacity: 0,
                    typeface: typeface, textSize: textSize, density: density, bars: bars, width: width, icon: icon.rawValue)
    }

    /// Ready-made themes. The first is how Nabız looks out of the box.
    static var builtIn: [ThemePreset] {
        [
            make("nabiz", "Nabız", .green, icon: .classic),
            make("night", L("Gece", "Night"), .indigo, mode: "dark", icon: .dark),
            make("calm", L("Sade", "Calm"), .graphite, background: "opaque", density: "compact", width: 300, icon: .mono),
            make("terminal", L("Terminal", "Terminal"), .lime, mode: "dark", background: "opaque", typeface: "mono", density: "compact",
                 width: 360, icon: .dark),
            make("ocean", L("Okyanus", "Ocean"), .teal, typeface: "rounded", density: "roomy", bars: "thick", icon: .glass),
            make("warm", L("Sıcak", "Warm"), .gold, mode: "light", background: "opaque", typeface: "rounded", density: "roomy",
                 bars: "thick", icon: .classic),
            make("reading", L("Rahat okuma", "Easy reading"), .blue, background: "opaque", textSize: "large", density: "roomy",
                 bars: "thick", width: 360, icon: .classic),
            make("wallpaper", L("Duvar kağıdı", "Wallpaper"), .wallpaper, icon: .glass),
        ]
    }

    static var saved: [ThemePreset] {
        get {
            guard let data = UserDefaults.standard.data(forKey: Prefs.savedThemes),
                  let list = try? JSONDecoder().decode([ThemePreset].self, from: data) else { return [] }
            return list.map { $0.validated() }
        }
        set {
            if let data = try? JSONEncoder().encode(newValue) { UserDefaults.standard.set(data, forKey: Prefs.savedThemes) }
        }
    }

    static var all: [ThemePreset] { builtIn + saved }

    static func find(_ id: String) -> ThemePreset? { all.first { $0.id == id } }

    /// The theme that is on now, if it matches one in the list.
    static var active: ThemePreset? {
        let now = current
        return all.first { $0.looksLike(now) }
    }

    // MARK: Files

    /// A theme file: `{ "nabizTheme": 1, "theme": { … } }`, small enough to send in a message.
    struct File: Codable {
        var nabizTheme: Int
        var theme: ThemePreset
    }

    static let fileExtension = "nabiztheme"

    func fileData() -> Data? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        var theme = validated()
        theme.id = "file"
        return try? encoder.encode(File(nabizTheme: 1, theme: theme))
    }

    /// A theme from a file, checked value by value; nil for anything that isn't a Nabız theme.
    static func from(fileData data: Data) -> ThemePreset? {
        guard data.count < 64 * 1024, let file = try? JSONDecoder().decode(File.self, from: data), file.nabizTheme == 1 else { return nil }
        var theme = file.theme.validated()
        theme.id = "user." + UUID().uuidString
        if theme.name.isEmpty { theme.name = L("İçe alınan tema", "Imported theme") }
        return theme
    }
}

// MARK: - Themes that change by themselves

/// Switches the theme at set hours, with macOS's light and dark, or while Nabız's focus mode is on.
/// It switches only when the theme it wants changes, so a tweak made by hand lasts until the next switch.
@MainActor
final class ThemeSchedule {
    static let shared = ThemeSchedule()
    private var timer: Timer?
    private var started = false

    enum Mode: String, CaseIterable, Identifiable {
        case off, appearance, hours
        var id: String { rawValue }
    }

    static var mode: Mode { Mode(rawValue: Prefs.string(Prefs.themeAuto)) ?? .off }

    func start() {
        guard !started else { return }
        started = true
        DistributedNotificationCenter.default().addObserver(forName: Notification.Name("AppleInterfaceThemeChangedNotification"), object: nil,
                                                            queue: .main) { _ in MainActor.assumeIsolated { ThemeSchedule.shared.evaluate() } }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { ThemeSchedule.shared.evaluate() }
        }
        evaluate()
    }

    /// macOS's own appearance, whatever Nabız's windows are set to.
    static var systemIsDark: Bool { UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain)?["AppleInterfaceStyle"] as? String == "Dark" }

    /// Minutes since midnight → which of the two themes; `dayStart` may be after `nightStart`.
    nonisolated static func isDay(minute: Int, dayStart: Int, nightStart: Int) -> Bool {
        dayStart == nightStart ? true : dayStart < nightStart ? (minute >= dayStart && minute < nightStart) : !(minute >= nightStart && minute < dayStart)
    }

    /// The theme id that should be on now, or nil when nothing is automatic.
    func wanted(now: Date = Date()) -> String? {
        let focusTheme = Prefs.string(Prefs.themeFocus)
        if !focusTheme.isEmpty, FocusMode.shared.isOn, ThemePreset.find(focusTheme) != nil { return focusTheme }
        switch Self.mode {
        case .off: return nil
        case .appearance: return Self.systemIsDark ? Prefs.string(Prefs.themeNight) : Prefs.string(Prefs.themeDay)
        case .hours:
            let parts = Calendar.current.dateComponents([.hour, .minute], from: now)
            let minute = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
            return Self.isDay(minute: minute, dayStart: Prefs.int(Prefs.themeDayStart), nightStart: Prefs.int(Prefs.themeNightStart))
                ? Prefs.string(Prefs.themeDay) : Prefs.string(Prefs.themeNight)
        }
    }

    func evaluate() {
        scheduleNext()
        guard let id = wanted(), id != Prefs.string(Prefs.themeAutoLast) else {
            if wanted() == nil, !Prefs.string(Prefs.themeAutoLast).isEmpty { UserDefaults.standard.removeObject(forKey: Prefs.themeAutoLast) }
            return
        }
        guard let theme = ThemePreset.find(id) else { return }
        UserDefaults.standard.set(id, forKey: Prefs.themeAutoLast)
        theme.apply()
    }

    /// One timer for the next switch time, never a poll.
    private func scheduleNext() {
        timer?.invalidate()
        timer = nil
        guard Self.mode == .hours else { return }
        let calendar = Calendar.current
        let now = Date()
        let next = [Prefs.int(Prefs.themeDayStart), Prefs.int(Prefs.themeNightStart)].compactMap { minute in
            calendar.nextDate(after: now, matching: DateComponents(hour: minute / 60, minute: minute % 60, second: 0), matchingPolicy: .nextTime)
        }.min()
        guard let next else { return }
        timer = Timer(fire: next.addingTimeInterval(1), interval: 0, repeats: false) { _ in
            MainActor.assumeIsolated { ThemeSchedule.shared.evaluate() }
        }
        if let timer { RunLoop.main.add(timer, forMode: .common) }
    }
}

// MARK: - Start

@MainActor
enum Personalization {
    private static var signature = ""
    private static var accent = ""

    /// At launch and on every settings change: puts the icon in place and starts what the chosen options need.
    static func update() {
        WallpaperAccent.start()
        ThemeSchedule.shared.start()
        ThemeSchedule.shared.evaluate()
        if Prefs.string(Prefs.accentColor) != accent {
            accent = Prefs.string(Prefs.accentColor)
            WallpaperAccent.refreshIfUsed()
        }
        let now = [Prefs.appIconStyle, Prefs.accentColor, Prefs.customAccent, Prefs.wallpaperAccent].map(Prefs.string).joined(separator: "|")
        guard now != signature else { return }
        signature = now
        AppIconArt.apply()
    }
}
