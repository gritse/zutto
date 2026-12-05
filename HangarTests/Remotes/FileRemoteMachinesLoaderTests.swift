//
//  FileRemoteMachinesLoaderTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar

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

    @Test func folderWhereTheFileShouldBeIsInaccessible() throws {
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: false)

        #expect {
            try loader.load()
        } throws: { error in
            guard case RemoteMachinesError.inaccessible = error else {
                return false
            }

            return true
        }
    }
}
