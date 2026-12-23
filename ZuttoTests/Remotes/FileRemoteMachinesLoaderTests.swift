//
//  FileRemoteMachinesLoaderTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// These tests read files, but only from a temporary folder each test creates and removes.
@MainActor
final class FileRemoteMachinesLoaderTests {
    private static let example = """
        {
          "machines": [
            { "name": "Playground", "destination": "playground" },
            { "name": "Build box", "destination": "ci@build.example.com", "enabled": false }
          ]
        }
        """

    private static let exampleMachines = [
        RemoteMachine.sample(name: "Playground", destination: "playground"),
        RemoteMachine.sample(name: "Build box", destination: "ci@build.example.com", isEnabled: false),
    ]

    private let folder: TemporaryFolder
    private let file: URL
    private let loader: FileRemoteMachinesLoader

    init() throws {
        folder = try TemporaryFolder()
        file = folder.url.appending(path: "remotes.json")
        loader = FileRemoteMachinesLoader(directory: folder.url)
    }

    @Test func missingFileGivesNoMachinesAndNoProblem() throws {
        #expect(try loader.load() == RemoteMachineList())
    }

    @Test func emptyFileGivesNoMachinesAndNoProblem() throws {
        try "\n".write(to: file, atomically: true, encoding: .utf8)

        #expect(try loader.load() == RemoteMachineList())
    }

    @Test func machinesAreReadFromTheFileInTheFolder() throws {
        try Self.example.write(to: file, atomically: true, encoding: .utf8)

        #expect(try loader.load() == RemoteMachineList(machines: Self.exampleMachines))
    }

    @Test func linkToTheFileIsFollowed() throws {
        let real = folder.url.appending(path: "dotfiles-remotes.json")

        try Self.example.write(to: real, atomically: true, encoding: .utf8)
        try FileManager.default.createSymbolicLink(at: file, withDestinationURL: real)

        #expect(try loader.load() == RemoteMachineList(machines: Self.exampleMachines))
    }

    @Test func whatIsLeftOutOfTheFileIsToldWithTheMachines() throws {
        try #"{ "machines": [{ "name": "Attic", "destination": "-oProxyCommand=x" }] }"#
            .write(to: file, atomically: true, encoding: .utf8)

        #expect(try loader.load() == RemoteMachineList(problems: [.badDestination(machine: "Attic", .startsWithDash)]))
    }

