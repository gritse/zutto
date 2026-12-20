//
//  FoldersMirrorTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// A catalog's folders in the window: its workspaces in the sidebar's order, the loose
/// ones first and then each folder's, each with its folder, the machine's folders as
/// the catalog has them, and the collapsed ones forgotten with their folder.
struct FoldersMirrorTests {
    private typealias S = CatalogWindowSamples

    private static let infra = WorkspaceFolder.ID(machine: .thisMac, folder: S.infraID)
    private static let empty = WorkspaceFolder.ID(machine: .thisMac, folder: S.emptyFolderID)

    @Test func theWorkspacesAreInTheSidebarsOrderWithTheirFolders() {
        let state = S.mirrored(S.withFolders())

        #expect(state.workspaces.map(\.name) == ["Work", "Lab", "Play", "Build"])
        #expect(state.workspaces.map(\.id) == [1, 2, 3, 4])
        #expect(state.workspaces.map(\.folder) == [nil, nil, S.infraID, S.infraID])
        #expect(state.folders == [
            WorkspaceFolder(id: Self.infra, name: "Infra"),
            WorkspaceFolder(id: Self.empty, name: "Empty"),
        ])
    }

    /// Next and Previous Workspace go by the window's order, which is the sidebar's.
    @Test func theNextWorkspaceIsTheSidebarsNext() {
        var state = S.mirrored(S.withFolders())

        state.selection = 2
        workspacesReduce(state: &state, action: .selectNextWorkspace)

        #expect(state.selection == 3)

        workspacesReduce(state: &state, action: .selectPreviousWorkspace)
        workspacesReduce(state: &state, action: .selectPreviousWorkspace)

        #expect(state.selection == 1)
    }

    /// A workspace whose folder the catalog does not have is shown loose, so that none
    /// is out of sight.
    @Test func aWorkspaceOfAFolderTheCatalogLacksIsLoose() {
        var catalog = S.withFolders()

        catalog.folders.removeAll { $0.id == S.infraID }

        let state = S.mirrored(catalog)

        #expect(catalog.listedWorkspaces.map(\.name) == ["Play", "Work", "Build", "Lab"])
        #expect(state.workspaces.map(\.folder) == [nil, nil, nil, nil])
        #expect(state.folders.map(\.id) == [Self.empty])
    }

    /// A folder that went is no longer collapsed; one that stays is.
    @Test func aCollapsedFolderThatWentIsForgotten() {
        var state = S.mirrored(S.withFolders())
        var catalog = S.withFolders()

        state.collapsedFolders = [Self.infra, Self.empty]
        catalog.revision += 1
        catalog.folders.removeAll { $0.id == S.emptyFolderID }

        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, .snapshot(catalog))))

        #expect(state.collapsedFolders == [Self.infra])
        #expect(state.folders.map(\.id) == [Self.infra])
    }

    /// A folder of another machine with the same id is that machine's own.
    @Test func foldersAreKeptByMachine() {
        var state = S.mirrored(S.withFolders())
        let other = WorkspaceFolder(id: WorkspaceFolder.ID(machine: .machine("Playground"), folder: S.infraID), name: "Infra")

        state.folders.append(other)
        state.collapsedFolders = [other.id]
        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, .snapshot(S.twoWorkspaces()))))

        #expect(state.folders == [other])
        #expect(state.collapsedFolders == [other.id])
    }

    /// A machine's catalog that leaves the window takes its folders and which were
    /// collapsed with it, after the layout kept them.
    @Test func aCatalogThatEndsTakesItsFoldersAlong() {
        var state = S.mirrored(S.withFolders())

        state.collapsedFolders = [Self.infra]

        _ = state.endCatalog(of: .thisMac)

        #expect(state.folders.isEmpty)
        #expect(state.collapsedFolders.isEmpty)
        #expect(state.savedCatalogViews.first?.collapsedFolders == [S.infraID])
    }
}
