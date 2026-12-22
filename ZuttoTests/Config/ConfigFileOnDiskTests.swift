//
//  ConfigFileOnDiskTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoRelayTestSupport

/// Changing settings in the config file itself, through the loader the app has, in a
/// temporary folder each test makes.
@MainActor
final class ConfigFileOnDiskTests {
    private let folder: TemporaryFolder
    private let loader: FileConfigLoader

    private var config: URL { folder.url.appending(path: "config") }

    init() throws {
        folder = try TemporaryFolder()
        loader = FileConfigLoader(directory: folder.url)
    }

    private func write(_ text: String, to file: URL) throws {
        try Data(text.utf8).write(to: file)
    }

    private func text(of file: URL) throws -> String {
        String(decoding: try Data(contentsOf: file), as: UTF8.self)
    }

    @Test func changeIsReadBack() throws {
        try write("# mine\ntheme = A\n", to: config)

        try loader.edit([.set(key: "font-size", value: "14"), .setFonts(["Menlo", "Monaco"]), .setPaletteColor(index: 3, color: "#abcdef")])

        let loaded = loader.load(isDark: true)

        #expect(loaded.string("font-size") == "14")
        #expect(loaded.fontFamilies == ["Menlo", "Monaco"])
        #expect(loaded.strings("palette") == ["3=#abcdef"])
        #expect(try text(of: config) == "# mine\ntheme = A\nfont-size = 14\nfont-family = Menlo\nfont-family = Monaco\npalette = 3=#abcdef\n")
    }

    @Test func whatAnEditorSavedMeanwhileStays() throws {
        try write("theme = A\n", to: config)
        try loader.edit([.set(key: "font-size", value: "14")])

        try write("# new\ntheme = B\nfont-size = 14\nbackground = #000000\n", to: config)
        try loader.edit([.set(key: "font-size", value: "15")])

        #expect(try text(of: config) == "# new\ntheme = B\nfont-size = 15\nbackground = #000000\n")
    }

