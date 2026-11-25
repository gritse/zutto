//
//  FileConfigLoaderTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar

/// These tests read files, but only from a temporary folder each test creates and removes.
@MainActor
final class FileConfigLoaderTests {
    private let directory: URL
    private let loader: FileConfigLoader

    init() throws {
        directory = FileManager.default.temporaryDirectory.appending(path: "HangarTests-\(UUID().uuidString)")
        loader = FileConfigLoader(directory: directory)

        try FileManager.default.createDirectory(
            at: directory.appending(path: "themes"),
            withIntermediateDirectories: true
        )
    }

    deinit {
        try? FileManager.default.removeItem(at: directory)
    }

    private func write(_ text: String, to path: String) throws {
        try text.write(to: directory.appending(path: path), atomically: true, encoding: .utf8)
    }

    @Test func missingConfigFileGivesDefaults() {
        #expect(loader.load(isDark: false) == Config())
    }

    @Test func readsKeyValueLinesAndSkipsCommentsAndBlankLines() throws {
        try write(
            """
            # a comment

            font-size = 18
            window-padding-x=10
            """,
            to: "config"
        )

        let config = loader.load(isDark: false)

        #expect(config == Config(values: ["font-size": ["18"], "window-padding-x": ["10"]]))
        #expect(config.paddingX == 10)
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
}
