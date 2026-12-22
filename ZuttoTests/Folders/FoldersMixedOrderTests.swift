//
//  FoldersMixedOrderTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// A group whose workspaces and folders are mixed: everything that goes by the sidebar's
/// order goes by that one, and what is new is last.
///
/// The window (`mixed()`): Work (1, selected), Infra with Play (2) and Build (3), Lab (4),
/// and the empty folder Empty.
struct FoldersMixedOrderTests {
    private typealias S = CatalogWindowSamples

    private static func mixed() -> WorkspacesState {
        var catalog = S.withFolders()

        _ = catalog.apply(.move(id: 1, folder: S.infraID, into: nil, to: 1), socketFolder: "")

        var state = S.mirrored(catalog)

        workspacesReduce(state: &state, action: .selectWorkspace(1))

        return state
    }

    @Test func theSidebarHasTheCatalogsOrder() {
        let state = Self.mixed()

        #expect(state.sidebarOutline == "Work Infra(Play Build) Lab Empty()")
        #expect(state.workspaces.map(\.name) == ["Work", "Play", "Build", "Lab"])
    }

    @Test func nextAndPreviousGoFromTheTopDown() {
        var state = Self.mixed()
        var visited: [String?] = []

        for action in [WorkspacesAction.selectNextWorkspace, .selectNextWorkspace, .selectNextWorkspace, .selectNextWorkspace, .selectPreviousWorkspace] {
            workspacesReduce(state: &state, action: action)
            visited.append(state.selectedWorkspace?.name)
        }

        #expect(visited == ["Play", "Build", "Lab", "Work", "Lab"])
    }

    @Test func aDeletedFoldersWorkspacesTakeItsPlace() {
        var state = Self.mixed()

        workspacesReduce(state: &state, action: .folder(S.infra, .delete))

        #expect(state.sidebarOutline == "Work Play Build Lab Empty()")
    }

    @Test func aNewFolderIsTheGroupsLast() {
        var state = Self.mixed()

        workspacesReduce(state: &state, action: .machine(.thisMac, .newFolderRequested))
        workspacesReduce(state: &state, action: .newFolderNamed("Ops"))

        #expect(state.sidebarOutline == "Work Infra(Play Build) Lab Empty() Ops()")
    }

    @Test func aNewWorkspaceIsTheGroupsLast() throws {
        var state = Self.mixed()

        workspacesReduce(state: &state, action: .machine(.thisMac, .newWorkspace))

        let last = try #require(state.sidebarSections.first?.items.last)

        #expect(last.id == .workspace(5))
        #expect(state.selection == 5)
    }

    /// The list, which draws the workspaces first, has every folder and workspace too.
    @Test func theListHasThemAll() throws {
        let section = try #require(Self.mixed().sidebarSections.first)

        #expect(section.workspaces.map(\.name) == ["Work", "Lab"])
        #expect(section.folders.map(\.name) == ["Infra", "Empty"])
        #expect(section.folders.first?.workspaces.map(\.name) == ["Play", "Build"])
    }

    /// The list's header takes a drop only while the group has no loose workspace and one
    /// in a folder, and its agent answers: the place between rows is not there then.
    @Test func theListsHeaderTakesDropsOnlyWithNoLooseWorkspace() throws {
        var state = Self.mixed()

        #expect(try #require(state.sidebarSections.first).takesDroppedWorkspaces == false)

        for id in [1, 4] {
            workspacesReduce(state: &state, action: .dropWorkspaces([id], on: S.emptyFolder))
        }

        #expect(try #require(state.sidebarSections.first).takesDroppedWorkspaces)

        state.catalog.machines[.thisMac]?.phase = .connecting

        #expect(try #require(state.sidebarSections.first).takesDroppedWorkspaces == false)
    }
}