    @Test func nothingIsLeftBesideTheFile() throws {
        try write("theme = A\n", to: config)
        try loader.edit([.set(key: "theme", value: "B")])

        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.url.path) == ["config"])
    }

    // MARK: No file

    @Test func missingFileAndFolderAreMade() throws {
        let loader = FileConfigLoader(directory: folder.url.appending(path: "new/zutto"))

        try loader.edit([.set(key: "font-size", value: "14")])

        #expect(loader.load(isDark: true).string("font-size") == "14")
    }

    @Test func missingFileIsNotMadeForNothing() throws {
        try loader.edit([.reset(key: "font-size")])

        #expect(!FileManager.default.fileExists(atPath: config.path))
    }

    // MARK: Links

    @Test func linkStaysAndItsFileChanges() throws {
        let real = folder.url.appending(path: "dotfiles/zutto-config")

        try FileManager.default.createDirectory(at: real.deletingLastPathComponent(), withIntermediateDirectories: true)
        try write("theme = A\n", to: real)
        try FileManager.default.createSymbolicLink(atPath: folder.url.appending(path: "second").path, withDestinationPath: "dotfiles/zutto-config")
        try FileManager.default.createSymbolicLink(atPath: config.path, withDestinationPath: "second")

        try loader.edit([.set(key: "theme", value: "B")])

        #expect(try text(of: real) == "theme = B\n")
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: config.path) == "second")
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: folder.url.appending(path: "second").path) == "dotfiles/zutto-config")
    }

    /// `..` in a link is about the folder the link is in on the disk, and not the one its
    /// path was written with.
    @Test func linkInALinkedFolderLeadsWhereTheSystemSays() throws {
        let manager = FileManager.default
        let home = folder.url

        try manager.createDirectory(at: home.appending(path: "dotfiles/zutto"), withIntermediateDirectories: true)
        try manager.createDirectory(at: home.appending(path: "dotfiles/shared"), withIntermediateDirectories: true)
        try manager.createDirectory(at: home.appending(path: "shared"), withIntermediateDirectories: true)
        try write("theme = right\n", to: home.appending(path: "dotfiles/shared/config"))
        try write("theme = wrong\n", to: home.appending(path: "shared/config"))
        try manager.createSymbolicLink(atPath: home.appending(path: "zutto").path, withDestinationPath: "dotfiles/zutto")
        try manager.createSymbolicLink(atPath: home.appending(path: "dotfiles/zutto/config").path, withDestinationPath: "../shared/config")

        try FileConfigLoader(directory: home.appending(path: "zutto")).edit([.set(key: "theme", value: "new")])

        #expect(try text(of: home.appending(path: "dotfiles/shared/config")) == "theme = new\n")
        #expect(try text(of: home.appending(path: "shared/config")) == "theme = wrong\n")
    }

    @Test func linkToNothingIsAnErrorAndStays() throws {
        try FileManager.default.createSymbolicLink(atPath: config.path, withDestinationPath: "dotfiles/missing")

        #expect(throws: ConfigFileError.danglingLink(path: config.path, target: folder.url.appending(path: "dotfiles/missing").path)) {
            try loader.edit([.set(key: "theme", value: "B")])
        }
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: config.path) == "dotfiles/missing")
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.url.path) == ["config"])
    }

    /// What is missing is named, and not a link on the way there.
    @Test func linkToALinkToNothingNamesWhatIsMissing() throws {
        try FileManager.default.createSymbolicLink(atPath: config.path, withDestinationPath: "second")
        try FileManager.default.createSymbolicLink(atPath: folder.url.appending(path: "second").path, withDestinationPath: "missing")

        #expect(throws: ConfigFileError.danglingLink(path: config.path, target: folder.url.appending(path: "missing").path)) {
            try loader.edit([.set(key: "theme", value: "B")])
        }
    }

    /// Read as text, `d/..` is the folder `d` is in, and the link leads to itself.
    @Test func linkThroughALinkedFolderToNothingIsAnError() throws {
        let manager = FileManager.default

        try manager.createDirectory(at: folder.url.appending(path: "elsewhere/inner"), withIntermediateDirectories: true)
        try manager.createSymbolicLink(atPath: folder.url.appending(path: "d").path, withDestinationPath: "elsewhere/inner")
        try manager.createSymbolicLink(atPath: config.path, withDestinationPath: "d/../config")

        #expect {
            try loader.edit([.set(key: "theme", value: "B")])
        } throws: { error in
            guard case ConfigFileError.danglingLink = error else {
                return false
            }

            return true
        }
        #expect(try manager.destinationOfSymbolicLink(atPath: config.path) == "d/../config")
    }

    @Test func linksThatGoRoundAreNoMissingFile() throws {
        try FileManager.default.createSymbolicLink(atPath: config.path, withDestinationPath: "second")
        try FileManager.default.createSymbolicLink(atPath: folder.url.appending(path: "second").path, withDestinationPath: "config")

        #expect(throws: ConfigFileError.unreadable(reason: String(cString: strerror(ELOOP)))) {
            try loader.edit([.set(key: "theme", value: "B")])
        }
    }

    // MARK: Files that are not Zutto's to replace

    private func setPermissions(_ permissions: Int, of file: URL) throws {
        try FileManager.default.setAttributes([.posixPermissions: permissions], ofItemAtPath: file.path)
    }

    @Test func fileThatCannotBeReadIsNoMissingOne() throws {
        try write("theme = A\n", to: config)
        try setPermissions(0o200, of: config)

        #expect {
            try loader.edit([.set(key: "theme", value: "B")])
        } throws: { error in
            guard case ConfigFileError.unreadable = error else {
                return false
            }

            return true
        }

        try setPermissions(0o600, of: config)

        #expect(try text(of: config) == "theme = A\n")
    }

    @Test func folderInTheFilesPlaceIsAnError() throws {
        try FileManager.default.createDirectory(at: config, withIntermediateDirectories: false)

        #expect {
            try loader.edit([.set(key: "theme", value: "B")])
        } throws: { error in
            guard case ConfigFileError.unreadable = error else {
                return false
            }

            return true
        }
    }

    @Test func writeThatFailsLeavesTheFileAndNothingBesideIt() throws {
        try write("theme = A\n", to: config)
        try setPermissions(0o500, of: folder.url)

        #expect {
            try loader.edit([.set(key: "theme", value: "B")])
        } throws: { error in
            guard case ConfigFileError.unwritable = error else {
                return false
            }

            return true
        }

        try setPermissions(0o700, of: folder.url)

        #expect(try text(of: config) == "theme = A\n")
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.url.path) == ["config"])
    }

    @Test func readOnlyFileIsNotWritten() throws {
        try write("theme = A\n", to: config)
        try setPermissions(0o400, of: config)

        #expect {
            try loader.edit([.set(key: "theme", value: "B")])
        } throws: { error in
            guard case ConfigFileError.unwritable = error else {
                return false
            }

            return true
        }
        #expect(try text(of: config) == "theme = A\n")
    }

    // MARK: What belongs to the file

    @Test(arguments: [0o600, 0o640, 0o644])
    func permissionsStay(permissions: Int) throws {
        try write("theme = A\n", to: config)
        try setPermissions(permissions, of: config)

        try loader.edit([.set(key: "theme", value: "B")])

        #expect(try FileManager.default.attributesOfItem(atPath: config.path)[.posixPermissions] as? Int == permissions)
    }

    @Test func extendedAttributesAndTheDateItWasMadeStay() throws {
        let made = Date(timeIntervalSince1970: 1_600_000_000)
        let name = "com.secfolder.Zutto.test"

        try write("theme = A\n", to: config)
        try FileManager.default.setAttributes([.creationDate: made], ofItemAtPath: config.path)
        #expect(setxattr(config.path, name, "x", 1, 0, 0) == 0)

        try loader.edit([.set(key: "theme", value: "B")])

        #expect(try text(of: config) == "theme = B\n")
        #expect(getxattr(config.path, name, nil, 0, 0, 0) == 1)
        #expect(try FileManager.default.attributesOfItem(atPath: config.path)[.creationDate] as? Date == made)
    }

    @Test func changeOfNothingLeavesTheFilesDate() throws {
        let date = Date(timeIntervalSince1970: 1_600_000_000)

        try write("theme = A\n", to: config)
        try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: config.path)

        try loader.edit([.set(key: "theme", value: "A"), .reset(key: "font-size")])

        #expect(try FileManager.default.attributesOfItem(atPath: config.path)[.modificationDate] as? Date == date)
    }
}
