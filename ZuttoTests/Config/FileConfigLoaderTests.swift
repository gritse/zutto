//
//  FileConfigLoaderTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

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

    /// No config is the defaults; one that is there and cannot be read is not: it is
    /// said so, so that nothing is taken from it, a link to a file that is not there
    /// too, as one to a drive that is not connected yet.
    @Test func configThatIsThereAndCannotBeReadIsNoEmptyConfig() throws {
        #expect(loader.load(isDark: false) == Config())

        let file = directory.appending(path: "config")

        try write("tab-restore-programs = lazygit\n", to: "config")

        #expect(loader.load(isDark: false).restoredPrograms == ["lazygit"])

        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: file.path)

        #expect(loader.load(isDark: false) == .unread)

        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        try FileManager.default.removeItem(at: file)
        try FileManager.default.createSymbolicLink(atPath: file.path, withDestinationPath: directory.path + "/not-there")

        #expect(loader.load(isDark: false) == .unread)

        try FileManager.default.removeItem(at: file)

        #expect(!loader.load(isDark: false).couldNotBeRead)
    }

    /// The folder of the config can be what cannot be read: a link to nowhere, as a
    /// folder of settings on a drive that is away, or one that may not be entered.
    /// Neither is an empty config.
    @Test func configInAFolderThatCannotBeReachedIsNoEmptyConfig() throws {
        let away = FileConfigLoader(directory: directory.appending(path: "linked"))

        try FileManager.default.createSymbolicLink(atPath: directory.path + "/linked", withDestinationPath: directory.path + "/not-there")

        #expect(away.load(isDark: false) == .unread)

        // The link's folder is there again: its config is read, and none is the defaults.
        try FileManager.default.createDirectory(atPath: directory.path + "/not-there", withIntermediateDirectories: false)

        #expect(away.load(isDark: false) == Config())

        try Data("tab-restore-programs = lazygit\n".utf8).write(to: directory.appending(path: "not-there/config"))

        #expect(away.load(isDark: false).restoredPrograms == ["lazygit"])

        let closed = directory.appending(path: "closed")
        let inside = FileConfigLoader(directory: closed)

        try FileManager.default.createDirectory(at: closed, withIntermediateDirectories: false)
        try Data("tab-restore-programs = lazygit\n".utf8).write(to: closed.appending(path: "config"))
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: closed.path)

        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: closed.path)
        }

        #expect(inside.load(isDark: false) == .unread)

        // A folder that is not there at all is no config, as for a new person.
        #expect(FileConfigLoader(directory: directory.appending(path: "nowhere/at/all")).load(isDark: false) == Config())
    }

    @Test func nothingBelowTheReferenceMarkerIsRead() throws {
        try write("font-size = 15\n\n\(ConfigReference.marker)\nfont-size = 30\nwindow-padding-x = 2\n", to: "config")

        let config = loader.load(isDark: true)

        #expect(config == Config(values: ["font-size": ["15"]]))
    }

    @Test func configWithWindowsLineEndsIsReadAndStopsAtTheMarker() throws {
        try write("font-size = 15\r\nwindow-padding-x = 4\r\n\r\n\(ConfigReference.marker)\r\nfont-size = 30\r\n", to: "config")

        let config = loader.load(isDark: true)

        #expect(config == Config(values: ["font-size": ["15"], "window-padding-x": ["4"]]))
    }

    @Test func configsOwnFontListReplacesTheThemes() throws {
        try write("theme = Mine\nfont-family = Menlo\nfont-family = Monaco", to: "config")
        try write("font-family = Courier\nbackground = #101010", to: "themes/Mine")

        let config = loader.load(isDark: true)

        #expect(config.fontFamilies == ["Menlo", "Monaco"])
        #expect(config.string("background") == "#101010")
    }

    @Test func themesFontListIsUsedWhenTheConfigGivesNone() throws {
        try write("theme = Mine", to: "config")
        try write("font-family = Courier", to: "themes/Mine")

        #expect(loader.load(isDark: true).fontFamilies == ["Courier"])
    }

    @Test func openingWithoutAnEditorFailsAfterWritingTheDefault() async throws {
        var opening = FileConfigLoader(directory: directory)

        opening.opener = ConfigFileOpener(editor: { nil }, openWith: { _, _ in })

        await #expect(throws: ConfigFileError.noEditor) {
            try await opening.openForEditing()
        }
        #expect(try String(contentsOf: directory.appending(path: "config"), encoding: .utf8) == DefaultConfig.text)
    }

    @Test func openingHandsTheConfigToThePlainTextEditor() async throws {
        let editor = URL(filePath: "/Applications/TextEdit.app")
        var opened: [URL] = []
        var opening = FileConfigLoader(directory: directory)

        opening.opener = ConfigFileOpener(editor: { editor }, openWith: { file, app in
            opened = [file, app]
        })

        try await opening.openForEditing()

        #expect(opened == [directory.appending(path: "config"), editor])
    }

    @Test func editorThatFailsIsSaid() async {
        var opening = FileConfigLoader(directory: directory)

        opening.opener = ConfigFileOpener(editor: { URL(filePath: "/Applications/TextEdit.app") }, openWith: { _, _ in
            throw CocoaError(.fileReadNoPermission)
        })

        await #expect {
            try await opening.openForEditing()
        } throws: { error in
            guard case ConfigFileError.notOpened = error else {
                return false
            }

            return true
        }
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

        let own = ["theme": ["light:Day,dark:Night"]]

        #expect(light == Config(values: ["theme": ["light:Day,dark:Night"], "background": ["#ffffff"]], own: own))
        #expect(dark == Config(values: ["theme": ["light:Day,dark:Night"], "background": ["#000000"]], own: own))
    }

    @Test func whatTheFileGivesIsKeptApartFromTheThemes() throws {
        try write("theme = Mine\npalette = 1=#111111", to: "config")
        try write("background = #101010\npalette = 1=#ffffff", to: "themes/Mine")

        let config = loader.load(isDark: true)

        #expect(config.own == ["theme": ["Mine"], "palette": ["1=#111111"]])
        #expect(config.values["palette"] == ["1=#ffffff", "1=#111111"])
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

    @Test func themeNamesAreThePersonsAndTheApps() throws {
        try write("", to: "themes/Mine")

        #expect(loader.themeNames() == ["Mine"])
        #expect(try makeLoaderWithBundledThemes().themeNames() == ["Mine", "Bundled Dark"])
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
        try write("font-family = \"Mono\nattention-sound = say \"hi\"", to: "config")

        let config = loader.load(isDark: true)

        #expect(config.string("font-family") == "\"Mono")
        #expect(config.string("attention-sound") == "say \"hi\"")
    }
}
