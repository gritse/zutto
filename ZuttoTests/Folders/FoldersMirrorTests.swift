//
//  FoldersMirrorTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// A catalog's folders in the window: its workspaces in the sidebar's order, from the top
/// down, each with its folder, the machine's folders as the catalog has them, and the
/// collapsed ones forgotten with their folder.
struct FoldersMirrorTests {
    private typealias S = CatalogWindowSamples


    @Test func theWorkspacesAreInTheSidebarsOrderWithTheirFolders() {
        let state = S.mirrored(S.withFolders())

        #expect(state.workspaces.map(\.name) == ["Work", "Lab", "Play", "Build"])
        #expect(state.workspaces.map(\.id) == [1, 2, 3, 4])
        #expect(state.workspaces.map(\.folder) == [nil, nil, S.infraID, S.infraID])
        #expect(state.folders == [
            WorkspaceFolder(id: S.infra, name: "Infra"),
            WorkspaceFolder(id: S.emptyFolder, name: "Empty"),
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
        let whole = S.withFolders()
        let catalog = Catalog(
            id: whole.id,
            revision: whole.revision,
            workspaces: whole.workspaces,
            sessions: whole.sessions,
            folders: whole.folders.filter { $0.id != S.infraID }
        )
        let state = S.mirrored(catalog)

        #expect(catalog.listedWorkspaces.map(\.name) == ["Play", "Work", "Build", "Lab"])
        #expect(state.workspaces.map(\.folder) == [nil, nil, nil, nil])
        #expect(state.folders.map(\.id) == [S.emptyFolder])
    }

    /// A folder that went is no longer collapsed; one that stays is.
    @Test func aCollapsedFolderThatWentIsForgotten() {
        var state = S.mirrored(S.withFolders())
        var catalog = S.withFolders()

        state.collapsedFolders = [S.infra, S.emptyFolder]
        catalog.revision += 1
        catalog.items.removeAll { $0.id == S.emptyFolderID }

        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, .snapshot(catalog))))

        #expect(state.collapsedFolders == [S.infra])
        #expect(state.folders.map(\.id) == [S.infra])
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

        state.collapsedFolders = [S.infra]

        _ = state.endCatalog(of: .thisMac)

        #expect(state.folders.isEmpty)
        #expect(state.collapsedFolders.isEmpty)
        #expect(state.savedCatalogViews.first?.collapsedFolders == [S.infraID])
    }
}