    @Test func fileThatIsNotJSONIsUnreadable() throws {
        try "machines = playground".write(to: file, atomically: true, encoding: .utf8)

        #expect {
            try loader.load()
        } throws: { error in
            guard case RemoteMachinesError.unreadable = error else {
                return false
            }

            return true
        }
    }

    @Test func folderWhereTheFileShouldBeIsInaccessibleAndSaidToBeOne() throws {
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: false)

        #expect(reasonItIsInaccessible()?.hasSuffix("Is a directory.") == true)
    }

    @Test func fileThatMayNotBeReadIsInaccessibleAndSaidToBeSo() throws {
        try Self.example.write(to: file, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: file.path)

        #expect(reasonItIsInaccessible()?.hasSuffix("Permission denied.") == true)
    }

    /// A link that leads nowhere is no missing file: a list that was read before it
    /// broke has to stay.
    @Test func linkThatLeadsToNoFileIsInaccessible() throws {
        try FileManager.default.createSymbolicLink(at: file, withDestinationURL: folder.url.appending(path: "gone.json"))

        #expect(reasonItIsInaccessible() == "It is a link to a file that is not there.")
    }

    /// A config folder that a dotfiles manager linked to a place that is not there now
    /// has a list, which cannot be reached: reading it as no machines would empty the
    /// list on a reload.
    @Test func configFolderThatIsALinkToNowhereIsInaccessible() throws {
        let link = folder.url.appending(path: "config")

        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: folder.url.appending(path: "unmounted"))

        let reason = reasonItIsInaccessible(with: FileRemoteMachinesLoader(directory: link))

        #expect(reason == "Zutto's config folder is a link to a folder that is not there.")
    }

    @Test func configFolderThatIsALinkToAFolderIsRead() throws {
        let link = folder.url.appending(path: "config")

        try Self.example.write(to: file, atomically: true, encoding: .utf8)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: folder.url)

        #expect(try FileRemoteMachinesLoader(directory: link).load() == RemoteMachineList(machines: Self.exampleMachines))
    }

    @Test func configFolderThatIsALinkToAFolderWithoutTheFileGivesNoMachines() throws {
        let link = folder.url.appending(path: "config")

        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: folder.url)

        #expect(try FileRemoteMachinesLoader(directory: link).load() == RemoteMachineList())
    }

    @Test func configFolderThatIsNotThereGivesNoMachines() throws {
        let missing = folder.url.appending(path: "config")

        #expect(try FileRemoteMachinesLoader(directory: missing).load() == RemoteMachineList())
    }

    /// Why the list cannot be opened, or `nil` when it is read, or fails another way.
    private func reasonItIsInaccessible(with loader: FileRemoteMachinesLoader? = nil) -> String? {
        let loader = loader ?? self.loader

        do {
            _ = try loader.load()

            return nil
        } catch .inaccessible(let reason) {
            return reason
        } catch {
            return nil
        }
    }

    // MARK: Changing it

    private static let off = RemotesEdit.change("Playground", MachineChange(isEnabled: false))
    private static let edited = example.replacing(#""playground" }"#, with: #""playground", "enabled": false }"#)

    private func text(of file: URL) throws -> String {
        String(decoding: try Data(contentsOf: file), as: UTF8.self)
    }

    private func expectNotChanged(_ edit: RemotesEdit = off, sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(throws: RemoteMachinesError.self, sourceLocation: sourceLocation) {
            try loader.edit(edit)
        }
    }

    @Test func changeIsWrittenAndNothingIsLeftBesideTheFile() throws {
        try Self.example.write(to: file, atomically: true, encoding: .utf8)
        try loader.edit(Self.off)

        #expect(try text(of: file) == Self.edited)
        #expect(try loader.load().machines.map(\.isEnabled) == [false, false])
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.url.path) == ["remotes.json"])
    }

    @Test func whatAnEditorSavedSinceTheListWasReadStays() throws {
        try Self.example.write(to: file, atomically: true, encoding: .utf8)
        _ = try loader.load()
        try "{\"machines\":[{\"name\":\"Playground\",\"destination\":\"moved\"}]}".write(to: file, atomically: true, encoding: .utf8)
        try loader.edit(Self.off)

        #expect(try text(of: file) == "{\"machines\":[{\"name\":\"Playground\",\"destination\":\"moved\",\"enabled\":false}]}")
    }

    /// The file is not even touched: another program may watch it.
    @Test func changeThatChangesNothingWritesNothing() throws {
        try Self.edited.write(to: file, atomically: true, encoding: .utf8)

        let before = try FileManager.default.attributesOfItem(atPath: file.path)

        try loader.edit(Self.off)

        let after = try FileManager.default.attributesOfItem(atPath: file.path)

        #expect(before[.systemFileNumber] as? Int == after[.systemFileNumber] as? Int)
        #expect(before[.modificationDate] as? Date == after[.modificationDate] as? Date)
    }

    @Test func changeThatIsRefusedLeavesTheFile() throws {
        for content in [Self.example.replacing("]", with: ""), Self.example.replacing("Playground", with: "Other")] {
            try content.write(to: file, atomically: true, encoding: .utf8)
            expectNotChanged()

            #expect(try text(of: file) == content)
        }
    }

    @Test func missingFileAndFolderAreMadeForAMachine() throws {
        let loader = FileRemoteMachinesLoader(directory: folder.url.appending(path: "new/zutto"))

        try loader.edit(.add(.sample()))

        #expect(try loader.load() == RemoteMachineList(machines: [.sample()]))
    }

    @Test func missingFileIsNotMadeForAnotherChange() {
        expectNotChanged()

        #expect(!FileManager.default.fileExists(atPath: file.path))
    }

    @Test func linkStaysAndItsFileChanges() throws {
        let real = folder.url.appending(path: "dotfiles-remotes.json")

        try Self.example.write(to: real, atomically: true, encoding: .utf8)
        try FileManager.default.createSymbolicLink(atPath: file.path, withDestinationPath: "dotfiles-remotes.json")
        try loader.edit(Self.off)

        #expect(try text(of: real) == Self.edited)
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: file.path) == "dotfiles-remotes.json")
    }

    @Test func linkToNowhereIsNeverReplaced() throws {
        try FileManager.default.createSymbolicLink(atPath: file.path, withDestinationPath: "missing")
        expectNotChanged(.add(.sample()))

        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: file.path) == "missing")
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.url.path) == ["remotes.json"])
    }

    @Test func folderThatIsALinkToNowhereIsNeverReplaced() throws {
        let link = folder.url.appending(path: "zutto")

        try FileManager.default.createSymbolicLink(atPath: link.path, withDestinationPath: "missing")

        #expect(throws: RemoteMachinesError.self) {
            try FileRemoteMachinesLoader(directory: link).edit(.add(.sample()))
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.url.path) == ["zutto"])
    }

    @Test(arguments: [0o400, 0o200])
    func fileThatCannotBeWrittenOrReadIsLeft(permissions: Int) throws {
        try Self.example.write(to: file, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: permissions], ofItemAtPath: file.path)
        expectNotChanged()
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)

        #expect(try text(of: file) == Self.example)
    }

    @Test func folderInTheFilesPlaceIsAnError() throws {
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: false)
        expectNotChanged(.add(.sample()))

        #expect(try FileManager.default.contentsOfDirectory(atPath: file.path).isEmpty)
    }

    @Test func permissionsTagsAndTheDateItWasMadeStay() throws {
        let made = Date(timeIntervalSince1970: 1_600_000_000)

        try Self.example.write(to: file, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o640, .creationDate: made], ofItemAtPath: file.path)
        try (file as NSURL).setResourceValue(["Zutto"], forKey: .tagNamesKey)
        try loader.edit(Self.off)

        let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
        let fresh = URL(filePath: file.path)

        #expect(attributes[.posixPermissions] as? Int == 0o640)
        #expect(attributes[.creationDate] as? Date == made)
        #expect(try fresh.resourceValues(forKeys: [.tagNamesKey]).tagNames == ["Zutto"])
        #expect(try text(of: file) == Self.edited)
    }

    // MARK: A file that changes meanwhile

    @Test func changeIsMadeAnewInWhatAnEditorSavedMeanwhile() throws {
        try "one".write(to: file, atomically: true, encoding: .utf8)

        var asked = 0

        try ConfigFile.change(file) { data in
            asked += 1

            if asked == 1 {
                try? "two".write(to: file, atomically: true, encoding: .utf8)
            }

            return data.map { $0 + Data("!".utf8) }
        }

        #expect(asked == 2)
        #expect(try text(of: file) == "two!")
    }

    @Test func fileThatKeepsChangingIsLeft() throws {
        try "0".write(to: file, atomically: true, encoding: .utf8)

        var asked = 0

        #expect(throws: ConfigFileError.unwritable(reason: "Another program keeps changing it.")) {
            try ConfigFile.change(file) { _ in
                asked += 1
                try? "\(asked)".write(to: file, atomically: true, encoding: .utf8)

                return Data("mine".utf8)
            }
        }
        #expect(try text(of: file) == "\(asked)")
    }
}
