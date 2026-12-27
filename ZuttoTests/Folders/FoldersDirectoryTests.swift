//
//  FoldersDirectoryTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// Where a new workspace made on a folder starts, with `folder-inherit-working-directory`:
/// in the directory most of the folder's workspaces are in, each by its selected tab, the
/// one selected most recently deciding between as many. An empty folder, one whose
/// directories are not known, and every folder without the setting go by the machine, as
/// the header's New Workspace does.
///
/// The window: Work (1, selected, in `/elsewhere`), Infra with Play (2), Build (3) and
/// Lab (4), the folder DNS in Infra with Zone (5), and the empty folder Empty.
struct FoldersDirectoryTests {
    private typealias S = CatalogWindowSamples

    private static let dnsID = "7E0F1A2B-3C4D-4E5F-8A6B-000000000004"
    private static let zoneID = "7E0F1A2B-3C4D-4E5F-8A6B-000000000005"
    private static let dns = WorkspaceFolder.ID(machine: .thisMac, folder: dnsID)

    /// The window with the selected tabs of the workspaces in these directories, and
    /// those of the others in none that is known.
    private static func window(_ directories: [Workspace.ID: String], config: [String: [String]] = [:]) -> WorkspacesState {
        var catalog = S.withFolders()

        catalog.items = [
            .workspace(CatalogSamples.workspace),
            .folder(CatalogFolder(id: S.infraID, name: "Infra")),
            .workspace(CatalogWorkspace(id: S.otherWorkspaceID, number: 4, name: "Play", folder: S.infraID)),
            .workspace(CatalogWorkspace(id: S.buildID, number: 5, name: "Build", folder: S.infraID)),
            .workspace(CatalogWorkspace(id: S.labID, number: 6, name: "Lab", folder: S.infraID)),
            .folder(CatalogFolder(id: dnsID, name: "DNS", folder: S.infraID)),
            .workspace(CatalogWorkspace(id: zoneID, number: 7, name: "Zone", folder: dnsID)),
            .folder(CatalogFolder(id: S.emptyFolderID, name: "Empty")),
        ]

        var state = S.mirrored(catalog)

        state.config = Config(values: config)
        workspacesReduce(state: &state, action: .selectWorkspace(1))

        for index in state.workspaces.indices {
            for tab in state.workspaces[index].tabs.indices {
                state.workspaces[index].tabs[tab].directory = nil
            }
        }

        for (id, directory) in directories.merging([1: "/elsewhere"], uniquingKeysWith: { own, _ in own }) {
            // A workspace the catalog has no session of gets a tab here.
            if state.workspaces[id: id]?.selectedTab == nil, var workspace = state.workspaces[id: id] {
                _ = addTab(to: &workspace, directory: directory, behindRelay: false)
                state.workspaces[id: id] = workspace
            }

            if let tab = state.workspaces[id: id]?.selectedTab {
                state.workspaces[id: id]?.tabs[id: tab]?.directory = directory
            }
        }

        return state
    }

    /// The directory the agent is asked to start the new workspace's shell in.
    private static func asked(_ folder: WorkspaceFolder.ID, in state: WorkspacesState) throws -> String? {
        var state = state
        let sent = S.sent(workspacesReduce(state: &state, action: .folder(folder, .newWorkspace)))

        #expect(sent.count == 2)
        #expect(sent.first?.folder == folder.folder)

        return try #require(sent.last).directory
    }

    @Test func itStartsWhereMostOfTheFolderIsAndNotWhereTheSelectedOneIs() throws {
        let state = Self.window([2: "/site", 3: "/tmp", 4: "/site"])

        #expect(try Self.asked(S.infra, in: state) == "/site")
    }

    /// Also when the one that went elsewhere is the selected one.
    @Test func oneThatWentElsewhereDoesNotDecide() throws {
        var state = Self.window([2: "/site", 3: "/tmp", 4: "/site"])

        workspacesReduce(state: &state, action: .selectWorkspace(3))

        #expect(try Self.asked(S.infra, in: state) == "/site")
    }

    @Test func theOneSelectedLastDecidesBetweenAsMany() throws {
        var state = Self.window([2: "/a", 3: "/b", 4: "/c"])

        workspacesReduce(state: &state, action: .selectWorkspace(4))
        workspacesReduce(state: &state, action: .selectWorkspace(3))
        workspacesReduce(state: &state, action: .selectWorkspace(1))

        #expect(try Self.asked(S.infra, in: state) == "/b")
    }

    /// The most recent one decides only between the directories that have the most.
    @Test func theOneSelectedLastDoesNotOutweighMore() throws {
        var state = Self.window([2: "/a", 3: "/b", 4: "/a"])

        workspacesReduce(state: &state, action: .selectWorkspace(3))
        workspacesReduce(state: &state, action: .selectWorkspace(1))

        #expect(try Self.asked(S.infra, in: state) == "/a")
    }

    /// As after a launch, which keeps no history.
    @Test func theFirstInTheSidebarDecidesWhenNoneWasSelected() {
        var state = Self.window([2: "/a", 3: "/b", 4: "/c"])

        state.recentWorkspaces = RecentSelections()

        #expect(state.commonDirectory(of: S.infra) == "/a")
    }

    @Test func workspacesOfAFolderInItCountToo() throws {
        var state = Self.window([2: "/a", 3: "/b", 5: "/b"])

        workspacesReduce(state: &state, action: .selectWorkspace(2))

        #expect(try Self.asked(S.infra, in: state) == "/b")
        #expect(try Self.asked(Self.dns, in: state) == "/b")
    }

    @Test func anEmptyFolderGoesByTheMachine() throws {
        #expect(try Self.asked(S.emptyFolder, in: Self.window([2: "/site"])) == "/elsewhere")
    }

    @Test func aFolderWhoseDirectoriesAreNotKnownGoesByTheMachine() throws {
        #expect(try Self.asked(S.infra, in: Self.window([:])) == "/elsewhere")
    }

    @Test func withoutTheSettingItGoesByTheMachine() throws {
        let state = Self.window([2: "/site"], config: ["folder-inherit-working-directory": ["false"]])

        #expect(try Self.asked(S.infra, in: state) == "/elsewhere")
    }

    /// The setting for new workspaces decides only where the folder does not.
    @Test func newWorkspacesAtHomeStillStartWhereTheFolderIs() throws {
        let state = Self.window([2: "/site"], config: ["workspace-inherit-working-directory": ["false"]])

        #expect(try Self.asked(S.infra, in: state) == "/site")
        #expect(try Self.asked(S.emptyFolder, in: state) == nil)
    }

    /// ⌘N names no folder: it goes on following the selected workspace.
    @Test func newWorkspaceWithoutAFolderFollowsTheSelectedOne() {
        var state = Self.window([2: "/site", 3: "/tmp", 4: "/site"])

        workspacesReduce(state: &state, action: .selectWorkspace(3))

        let sent = S.sent(workspacesReduce(state: &state, action: .addWorkspace))

        #expect(sent.first?.folder == S.infraID)
        #expect(sent.last?.directory == "/tmp")
    }
}
