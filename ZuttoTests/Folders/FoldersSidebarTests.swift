//
//  FoldersSidebarTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// What the sidebar shows of folders: a group's loose workspaces apart from its
/// folders, each folder with its workspaces, and while it is collapsed their most
/// urgent dot and the sum of their counts; none in the old view.
struct FoldersSidebarTests {
    private typealias S = CatalogWindowSamples

    private static let infra = WorkspaceFolder.ID(machine: .thisMac, folder: S.infraID)
    private static let empty = WorkspaceFolder.ID(machine: .thisMac, folder: S.emptyFolderID)

    @Test func aGroupHasItsLooseWorkspacesAndItsFoldersApart() throws {
        let state = S.mirrored(S.withFolders())
        let section = try #require(state.sidebarSections.first)
        let contents = section.folders.map { $0.workspaces.map(\.name) }

        #expect(section.workspaces.map(\.name) == ["Work", "Lab"])
        #expect(section.folders.map(\.id) == [Self.infra, Self.empty])
        #expect(contents == [["Play", "Build"], []])
        #expect(section.folders.map(\.isExpanded) == [true, true])
        #expect(section.takesNewFolders)
    }

    @Test func aCollapsedFolderSaysSo() throws {
        var state = S.mirrored(S.withFolders())

        state.collapsedFolders = [Self.infra]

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
        let collapsed = SidebarFolder(id: Self.infra, name: "Infra", workspaces: workspaces, isExpanded: false)
        let expanded = SidebarFolder(id: Self.infra, name: "Infra", workspaces: workspaces, isExpanded: true)

        #expect(collapsed.signal == workspaces.compactMap(\.signal).max())
        #expect(collapsed.signal != nil)
        #expect(collapsed.needsInputCount == 3)
        #expect(expanded.signal == nil)
        #expect(expanded.needsInputCount == nil)
    }

    @Test func aCollapsedFolderWithNothingToSayShowsNothing() {
        let folder = SidebarFolder(id: Self.infra, name: "Infra", workspaces: [.sample(id: 1, tabs: [1], selected: 1)], isExpanded: false)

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

    /// A workspace's menu offers the other folders of its group, and Remove from
    /// Folder only while it is in one.
    @Test func aWorkspacesMenuOffersTheOtherFolders() {
        let state = S.mirrored(S.withFolders())

        #expect(state.folderMenus[1] == WorkspaceFolderMenu(folders: state.folders, isInFolder: false, isEnabled: true))
        #expect(state.folderMenus[3] == WorkspaceFolderMenu(folders: [WorkspaceFolder(id: Self.empty, name: "Empty")], isInFolder: true, isEnabled: true))
    }
}
