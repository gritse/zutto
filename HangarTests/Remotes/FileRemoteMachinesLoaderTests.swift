//
//  FileRemoteMachinesLoaderTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import HangarKit
@testable import HangarRelay
@testable import HangarRelayTestSupport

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

        #expect(reason == "Hangar's config folder is a link to a folder that is not there.")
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
}
