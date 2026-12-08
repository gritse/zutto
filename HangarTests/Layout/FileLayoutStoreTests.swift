//
//  FileLayoutStoreTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// These tests read and write files, but only in a temporary folder each test creates and removes.
@MainActor
final class FileLayoutStoreTests {
    private let folder: TemporaryFolder
    private let directory: URL
    private let file: URL
    private let store: FileLayoutStore

    private let layout = SavedLayout(
        workspaces: [
            SavedWorkspace(
                id: 2,
                name: "Build server",
                tabs: [SavedTab(number: 1), SavedTab(number: 3, name: "Deploy")],
                selectedTab: 3,
                createdTabCount: 3
            ),
        ],
        selection: 2,
        createdCount: 4
    )

    init() throws {
        folder = try TemporaryFolder()
        directory = folder.url
        file = directory.appending(path: "Hangar/layout.json")
        store = FileLayoutStore(file: file)
    }

    /// Puts a folder named `path` into the temporary folder and returns it.
    @discardableResult
    private func makeFolder(_ path: String) throws -> URL {
        let folder = directory.appending(path: path)

        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        return folder
    }

    private func isSymbolicLink(_ url: URL) throws -> Bool {
        try FileManager.default.attributesOfItem(atPath: url.path)[.type] as? FileAttributeType == .typeSymbolicLink
    }

