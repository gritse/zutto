//
//  GhosttyConfigImporterTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// These tests read and write files, but only in a temporary folder each test creates
/// and removes, which stands in for the person's home folder. What was asked is
/// remembered in defaults of their own, which are removed too.
@MainActor
final class GhosttyConfigImporterTests {
    private let folder: TemporaryFolder
    private let home: URL
    private let zutto: URL
    private let suite: String
    private let defaults: UserDefaults
    private let importer: GhosttyConfigImporter

    init() throws {
        folder = try TemporaryFolder()
        home = folder.url
        zutto = home.appending(path: ".config/zutto")
        suite = "ZuttoTests-\(UUID().uuidString)"
        defaults = try #require(UserDefaults(suiteName: suite))

        importer = GhosttyConfigImporter(
            zuttoDirectory: zutto,
            ghostty: GhosttyConfigFiles(home: home),
            defaults: defaults
        )
    }

    deinit {
        UserDefaults().removePersistentDomain(forName: suite)
    }

    private func write(_ text: String, to path: String) throws {
        let file = home.appending(path: path)

        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: file, atomically: true, encoding: .utf8)
    }

    private func read(_ path: String) throws -> String {
        try String(contentsOf: home.appending(path: path), encoding: .utf8)
    }

    private func exists(_ path: String) -> Bool {
        FileManager.default.fileExists(atPath: home.appending(path: path).path)
    }

    /// The settings Zutto reads from its own folder after a copy.
    private func loadZuttoConfig() -> Config {
        FileConfigLoader(directory: zutto).load(isDark: true)
    }

    // MARK: Whether there is anything to offer

    @Test func withoutAGhosttyConfigNothingIsOffered() {
        #expect(!importer.isAvailable)
    }

    @Test func ghosttyConfigWithASettingIsOffered() throws {
        try write("font-size = 15", to: ".config/ghostty/config")

        #expect(importer.isAvailable)
    }

    @Test func ghosttyConfigInApplicationSupportIsOfferedToo() throws {
        try write("font-size = 15", to: "Library/Application Support/com.mitchellh.ghostty/config.ghostty")

        #expect(importer.isAvailable)
    }

    @Test func templateWithNothingButCommentsIsNotOffered() throws {
        try write("# This is the configuration file for Ghostty.\n\n# font-size = 13\n", to: ".config/ghostty/config")

        #expect(!importer.isAvailable)
    }

    @Test func existingZuttoConfigMeansNoOffer() throws {
        try write("font-size = 15", to: ".config/ghostty/config")
        try write("font-size = 11", to: ".config/zutto/config")

        #expect(!importer.isAvailable)
    }

    @Test func defaultConfigZuttoWroteByItselfIsNoReasonNotToOffer() throws {
        try write("font-size = 15", to: ".config/ghostty/config")
        try write(DefaultConfig.text, to: ".config/zutto/config")

        #expect(importer.isAvailable)
    }

    @Test func ghosttyConfigWithNothingZuttoHasIsNotOffered() throws {
        try write("shell-integration-features = no-cursor\nshell-integration = zsh\nfont-size = big", to: ".config/ghostty/config")

        #expect(!importer.isAvailable)
    }

    @Test func offerThatWasMadeIsNotMadeAgain() throws {
        try write("font-size = 15", to: ".config/ghostty/config")

        importer.rememberOffer()

        #expect(!importer.isAvailable)
        #expect(!exists(".config/zutto/config"))
    }

    // MARK: Copying

    @Test func copyWritesGhosttysSettingsIntoZuttosConfig() throws {
        try write("font-size = 15\nkeybind = cmd+shift+n=new_workspace\nshell-integration-features = no-cursor\n", to: ".config/ghostty/config")

        try importer.copy()

        let config = loadZuttoConfig()

        #expect(config.string("font-size") == "15")
        #expect(config.keybindings[.newWorkspace] == KeyStroke(trigger: "cmd+shift+n"))

        // A setting Zutto does not have is left out of the file.
        #expect(try !read(".config/zutto/config").contains("shell-integration-features"))
    }

    @Test func copyReplacesTheDefaultConfigAndKeepsOneReferenceAtItsEnd() throws {
        try write("# Ghostty's comment\nfont-size = 15\ncursor-style = block\n", to: ".config/ghostty/config")
        try write(DefaultConfig.text, to: ".config/zutto/config")

        let summary = try importer.copy()
        let text = try read(".config/zutto/config")

        #expect(text == "font-size = 15\n\n" + ConfigReference.section)
        #expect(text.components(separatedBy: ConfigReference.marker).count == 2)
        #expect(summary == GhosttyImportSummary(copied: 1, unknownKeys: ["cursor-style"]))
    }

    @Test func personsOwnCommentsStayAboveTheCopiedSettings() throws {
        try write("font-size = 15", to: ".config/ghostty/config")
        try write("# My notes\n# font-size = 30\n\n" + ConfigReference.marker + "\n# old\n", to: ".config/zutto/config")

        #expect(importer.isAvailable)

        try importer.copy()

        #expect(try read(".config/zutto/config") == "# My notes\n# font-size = 30\n\nfont-size = 15\n\n" + ConfigReference.section)
    }

    @Test func configThatIsALinkIsWrittenThroughTheLink() throws {
        try write("font-size = 15", to: ".config/ghostty/config")
        try write("# mine\n", to: "dotfiles/zutto")
        try FileManager.default.createDirectory(at: zutto, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: zutto.appending(path: "config"), withDestinationURL: home.appending(path: "dotfiles/zutto"))

        try importer.copy()

        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: zutto.appending(path: "config").path) == home.appending(path: "dotfiles/zutto").path)
        #expect(try read("dotfiles/zutto") == "# mine\n\nfont-size = 15\n\n" + ConfigReference.section)
    }

    @Test func configThatIsALinkToNothingIsNotReplaced() throws {
        try write("font-size = 15", to: ".config/ghostty/config")
        try FileManager.default.createDirectory(at: zutto, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(atPath: zutto.appending(path: "config").path, withDestinationPath: "missing")

        #expect {
            try self.importer.copy()
        } throws: { error in
            guard case GhosttyImportError.unwritable = error else {
                return false
            }

            return true
        }
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: zutto.appending(path: "config").path) == "missing")
    }

    @Test func filesBeyondTheLimitAreSaidNotRead() throws {
        var lines = "font-size = 15\n"

        for index in 0..<70 {
            lines += "config-file = more-\(index)\n"
            try write("window-padding-x = \(index)", to: ".config/ghostty/more-\(index)")
        }

        try write(lines, to: ".config/ghostty/config")

        let summary = try importer.copy()

        // Four default places, and 60 of the 70 files they name.
        #expect(summary.filesNotRead == 10)
    }

    @Test func bothGhosttyLocationsAreJoinedInTheOrderGhosttyReadsThem() throws {
        try write("font-size = 15\nwindow-padding-x = 4", to: ".config/ghostty/config")
        try write("font-size = 18", to: "Library/Application Support/com.mitchellh.ghostty/config")

        try importer.copy()

        let config = loadZuttoConfig()

        // The later file wins, as it does in Ghostty.
        #expect(config.string("font-size") == "18")
        #expect(config.string("window-padding-x") == "4")
    }

    @Test func fileThatSetsNothingIsLeftOutOfTheCopy() throws {
        try write("font-size = 15", to: ".config/ghostty/config")
        try write("# This is the configuration file for Ghostty.\n# font-size = 13\n", to: "Library/Application Support/com.mitchellh.ghostty/config.ghostty")

        try importer.copy()

        let text = try read(".config/zutto/config")

        #expect(text == "font-size = 15\n\n" + ConfigReference.section)
    }

    @Test func includedFilesAreCopiedInAfterTheFileThatNamesThem() throws {
        try write("config-file = extra/keys\nfont-size = 15\nconfig-file = ?missing", to: ".config/ghostty/config")
        try write("font-size = 20\nkeybind = cmd+shift+n=new_workspace", to: ".config/ghostty/extra/keys")

        try importer.copy()

        let text = try read(".config/zutto/config")
        let config = loadZuttoConfig()

        #expect(!text.contains("config-file"))
        #expect(config.string("font-size") == "20")
        #expect(config.keybindings[.newWorkspace] == KeyStroke(trigger: "cmd+shift+n"))
    }

    @Test func includedFileWinsOverALaterDefaultFileAsInGhostty() throws {
        try write("config-file = extra", to: ".config/ghostty/config")
        try write("font-size = 14", to: ".config/ghostty/extra")
        try write("font-size = 12", to: "Library/Application Support/com.mitchellh.ghostty/config")

        try importer.copy()

        // Ghostty reads both default files first and the included file after them.
        #expect(loadZuttoConfig().string("font-size") == "14")
    }

    @Test func quotedThemeAndQuotedIncludeAreReadWithoutTheirQuotes() throws {
        try write("theme = \"My Dark\"\nconfig-file = \"more\"", to: ".config/ghostty/config")
        try write("font-size = 16", to: ".config/ghostty/more")
        try write("background = #101010", to: ".config/ghostty/themes/My Dark")

        try importer.copy()

        let config = loadZuttoConfig()

        #expect(try read(".config/zutto/themes/My Dark") == "background = #101010")
        #expect(config.string("background") == "#101010")
        #expect(config.string("font-size") == "16")
    }

    @Test func failureMessagesAreInWords() {
        #expect(GhosttyImportError.unwritable(reason: "disk full").message == "The settings could not be written: disk full")
        #expect(GhosttyImportError.nothingToCopy.message == "No Ghostty settings were found.")
    }

    @Test func filesThatIncludeEachOtherDoNotGoOnForEver() throws {
        try write("font-size = 15\nconfig-file = other", to: ".config/ghostty/config")
        try write("config-file = config", to: ".config/ghostty/other")

        try importer.copy()

        #expect(loadZuttoConfig().string("font-size") == "15")
    }

    @Test func themeFromGhosttysOwnThemesFolderIsCopiedWithTheConfig() throws {
        try write("theme = light:My Light,dark:My Dark", to: ".config/ghostty/config")
        try write("background = #ffffff", to: ".config/ghostty/themes/My Light")
        try write("background = #101010", to: ".config/ghostty/themes/My Dark")
        try write("background = #abcdef", to: ".config/ghostty/themes/Unused")

        try importer.copy()

        #expect(try read(".config/zutto/themes/My Light") == "background = #ffffff")
        #expect(try read(".config/zutto/themes/My Dark") == "background = #101010")
        #expect(!exists(".config/zutto/themes/Unused"))
        #expect(loadZuttoConfig().string("background") == "#101010")
    }

    @Test func themeThatComesWithGhosttyNeedsNoCopy() throws {
        try write("theme = Xcode Dark hc", to: ".config/ghostty/config")

        try importer.copy()

        #expect(exists(".config/zutto/config"))
        #expect(!exists(".config/zutto/themes"))
    }

    @Test func themeZuttoAlreadyHasIsLeftAsItIs() throws {
        try write("theme = Mine", to: ".config/ghostty/config")
        try write("background = #101010", to: ".config/ghostty/themes/Mine")
        try write("background = #202020", to: ".config/zutto/themes/Mine")

        try importer.copy()

        #expect(try read(".config/zutto/themes/Mine") == "background = #202020")
    }

    @Test func copyNeverReplacesAConfigZuttoAlreadyHas() throws {
        try write("font-size = 15", to: ".config/ghostty/config")
        try write("font-size = 11", to: ".config/zutto/config")

        #expect(throws: GhosttyImportError.zuttoConfigExists) {
            try self.importer.copy()
        }

        #expect(try read(".config/zutto/config") == "font-size = 11")
    }

    @Test func copyWithoutGhosttySettingsFailsAndWritesNothing() throws {
        #expect(throws: GhosttyImportError.nothingToCopy) {
            try self.importer.copy()
        }

        #expect(!exists(".config/zutto"))
    }

    @Test func ghosttysOwnFilesAreLeftAsTheyWere() throws {
        try write("font-size = 15\nconfig-file = more", to: ".config/ghostty/config")
        try write("theme = Mine", to: ".config/ghostty/more")
        try write("background = #101010", to: ".config/ghostty/themes/Mine")

        try importer.copy()

        #expect(try read(".config/ghostty/config") == "font-size = 15\nconfig-file = more")
        #expect(try read(".config/ghostty/more") == "theme = Mine")
        #expect(try read(".config/ghostty/themes/Mine") == "background = #101010")
    }

    // MARK: Where Ghostty keeps its files

    @Test func ghosttysFilesAreReadInGhosttysOrder() {
        let files = GhosttyConfigFiles(home: URL(filePath: "/Users/me"))

        #expect(files.configs.map(\.path) == [
            "/Users/me/.config/ghostty/config",
            "/Users/me/.config/ghostty/config.ghostty",
            "/Users/me/Library/Application Support/com.mitchellh.ghostty/config",
            "/Users/me/Library/Application Support/com.mitchellh.ghostty/config.ghostty",
        ])
        #expect(files.themes.path == "/Users/me/.config/ghostty/themes")
    }
}
