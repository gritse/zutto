//
//  FoldersSidebarTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// What the sidebar shows of folders: each with its workspaces, and while it is
/// collapsed their most urgent dot and the sum of their counts; none in the old view.
struct FoldersSidebarTests {
    private typealias S = CatalogWindowSamples

    @Test func aGroupHasItsWorkspacesAndItsFolders() throws {
        let state = S.mirrored(S.withFolders())
        let section = try #require(state.sidebarSections.first)
        let contents = section.folders.map { $0.workspaces.map(\.name) }

        #expect(section.workspaces.map(\.name) == ["Work", "Lab"])
        #expect(section.folders.map(\.id) == [S.infra, S.emptyFolder])
        #expect(contents == [["Play", "Build"], []])
        #expect(section.folders.map(\.isExpanded) == [true, true])
        #expect(section.takesNewFolders)
    }

    @Test func aCollapsedFolderSaysSo() throws {
        var state = S.mirrored(S.withFolders())

        state.collapsedFolders = [S.infra]

        let section = try #require(state.sidebarSections.first)

        #expect(section.folders.map(\.isExpanded) == [false, true])
    }

    /// Collapsed, a folder shows its workspaces' most urgent dot and the sum of their
    /// counts; expanded, neither, as each workspace shows its own.
    @Test func aCollapsedFolderSumsUpItsWorkspaces() {
        let workspaces = [
            Workspace.sample(id: 1, showing: [.needsInput, .needsInput]),
            Workspace.sample(id: 2, showing: [.needsInput, .working]),
            Workspace.sample(id: 3, showing: [.finished]),
        ]
        let collapsed = SidebarFolder(id: S.infra, name: "Infra", items: workspaces.map(SidebarItem.workspace), isExpanded: false)
        let expanded = SidebarFolder(id: S.infra, name: "Infra", items: workspaces.map(SidebarItem.workspace), isExpanded: true)

        #expect(collapsed.signal == workspaces.compactMap(\.signal).max())
        #expect(collapsed.signal != nil)
        #expect(collapsed.needsInputCount == 3)
        #expect(expanded.signal == nil)
        #expect(expanded.needsInputCount == nil)
    }

    @Test func aCollapsedFolderWithNothingToSayShowsNothing() {
        let folder = SidebarFolder(id: S.infra, name: "Infra", items: [.workspace(.sample(id: 1, tabs: [1], selected: 1))], isExpanded: false)

        #expect(folder.signal == nil)
        #expect(folder.needsInputCount == nil)
    }

    /// This Mac in the old view is no catalog: no folders, no New Folder.
    @Test func theOldViewHasNoFolders() throws {
        let state = WorkspacesState.sample(ids: [1, 2], selection: 1)
        let section = try #require(state.sidebarSections.first)

        #expect(section.folders.isEmpty)
        #expect(!section.takesNewFolders)
        #expect(state.folderMenus.isEmpty)
        #expect(!AppCommand.newFolder.isEnabled(in: state))
    }

    /// A catalog's group takes a folder only while its agent answers.
    @Test func aGroupTakesNoFolderWhileItsAgentDoesNotAnswer() throws {
        var state = S.mirrored(S.withFolders())

        state.catalog.machines[.thisMac]?.phase = .connecting

        let section = try #require(state.sidebarSections.first)

        #expect(!section.takesNewFolders)
        #expect(state.folderMenus[1]?.isEnabled == false)
        #expect(!AppCommand.newFolder.isEnabled(in: state))
    }

    /// A folder has its button for a workspace while one can be made in it, collapsed or
    /// expanded, and a workspace has none.
    @Test func aFolderOffersAWorkspaceWhileItsAgentAnswers() throws {
        var state = S.mirrored(S.withFolders())

        state.collapsedFolders = [S.infra]

        let answering = try #require(state.sidebarSections.first)

        state.catalog.machines[.thisMac]?.phase = .connecting

        let silent = try #require(state.sidebarSections.first)

        #expect(answering.items.map { SidebarRow.item($0).offersActions } == [false, false, true, true])
        #expect(silent.items.map { SidebarRow.item($0).offersActions } == [false, false, false, false])
    }

    /// A workspace's menu offers the other folders of its group, and Remove from
    /// Folder only while it is in one.
    @Test func aWorkspacesMenuOffersTheOtherFolders() {
        let state = S.mirrored(S.withFolders())

        #expect(state.folderMenus[1] == WorkspaceFolderMenu(folders: state.folders, isInFolder: false, isEnabled: true))
        #expect(state.folderMenus[3] == WorkspaceFolderMenu(folders: [WorkspaceFolder(id: S.emptyFolder, name: "Empty")], isInFolder: true, isEnabled: true))
    }

    /// With folders on two machines, a change to one of them keeps every machine's folders
    /// where they stand.
    @Test func theFoldersStayWhereTheyAreWhenAnotherMachineMirrors() {
        var state = CatalogWindowSamples.foldersOnBoth()
        let order = state.folders.map(\.id)

        workspacesReduce(state: &state, action: .folder(S.infra, .rename("Ops")))
        workspacesReduce(state: &state, action: .tabs(.newTab, in: 1))

        #expect(state.folders.map(\.id) == order)
    }
}