    private func exists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path)
    }

    // MARK: Reading and writing

    @Test func nothingSavedLoadsAsNothing() throws {
        #expect(try store.load() == nil)
    }

    @Test func savedLayoutLoadsBackTheSame() throws {
        try store.save(layout)

        #expect(try store.load() == layout)
    }

    @Test func savingCreatesTheFolder() throws {
        try store.save(layout)

        #expect(exists(file))
    }

    @Test func savingReplacesWhatWasSaved() throws {
        var changed = layout

        changed.workspaces[0].name = nil
        changed.selection = nil

        try store.save(layout)
        try store.save(changed)

        #expect(try store.load() == changed)
    }

    @Test func tabDirectoriesAreSavedAndLoaded() throws {
        var withDirectory = layout

        withDirectory.workspaces[0].tabs[1].directory = "/Users/me/My Project"

        try store.save(withDirectory)

        #expect(try store.load()?.workspaces[0].tabs.map(\.directory) == [nil, "/Users/me/My Project"])
    }

    @Test func fileSavedBeforeDirectoriesExistedStillLoads() throws {
        let older = """
            {
              "createdCount" : 1,
              "selection" : 1,
              "version" : 1,
              "workspaces" : [
                { "createdTabCount" : 1, "id" : 1, "selectedTab" : 1, "tabs" : [ { "number" : 1 } ] }
              ]
            }
            """

        try makeFolder("Hangar")
        try Data(older.utf8).write(to: file)

        let loaded = try store.load()

        #expect(loaded?.workspaces[0].tabs == [SavedTab(number: 1)])
    }

    @Test func claudeSessionsAreSavedAndLoaded() throws {
        var withSessions = layout

        withSessions.workspaces[0].tabs[0].claude = SavedClaudeSession(id: "b7300cd9-e472-49ee-bd42-1f06a7111317")
        withSessions.workspaces[0].tabs[1].claude = SavedClaudeSession(
            id: "f0fea11f-eece-4685-973c-0e069bb8134f",
            configFolder: "/Users/me/.claude-work"
        )

        try store.save(withSessions)

        #expect(try store.load() == withSessions)
    }

    /// The session a tab runs in is written with its tab, as its id and the name of
    /// the folder its socket is in, and a tab without one is written without.
    @Test func sessionsOfTabsAreSavedAndLoaded() throws {
        var withSessions = layout

        // On a machine: this Mac's are its catalog's, and a file's are read without
        // them (`LayoutCatalogViewTests`).
        withSessions.version = SavedLayout.versionWithMachines
        withSessions.workspaces[0].machine = "Playground"
        withSessions.workspaces[0].tabs[0].session = SavedSession(id: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE", folder: "hangar", machine: "Playground", seen: "done")
        withSessions.workspaces[0].tabs[1].session = SavedSession(id: "11111111-2222-3333-4444-555555555555", folder: "hangar-debug", machine: "Playground")

        try store.save(withSessions)

        let written = try String(contentsOf: file, encoding: .utf8)

        #expect(try store.load() == withSessions)
        #expect(written.contains(#""folder" : "hangar-debug""#))
        #expect(written.contains(#""id" : "11111111-2222-3333-4444-555555555555""#))
        #expect(written.components(separatedBy: #""session""#).count == 3)
        #expect(written.components(separatedBy: #""seen""#).count == 2)
        #expect(written.contains(#""seen" : "done""#))
    }

    /// A file from before tabs ran in sessions has no such entry, and is of the same
    /// version: its tabs come back without a session.
    @Test func fileSavedBeforeTabsRanInSessionsStillLoads() throws {
        let older = """
            {
              "createdCount" : 1,
              "selection" : 1,
              "version" : 1,
              "workspaces" : [
                { "createdTabCount" : 1, "id" : 1, "selectedTab" : 1, "tabs" : [ { "directory" : "/work", "number" : 1 } ] }
              ]
            }
            """

        try makeFolder("Hangar")
        try Data(older.utf8).write(to: file)

        #expect(try store.load()?.workspaces[0].tabs == [SavedTab(number: 1, directory: "/work")])
        #expect(SavedLayout.versionWithoutMachines == 1)
    }

    /// Between 0.1 and 0.2 a session was kept as two values beside the tab's others.
    /// Such a file is not damaged: it loads, and its tabs come back without a session.
    @Test func fileSavedWithASessionInTheOlderShapeLoadsWithoutTheSession() throws {
        let older = """
            {
              "createdCount" : 1,
              "selection" : 1,
              "version" : 1,
              "workspaces" : [
                {
                  "createdTabCount" : 1,
                  "id" : 1,
                  "selectedTab" : 1,
                  "tabs" : [
                    {
                      "claudeConfigFolder" : "/Users/me/.claude-work",
                      "claudeSession" : "b7300cd9-e472-49ee-bd42-1f06a7111317",
                      "number" : 1
                    }
                  ]
                }
              ]
            }
            """

        try makeFolder("Hangar")
        try Data(older.utf8).write(to: file)

        let loaded = try store.load()

        #expect(loaded?.workspaces[0].tabs == [SavedTab(number: 1)])
    }

    @Test func iconAndColorOfAWorkspaceAreWrittenAndReadBack() throws {
        var layout = layout

        layout.workspaces[0].icon = "hammer"
        layout.workspaces[0].color = "orange"

        try store.save(layout)

        #expect(try store.load() == layout)
    }

    @Test func workspaceWithTheDefaultIconIsWrittenWithoutIconOrColor() throws {
        try store.save(layout)

        let text = try String(contentsOf: file, encoding: .utf8)

        #expect(!text.contains("\"icon\""))
        #expect(!text.contains("\"color\""))
    }

    // MARK: A file that cannot be read

    @Test func damagedFileFailsToLoad() throws {
        try makeFolder("Hangar")
        try Data("not a layout".utf8).write(to: file)

        #expect(throws: LayoutError.self) {
            try self.store.load()
        }
    }

    @Test func damagedFileIsSetAsideSoSavingDoesNotDestroyIt() throws {
        let aside = directory.appending(path: "Hangar/layout.unreadable.json")

        try makeFolder("Hangar")
        try Data("not a layout".utf8).write(to: file)

        _ = try? store.load()
        try store.save(layout)

        #expect(try String(contentsOf: aside, encoding: .utf8) == "not a layout")
        #expect(try store.load() == layout)
    }

    @Test func damagedFileIsReportedAsUnreadable() throws {
        try makeFolder("Hangar")
        try Data("not a layout".utf8).write(to: file)

        do {
            _ = try store.load()

            Issue.record("A damaged file loaded without an error.")
        } catch {
            guard case .unreadable = error else {
                Issue.record("Expected an unreadable layout, got \(error).")

                return
            }
        }
    }

    // MARK: Workspaces on other machines

    /// A layout with a workspace on a machine is written as version 2, with the
    /// machine by its name, and read back as it was.
    @Test func layoutWithAWorkspaceOnAMachineIsWrittenAsVersionTwoAndReadBack() throws {
        let session = SavedSession(id: "11111111-2222-3333-4444-555555555555", folder: "hangar-debug", machine: "Playground")

        let remote = SavedLayout(
            version: 2,
            workspaces: [
                SavedWorkspace(id: 1, tabs: [SavedTab(number: 1)], selectedTab: 1, createdTabCount: 1),
                SavedWorkspace(id: 2, machine: "Playground", tabs: [SavedTab(number: 1, session: session)], selectedTab: 1, createdTabCount: 1),
            ],
            selection: 2,
            createdCount: 2
        )

        try store.save(remote)

        let written = try String(contentsOf: file, encoding: .utf8)

        #expect(written.contains(#""version" : 2"#))
        #expect(written.components(separatedBy: #""machine" : "Playground""#).count == 3)
        #expect(!written.contains("destination"))
        #expect(try store.load() == remote)
    }

    /// A file from before workspaces could be on a machine has no such entries, and
    /// its workspaces are on this Mac.
    @Test func fileWithoutMachinesReadsAsWorkspacesOnThisMac() throws {
        try store.save(layout)

        let written = try String(contentsOf: file, encoding: .utf8)

        #expect(written.contains(#""version" : 1"#))
        #expect(!written.contains("machine"))
        #expect(try store.load()?.workspaces.map(\.machine) == [String?](repeating: nil, count: layout.workspaces.count))
    }

    // MARK: A file that must be left alone

    @Test func fileFromANewerVersionFailsToLoad() throws {
        var newer = layout

        newer.version = SavedLayout.currentVersion + 1

        try store.save(newer)

        #expect(throws: LayoutError.inaccessible(reason: "It was written by a newer version of Hangar.")) {
            try self.store.load()
        }
    }

    @Test func fileFromANewerVersionStaysWhereItIs() throws {
        var newer = layout

        newer.version = SavedLayout.currentVersion + 1

        try store.save(newer)

        let before = try Data(contentsOf: file)

        _ = try? store.load()

        #expect(try Data(contentsOf: file) == before)
        #expect(!exists(directory.appending(path: "Hangar/layout.unreadable.json")))
    }

    @Test func newerFileThatThisVersionCannotDecodeStillCountsAsNewer() throws {
        // A later format may change what the other keys hold.
        try makeFolder("Hangar")
        try Data(#"{ "version" : 99, "workspaces" : "something else" }"#.utf8).write(to: file)

        #expect(throws: LayoutError.inaccessible(reason: "It was written by a newer version of Hangar.")) {
            try self.store.load()
        }

        #expect(exists(file))
    }

    @Test func fileThatCannotBeOpenedStaysWhereItIs() throws {
        try store.save(layout)
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: file.path)

        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: file.path)
        }

        do {
            _ = try store.load()

            Issue.record("A file that cannot be opened loaded without an error.")
        } catch {
            guard case .inaccessible = error else {
                Issue.record("Expected an inaccessible layout, got \(error).")

                return
            }
        }

        #expect(exists(file))
        #expect(!exists(directory.appending(path: "Hangar/layout.unreadable.json")))
    }

    // MARK: Symbolic links

    @Test func savingThroughALinkedFileWritesToTheFileItPointsTo() throws {
        let real = try makeFolder("dotfiles").appending(path: "layout.json")

        try makeFolder("Hangar")
        try Data("{}".utf8).write(to: real)
        try FileManager.default.createSymbolicLink(atPath: file.path, withDestinationPath: "../dotfiles/layout.json")

        try store.save(layout)

        #expect(try isSymbolicLink(file))
        #expect(try FileLayoutStore(file: real).load() == layout)
        #expect(try store.load() == layout)
    }

    @Test func savingThroughALinkToAMissingFileCreatesThatFile() throws {
        let real = try makeFolder("dotfiles").appending(path: "layout.json")

        try makeFolder("Hangar")
        try FileManager.default.createSymbolicLink(atPath: file.path, withDestinationPath: "../dotfiles/layout.json")

        #expect(try store.load() == nil)

        try store.save(layout)

        #expect(try isSymbolicLink(file))
        #expect(try FileLayoutStore(file: real).load() == layout)
    }

    @Test func savingThroughALinkToALinkFollowsBoth() throws {
        let real = try makeFolder("dotfiles").appending(path: "layout.json")
        let middle = directory.appending(path: "dotfiles/middle.json")

        try makeFolder("Hangar")
        try FileManager.default.createSymbolicLink(atPath: middle.path, withDestinationPath: real.path)
        try FileManager.default.createSymbolicLink(atPath: file.path, withDestinationPath: "../dotfiles/middle.json")

        try store.save(layout)

        #expect(try isSymbolicLink(file))
        #expect(try isSymbolicLink(middle))
        #expect(try FileLayoutStore(file: real).load() == layout)
    }

    @Test func linksThatLeadInACircleAreNeitherReadNorWrittenOver() throws {
        let other = directory.appending(path: "Hangar/other.json")

        try makeFolder("Hangar")
        try FileManager.default.createSymbolicLink(atPath: file.path, withDestinationPath: "other.json")
        try FileManager.default.createSymbolicLink(atPath: other.path, withDestinationPath: "layout.json")

        #expect(throws: LayoutError.self) {
            try self.store.load()
        }

        #expect(throws: LayoutError.self) {
            try self.store.save(self.layout)
        }

        // Before, the write replaced one of the links with a file.
        #expect(try isSymbolicLink(file))
        #expect(try isSymbolicLink(other))
    }

    @Test func linksThatLeadInACircleAreLeftAloneNotSetAside() throws {
        let other = directory.appending(path: "Hangar/other.json")

        try makeFolder("Hangar")
        try FileManager.default.createSymbolicLink(atPath: file.path, withDestinationPath: "other.json")
        try FileManager.default.createSymbolicLink(atPath: other.path, withDestinationPath: "layout.json")

        do {
            _ = try store.load()

            Issue.record("Links that lead in a circle loaded without an error.")
        } catch {
            guard case .inaccessible = error else {
                Issue.record("Expected an inaccessible layout, got \(error).")

                return
            }
        }

        #expect(!exists(directory.appending(path: "Hangar/layout.unreadable.json")))
    }

    @Test func chainOfEightLinksIsFollowedAndANinthIsRefused() throws {
        let folder = try makeFolder("Hangar")
        let real = folder.appending(path: "real.json")

        // layout.json -> link1.json -> ... -> link7.json -> real.json: eight links.
        var destination = "real.json"

        for number in (1...7).reversed() {
            let link = folder.appending(path: "link\(number).json")

            try FileManager.default.createSymbolicLink(atPath: link.path, withDestinationPath: destination)

            destination = "link\(number).json"
        }

        try FileManager.default.createSymbolicLink(atPath: file.path, withDestinationPath: destination)

        try store.save(layout)

        #expect(try FileLayoutStore(file: real).load() == layout)

        // One more link in front makes nine.
        let longer = FileLayoutStore(file: folder.appending(path: "ninth.json"))

        try FileManager.default.createSymbolicLink(
            atPath: folder.appending(path: "ninth.json").path,
            withDestinationPath: "layout.json"
        )

        #expect(throws: LayoutError.self) {
            try longer.load()
        }
    }

    @Test func savingIntoALinkedFolderWritesIntoTheFolderItPointsTo() throws {
        let real = try makeFolder("dotfiles/Hangar")

        try FileManager.default.createSymbolicLink(
            atPath: directory.appending(path: "Hangar").path,
            withDestinationPath: "dotfiles/Hangar"
        )

        try store.save(layout)

        #expect(try isSymbolicLink(directory.appending(path: "Hangar")))
        #expect(try FileLayoutStore(file: real.appending(path: "layout.json")).load() == layout)
    }

    @Test func damagedLinkedFileIsSetAsideNextToTheFileItPointsTo() throws {
        let dotfiles = try makeFolder("dotfiles")

        try makeFolder("Hangar")
        try Data("not a layout".utf8).write(to: dotfiles.appending(path: "layout.json"))
        try FileManager.default.createSymbolicLink(atPath: file.path, withDestinationPath: "../dotfiles/layout.json")

        _ = try? store.load()

        #expect(exists(dotfiles.appending(path: "layout.unreadable.json")))
        #expect(try isSymbolicLink(file))
    }
}
