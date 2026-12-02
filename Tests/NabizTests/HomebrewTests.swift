// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation
import Testing
@testable import Nabiz

/// `brew outdated --json=v2` → the panel's list: what can be updated from here, and nothing else.
@Suite("Homebrew")
struct HomebrewTests {
    private let sample = """
    {"formulae":[
      {"name":"node","installed_versions":["22.1.0"],"current_version":"22.2.0","pinned":false,"pinned_version":null},
      {"name":"postgresql@16","installed_versions":["16.1"],"current_version":"16.3","pinned":true,"pinned_version":"16.1"},
      {"name":"git","installed_versions":["2.44.0","2.45.0"],"current_version":"2.46.0","pinned":false}
    ],
    "casks":[
      {"name":"firefox","installed_versions":["123.0"],"current_version":"124.0"},
      {"name":"nabiz","installed_versions":["1.17.1"],"current_version":"1.17.2"},
      {"name":"iterm2","installed_versions":"3.4.0","current_version":"3.5.0"}
    ]}
    """

    @Test func listsWhatCanBeUpdated() throws {
        let list = try #require(Homebrew.parse(sample))
        #expect(list.map(\.name) == ["firefox", "git", "iterm2", "node"])
    }

    @Test func skipsPinnedAndNabizItself() throws {
        let names = try #require(Homebrew.parse(sample)).map(\.name)
        #expect(!names.contains("postgresql@16"))
        #expect(!names.contains("nabiz"))
    }

    @Test func readsBothVersionShapes() throws {
        let list = try #require(Homebrew.parse(sample))
        let git = try #require(list.first { $0.name == "git" })
        #expect(git.installed == "2.45.0" && !git.cask)
        let iterm = try #require(list.first { $0.name == "iterm2" })
        #expect(iterm.installed == "3.4.0" && iterm.cask)
        #expect(Homebrew.versions(iterm) == "3.4.0 → 3.5.0")
    }

    @Test func aFormulaNamedNabizStays() throws {
        let list = try #require(Homebrew.parse(#"{"formulae":[{"name":"nabiz","installed_versions":["1"],"current_version":"2"}],"casks":[]}"#))
        #expect(list.map(\.name) == ["nabiz"])
    }

    @Test func brokenOutputIsNil() {
        #expect(Homebrew.parse("Error: no network") == nil)
        #expect(Homebrew.parse("{}")?.isEmpty == true)
    }
}
