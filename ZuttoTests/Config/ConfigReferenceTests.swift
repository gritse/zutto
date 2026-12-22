//
//  ConfigReferenceTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The table of settings, the reference written from it at the end of a config, and the
/// default config. The tests that write files do it in a temporary folder of their own.
@MainActor
final class ConfigReferenceTests {
    private let folder: TemporaryFolder

    init() throws {
        folder = try TemporaryFolder()
    }

    /// The words of a text, without the comment marks, one space between each: a long
    /// line of the reference is wrapped.
    private static func words(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).filter { $0 != "#" }.joined(separator: " ")
    }

    @Test func referenceListsEverySettingWithItsValuesDefaultAndMeaning() {
        let section = Self.words(ConfigReference.section)

        for setting in ConfigSetting.all {
            let entry = "\(setting.key) = \(setting.kind.allowed) (default: \(setting.defaultValue)"

            #expect(section.contains(Self.words(entry)), "\(setting.key)")
            #expect(section.contains(Self.words(setting.meaning)), "\(setting.key)")
        }

        #expect(ConfigReference.section.hasPrefix(ConfigReference.marker + "\n"))
    }

    /// Background sessions are on unless the config says otherwise, under their own
    /// name: the old one is gone from the reference.
    @Test func referenceListsBackgroundSessionsOnByDefault() {
        let section = Self.words(ConfigReference.section)

        #expect(section.contains("background-sessions = true | false (default: true)"))
        #expect(section.contains("Zutto Agent"))
        #expect(!section.contains("experimental-relay ="))
    }

    @Test func referenceListsWhatAProgramMayDoWithTheClipboard() {
        let section = Self.words(ConfigReference.section)

        #expect(section.contains("clipboard-read = ask | allow | deny (default: ask)"))
        #expect(section.contains("clipboard-write = allow | ask | deny (default: allow)"))
    }

    @Test func referenceListsTheUpdateSettings() {
        let section = Self.words(ConfigReference.section)

        #expect(section.contains("auto-update = check | off (default: check)"))
        #expect(section.contains("auto-update-channel = stable | beta (default: stable)"))
        #expect(section.contains("Check for Updates…"))
    }

    @Test func referenceListsTheWindowsSizeInCells() {
        let section = Self.words(ConfigReference.section)

        #expect(section.contains("window-width = a whole number, 0 or more (default: 0)"))
        #expect(section.contains("window-height = a whole number, 0 or more (default: 0)"))
    }

    @Test func referenceLinesAreShortButForALongWord() {
        for line in ConfigReference.section.split(separator: "\n") where line != ConfigReference.marker {
            #expect(line.count <= 88 || !line.dropFirst(2).trimmingCharacters(in: .whitespaces).contains(" "), "\(line)")
        }
    }

    @Test func referenceIsCommentsAlone() {
        let lines = ConfigReference.section.split(separator: "\n")

        #expect(lines.allSatisfy { $0.hasPrefix("#") })
        #expect(lines.compactMap(ConfigLine.init).isEmpty)
    }

    @Test func tableHasEveryKeyOnce() {
        let keys = ConfigSetting.all.map(\.key)

        #expect(Set(keys).count == keys.count)
    }

    @Test func everyKeybindActionTheReferenceNamesIsOneZuttoReads() {
        for name in AppCommand.configNames {
            #expect(AppCommand(configName: name) != nil, "\(name)")
        }
    }

    @Test func writingTheReferenceAgainReplacesTheOneThere() {
        let once = ConfigReference.replacingSection(in: "font-size = 15\n")
        let twice = ConfigReference.replacingSection(in: once)

        #expect(once == "font-size = 15\n\n" + ConfigReference.section)
        #expect(twice == once)
    }

    @Test func referenceAfterAnOlderOneKeepsWhatIsAboveIt() {
        let older = "font-size = 15\n\n\(ConfigReference.marker)\n# old-setting = true\n"

        #expect(ConfigReference.replacingSection(in: older) == "font-size = 15\n\n" + ConfigReference.section)
    }

    @Test func referenceIsFoundInAFileWithWindowsLineEnds() {
        let text = "font-size = 15\r\n\r\n\(ConfigReference.marker)\r\n# old-setting = true\r\n"

        #expect(ConfigReference.replacingSection(in: text) == "font-size = 15\n\n" + ConfigReference.section)
        #expect(ConfigReference.linesAbove(in: text) == ["font-size = 15", ""])
    }

    @Test func defaultConfigEndsWithTheReferenceAndSetsNothing() {
        let text = DefaultConfig.text

        #expect(text.hasSuffix(ConfigReference.section))
        #expect(text.hasPrefix(DefaultConfig.header))
        #expect(text.split(separator: "\n").compactMap(ConfigLine.init).isEmpty)
    }

    /// The one a Zutto before the settings window wrote is in people's configs.
    @Test func headerZuttoWroteIsKnownAlsoTheOneFromBefore() {
        let earlier = """
            # Zutto's config. Each line is `key = value`, as in Ghostty's config, and a line
            # that starts with `#` is a comment. Zutto ▸ Settings… (⌘,) opens this file, and
            # Reload Configuration (⇧⌘,) reads it again after a change.

            """

        #expect(DefaultConfig.isHeader(ConfigReference.linesAbove(in: DefaultConfig.text)))
        #expect(DefaultConfig.isHeader(ConfigReference.linesAbove(in: ConfigReference.replacingSection(in: earlier))))
        #expect(!DefaultConfig.isHeader(ConfigReference.linesAbove(in: earlier + "# mine\n")))
    }

    @Test func configWithTheReferenceReadsAsWithoutIt() throws {
        let settings = "font-size = 15\nkeybind = cmd+shift+n=new_workspace\n"

        try settings.write(to: folder.url.appending(path: "config"), atomically: true, encoding: .utf8)

        let without = FileConfigLoader(directory: folder.url).load(isDark: true)

        try ConfigReference.replacingSection(in: settings).write(to: folder.url.appending(path: "config"), atomically: true, encoding: .utf8)

        #expect(FileConfigLoader(directory: folder.url).load(isDark: true) == without)
    }

    @Test func defaultConfigIsWrittenWhereThereIsNone() throws {
        let file = folder.url.appending(path: "zutto/config")

        #expect(try DefaultConfig.writeIfMissing(to: file))
        #expect(try String(contentsOf: file, encoding: .utf8) == DefaultConfig.text)
    }

    @Test func defaultConfigLeavesTheFileALinkLeadsToAsItIs() throws {
        let target = folder.url.appending(path: "dotfiles/zutto-config")
        let link = folder.url.appending(path: "config")

        try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        try "font-size = 11".write(to: target, atomically: true, encoding: .utf8)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)

        #expect(try !DefaultConfig.writeIfMissing(to: link))
        #expect(try String(contentsOf: target, encoding: .utf8) == "font-size = 11")
    }

    @Test func linkThatLeadsNowhereIsNotReplacedByADefaultConfig() throws {
        let link = folder.url.appending(path: "config")

        try FileManager.default.createSymbolicLink(atPath: link.path, withDestinationPath: "dotfiles/missing")

        #expect(throws: ConfigFileError.danglingLink(path: link.path, target: folder.url.appending(path: "dotfiles/missing").standardizedFileURL.path)) {
            try DefaultConfig.writeIfMissing(to: link)
        }
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: link.path) == "dotfiles/missing")
    }

    @Test func writingAConfigThatIsALinkWritesTheFileItLeadsTo() throws {
        let target = folder.url.appending(path: "dotfiles/zutto-config")
        let link = folder.url.appending(path: "config")

        try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        try "".write(to: target, atomically: true, encoding: .utf8)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)

        try ConfigFile.write("font-size = 12\n", to: link)

        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: link.path) == target.path)
        #expect(try String(contentsOf: target, encoding: .utf8) == "font-size = 12\n")
    }

    @Test func defaultConfigLeavesAConfigThatIsThereAsItIs() throws {
        let file = folder.url.appending(path: "config")

        try "font-size = 11".write(to: file, atomically: true, encoding: .utf8)

        #expect(try !DefaultConfig.writeIfMissing(to: file))
        #expect(try String(contentsOf: file, encoding: .utf8) == "font-size = 11")
    }
}
