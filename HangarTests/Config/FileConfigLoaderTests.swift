//
//  FileConfigLoaderTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// These tests read files, but only from a temporary folder each test creates and removes.
@MainActor
final class FileConfigLoaderTests {
    private let folder: TemporaryFolder
    private let directory: URL
    private let loader: FileConfigLoader

    init() throws {
        folder = try TemporaryFolder()
        directory = folder.url
        loader = FileConfigLoader(directory: directory)

        try FileManager.default.createDirectory(
            at: directory.appending(path: "themes"),
            withIntermediateDirectories: true
        )
    }

    private func write(_ text: String, to path: String) throws {
        try text.write(to: directory.appending(path: path), atomically: true, encoding: .utf8)
    }

    @Test func configToEditIsTheDefaultOneWhereThereIsNone() throws {
        let file = try loader.fileToEdit()

        #expect(file == directory.appending(path: "config"))
        #expect(try String(contentsOf: file, encoding: .utf8) == DefaultConfig.text)
    }

    @Test func configToEditThatIsThereIsLeftAsItIs() throws {
        try write("font-size = 11", to: "config")

        let file = try loader.fileToEdit()

        #expect(try String(contentsOf: file, encoding: .utf8) == "font-size = 11")
    }

    @Test func missingConfigFileGivesDefaults() {
        #expect(loader.load(isDark: false) == Config())
    }

    @Test func readsKeyValueLinesAndSkipsCommentsAndBlankLines() throws {
        try write(
            """
            # a comment

            font-size = 18
            window-padding-x=12
            """,
            to: "config"
        )

        let config = loader.load(isDark: false)

        #expect(config == Config(values: ["font-size": ["18"], "window-padding-x": ["12"]]))
        #expect(config.paddingX == 12)
    }

    @Test func aRepeatedKeyKeepsEveryValueInOrder() throws {
        try write(
            """
            palette = 0=#000000
            palette = 1=#ff0000
            """,
            to: "config"
        )

        #expect(loader.load(isDark: false) == Config(values: ["palette": ["0=#000000", "1=#ff0000"]]))
    }

    @Test func keybindLinesMoveCommandsToOtherKeys() throws {
        try write(
            """
            keybind = cmd+k=toggle_sidebar
            keybind = ctrl+tab=next_tab
            """,
            to: "config"
        )

        let keybindings = loader.load(isDark: false).keybindings

        #expect(keybindings[.toggleSidebar] == KeyStroke(trigger: "cmd+k"))
        #expect(keybindings[.nextTab] == KeyStroke(trigger: "ctrl+tab"))
        #expect(keybindings[.newTab] == KeyStroke(trigger: "cmd+t"))
    }

    @Test func themeIsChosenByAppearance() throws {
        try write("theme = light:Day,dark:Night", to: "config")
        try write("background = #ffffff", to: "themes/Day")
        try write("background = #000000", to: "themes/Night")

        let light = loader.load(isDark: false)
        let dark = loader.load(isDark: true)

        #expect(light == Config(values: ["theme": ["light:Day,dark:Night"], "background": ["#ffffff"]]))
        #expect(dark == Config(values: ["theme": ["light:Day,dark:Night"], "background": ["#000000"]]))
    }

    @Test func aPlainThemeNameIsUsedForBothAppearances() throws {
        try write("theme = Night", to: "config")
        try write("background = #000000", to: "themes/Night")

        #expect(loader.load(isDark: false) == loader.load(isDark: true))
    }

    @Test func configFileOverridesWhatTheThemeSets() throws {
        try write(
            """
            theme = Night
            window-padding-x = 4
            """,
            to: "config"
        )
        try write("window-padding-x = 20", to: "themes/Night")

        #expect(loader.load(isDark: true).paddingX == 4)
    }

