// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import Foundation
import Testing
@testable import Nabiz

/// Themes, readable accents, the wallpaper colour, day/night hours and the menu bar's order.
@Suite("Personalization")
struct PersonalizationTests {
    @Test func lightColoursAreDarkenedOnWhiteAndDarkOnesLightenedOnBlack() throws {
        let yellow = try #require(Theme.RGBA(hex: "#FFF59D"))
        #expect(!Readable.isReadable(yellow))
        let onLight = Readable.adjust(yellow, dark: false)
        #expect(Readable.contrast(onLight, Readable.background(dark: false)) >= Readable.minimumContrast)
        let navy = try #require(Theme.RGBA(hex: "#0B1A40"))
        let onDark = Readable.adjust(navy, dark: true)
        #expect(Readable.contrast(onDark, Readable.background(dark: true)) >= Readable.minimumContrast)
        // A colour that already reads well is left alone.
        let blue = try #require(AccentChoice.blue.shades?.light)
        #expect(Readable.adjust(blue, dark: false).hexString == blue.hexString)
    }

    @Test func hexRoundTrips() {
        #expect(Theme.RGBA(hex: "#1db954")?.hexString == "#1DB954")
        #expect(Theme.RGBA(hex: "fff")?.hexString == "#FFFFFF")
        #expect(Theme.RGBA(hex: "nope") == nil)
    }

    @Test func wallpaperColourIsTheStrongestHueAndNeverAWarning() throws {
        let teal = Theme.RGBA(r: 0.05, g: 0.6, b: 0.55, a: 1)
        let grey = Theme.RGBA.white(0.5)
        let picked = try #require(WallpaperAccent.dominant(Array(repeating: teal, count: 30) + Array(repeating: grey, count: 70)))
        #expect(abs(picked.g - teal.g) < 0.01 && abs(picked.b - teal.b) < 0.01)

        let red = Theme.RGBA(r: 0.9, g: 0.1, b: 0.1, a: 1)
        #expect(WallpaperAccent.dominant(Array(repeating: red, count: 50))?.hexString == AccentChoice.pink.shades?.light.hexString)
        let orange = Theme.RGBA(r: 0.95, g: 0.5, b: 0.1, a: 1)
        #expect(WallpaperAccent.dominant(Array(repeating: orange, count: 50))?.hexString == AccentChoice.gold.shades?.light.hexString)
        // All grey: a quiet slate, not a made-up colour.
        #expect(WallpaperAccent.dominant(Array(repeating: grey, count: 50))?.hexString == AccentChoice.slate.shades?.light.hexString)
        #expect(WallpaperAccent.dominant([]) == nil)
    }

    @Test func themeFilesRoundTripAndBadValuesFallBack() throws {
        let theme = try #require(ThemePreset.builtIn.first { $0.id == "terminal" })
        let data = try #require(theme.fileData())
        let back = try #require(ThemePreset.from(fileData: data))
        #expect(back.looksLike(theme))
        #expect(back.id.hasPrefix("user."))

        let hostile = """
        {"nabizTheme":1,"theme":{"id":"x","name":"  \(String(repeating: "a", count: 100))","accent":"orange","customAccent":"#zzz",
        "mode":"neon","background":"glass","opacity":7,"typeface":"comic","textSize":"huge","density":"x","bars":"y","width":9999,"icon":"z"}}
        """
        let cleaned = try #require(ThemePreset.from(fileData: Data(hostile.utf8)))
        #expect(cleaned.accent == "green" && cleaned.customAccent == nil && cleaned.mode == "system" && cleaned.background == "material")
        #expect(cleaned.opacity == 0.9 && cleaned.typeface == "standard" && cleaned.width == 320 && cleaned.icon == "classic")
        #expect(cleaned.name.count == 40)
        #expect(ThemePreset.from(fileData: Data("{\"theme\":1}".utf8)) == nil)
        #expect(ThemePreset.from(fileData: Data("{\"nabizTheme\":2,\"theme\":{}}".utf8)) == nil)
    }

    @Test func builtInThemesAreValidAndDistinct() {
        let themes = ThemePreset.builtIn
        #expect(Set(themes.map(\.id)).count == themes.count)
        for theme in themes { #expect(theme.validated() == theme) }
        for (i, a) in themes.enumerated() { for b in themes[(i + 1)...] { #expect(!a.looksLike(b)) } }
    }

    @Test func dayAndNightHours() {
        // 07:00 → 19:00 is day.
        #expect(ThemeSchedule.isDay(minute: 8 * 60, dayStart: 420, nightStart: 1140))
        #expect(!ThemeSchedule.isDay(minute: 20 * 60, dayStart: 420, nightStart: 1140))
        #expect(!ThemeSchedule.isDay(minute: 3 * 60, dayStart: 420, nightStart: 1140))
        // A night shift: day from 22:00 to 06:00.
        #expect(ThemeSchedule.isDay(minute: 23 * 60, dayStart: 1320, nightStart: 360))
        #expect(!ThemeSchedule.isDay(minute: 12 * 60, dayStart: 1320, nightStart: 360))
    }

    @Test func menuBarOrderKeepsEveryItemOnce() {
        let ordered = MenuBarItem.ordered("battery,cpu,nope,cpu,timer")
        #expect(Array(ordered.prefix(2)) == [.battery, .cpu])
        #expect(ordered.count == MenuBarItem.allCases.count)
        #expect(Set(ordered).count == ordered.count)
        #expect(MenuBarItem.ordered("") == MenuBarItem.allCases)
        #expect(MenuBarItem.cleanLabel("  Bellek çok\n") == "Bellek")
    }
}