    @Test func aMissingThemeFileIsIgnored() throws {
        try write("theme = Nowhere", to: "config")

        #expect(loader.load(isDark: true) == Config(values: ["theme": ["Nowhere"]]))
    }

    // MARK: Themes that come with the app

    /// A loader that also knows a folder of themes that come with the app, holding one
    /// theme, `Bundled Dark`, with a red background.
    private func makeLoaderWithBundledThemes() throws -> FileConfigLoader {
        let bundled = directory.appending(path: "bundled")

        try FileManager.default.createDirectory(at: bundled, withIntermediateDirectories: true)
        try write("background = #ff0000\nforeground = #ffffff", to: "bundled/Bundled Dark")

        return FileConfigLoader(directory: directory, bundledThemes: bundled)
    }

    @Test func themeThatComesWithTheAppIsReadWhenThePersonHasNoneOfThatName() throws {
        let loader = try makeLoaderWithBundledThemes()

        try write("theme = Bundled Dark", to: "config")

        #expect(loader.load(isDark: true).string("background") == "#ff0000")
    }

    @Test func personsOwnThemeWinsOverOneOfTheSameNameThatComesWithTheApp() throws {
        let loader = try makeLoaderWithBundledThemes()

        try write("theme = Bundled Dark", to: "config")
        try write("background = #00ff00", to: "themes/Bundled Dark")

        let config = loader.load(isDark: true)

        #expect(config.string("background") == "#00ff00")
        #expect(config.string("foreground") == nil)
    }

    @Test func themeForTheAppearanceIsLookedUpAmongTheAppsThemesToo() throws {
        let loader = try makeLoaderWithBundledThemes()

        try write("theme = light:Missing Light,dark:Bundled Dark", to: "config")

        #expect(loader.load(isDark: true).string("background") == "#ff0000")
        #expect(loader.load(isDark: false).string("background") == nil)
    }

    @Test func configStillOverridesAThemeThatComesWithTheApp() throws {
        let loader = try makeLoaderWithBundledThemes()

        try write("theme = Bundled Dark\nbackground = #000000", to: "config")

        #expect(loader.load(isDark: true).string("background") == "#000000")
    }

    @Test func themeNameWithAPathInItIsNotLookedUpAmongTheAppsThemes() throws {
        let loader = try makeLoaderWithBundledThemes()

        try write("theme = ../bundled/Bundled Dark", to: "config")
        try FileManager.default.removeItem(at: directory.appending(path: "themes"))

        #expect(loader.load(isDark: true).string("background") == nil)
    }

    @Test func appComesWithGhosttysThemes() throws {
        let themes = try #require(Bundle.main.url(forResource: "GhosttyThemes", withExtension: "bundle"))
        let names = try FileManager.default.contentsOfDirectory(atPath: themes.path)

        #expect(names.count > 800)
        #expect(names.contains("Xcode Dark hc"))

        try write("theme = Xcode Dark hc", to: "config")

        let config = FileConfigLoader(directory: directory, bundledThemes: themes).load(isDark: true)

        #expect(config.string("background") == "#1f1f24")
        #expect(config.strings("palette").count == 16)
    }

    // MARK: Quoted values

    @Test func valueInDoubleQuotesIsReadWithoutThem() throws {
        try write("font-family = \"JetBrains Mono\"\ntheme = \"Mine\"\nfont-size = 14", to: "config")
        try write("background = #101010", to: "themes/Mine")

        let config = loader.load(isDark: true)

        #expect(config.string("font-family") == "JetBrains Mono")
        #expect(config.string("background") == "#101010")
        #expect(config.string("font-size") == "14")
    }

    @Test func quoteThatIsNotPartOfAPairIsKept() throws {
        try write("font-family = \"Mono\nwindow-title-font-family = say \"hi\"", to: "config")

        let config = loader.load(isDark: true)

        #expect(config.string("font-family") == "\"Mono")
        #expect(config.string("window-title-font-family") == "say \"hi\"")
    }
}
