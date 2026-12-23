//
//  FoldersCollapsingTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// A folder collapsed and expanded by a click on its row, which leaves the keyboard
/// with the terminal; the selection that stays in a folder collapsed around it; and a
/// collapsed folder the selection lands in, or the selected workspace is moved into,
/// which expands.
///
/// The window (`CatalogWindowSamples.foldersWindow()`): Work (1, selected, two tabs),
/// Lab (2), and Infra with Play (3) and Build (4).
struct FoldersCollapsingTests {
    private typealias S = CatalogWindowSamples
    private typealias L = ListedMachineSamples

    private static func window(selecting selection: Workspace.ID = 1) -> WorkspacesState {
        var state = S.foldersWindow()

        workspacesReduce(state: &state, action: .selectWorkspace(selection))

        return state
    }

    /// The terminal in front of a window, which a click in the sidebar gives the
    /// keyboard back to, and the save of the layout, which keeps the collapsed folders.
    private static func focusing(_ state: WorkspacesState) -> [WorkspacesEffect] {
        (state.selectedWorkspace?.selectedTab.map { [.tabs(.focusTerminal($0))] } ?? []) + [.layout(.scheduleSave)]
    }

    /// `withFolders()` with Lab in the folder Empty: the sidebar is Work (1), Infra
    /// with Play (2) and Build (3), Empty with Lab (4).
    private static func twoFolders() -> Catalog {
        var catalog = S.withFolders()

        if let lab = catalog.items.firstIndex(where: { $0.id == S.labID }) {
            catalog.items[lab].parent = S.emptyFolderID
        }

        return catalog
    }

    @Test func aClickCollapsesTheFolderAndTheKeyboardStaysWithTheTerminal() {
        var state = Self.window()

        expect(.folder(S.infra, .setExpanded(false)), on: &state, effects: Self.focusing(state)) {
            $0.collapsedFolders = [S.infra]
        }
    }

    @Test func aClickExpandsACollapsedFolder() {
        var state = Self.window()

        state.collapsedFolders = [S.infra]

        expect(.folder(S.infra, .setExpanded(true)), on: &state, effects: Self.focusing(state)) {
            $0.collapsedFolders = []
        }
    }

    @Test func aFolderThatIsGoneIsLeftAlone() {
        var state = Self.window()

        expect(.folder(WorkspaceFolder.ID(machine: .thisMac, folder: S.labID), .setExpanded(false)), on: &state)
    }

    /// The selected workspace's folder collapses around it: the selection and the
    /// terminal stay, as in a machine's group that collapses.
    @Test func aFolderCollapsesAroundTheSelectedWorkspace() {
        var state = Self.window(selecting: 3)

        expect(.folder(S.infra, .setExpanded(false)), on: &state, effects: Self.focusing(state)) {
            $0.collapsedFolders = [S.infra]
        }
        #expect(state.selection == 3)
    }

    /// Next Workspace into a collapsed folder expands it.
    @Test func aWorkspaceSelectedInACollapsedFolderExpandsIt() {
        var state = Self.window(selecting: 2)

        state.collapsedFolders = [S.infra]
        workspacesReduce(state: &state, action: .selectNextWorkspace)

        #expect(state.selection == 3)
        #expect(state.collapsedFolders.isEmpty)
    }

    /// Selecting what is selected already expands nothing.
    @Test func theSelectionThatStaysExpandsNothing() {
        var state = Self.window(selecting: 3)

        state.collapsedFolders = [S.infra]
        workspacesReduce(state: &state, action: .selectWorkspace(3))

        #expect(state.collapsedFolders == [S.infra])
    }

    /// The selected workspace moved into a collapsed folder, here, expands it.
    @Test func theSelectedWorkspaceMovedIntoACollapsedFolderExpandsIt() {
        var state = Self.window(selecting: 1)

        state.collapsedFolders = [S.infra]
        workspacesReduce(state: &state, action: .workspace(1, .moveToFolder(S.infraID)))

        #expect(state.workspaces[id: 1]?.folder == S.infraID)
        #expect(state.collapsedFolders.isEmpty)
    }

    /// The same move made by another Zutto, told by the agent, expands it too.
    @Test func theSelectedWorkspaceMovedByAnotherZuttoExpandsItsFolder() {
        var state = Self.window(selecting: 1)
        var moved = S.withFolders()

        state.collapsedFolders = [S.infra]
        _ = moved.apply(.move(id: 1, workspace: CatalogSamples.workspaceID, into: S.infraID, to: 0), socketFolder: "")
        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, .snapshot(moved))))

        #expect(state.workspaces[id: 1]?.folder == S.infraID)
        #expect(state.collapsedFolders.isEmpty)
    }

    /// Another workspace moved into a collapsed folder leaves it collapsed.
    @Test func anotherWorkspaceMovedIntoACollapsedFolderLeavesItSo() {
        var state = Self.window(selecting: 1)

        state.collapsedFolders = [S.infra]
        workspacesReduce(state: &state, action: .workspace(2, .moveToFolder(S.infraID)))

        #expect(state.collapsedFolders == [S.infra])
    }

    /// The layout's collapsed folders come back with the selection in one of them, and
    /// it stays collapsed, as a group does.
    @Test func aFolderThatComesBackCollapsedStaysSoAroundTheSelection() {
        var state = S.connected()

        state.savedCatalogViews = [SavedCatalogView(selection: S.otherWorkspaceID, collapsedFolders: [S.infraID, "7E0F1A2B-0000-4000-8000-0000000000FF"])]
        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, .snapshot(S.withFolders()))))

        #expect(state.selection == 3)
        #expect(state.collapsedFolders == [S.infra])
    }

    // MARK: The sidebar's order

    /// Next and Previous go from folder to folder in the sidebar's order, and on to
    /// the next group.
    @Test func nextAndPreviousGoFromFolderToFolderAndOnToTheNextGroup() {
        var state = S.foldersOnBoth()

        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, .snapshot(Self.twoFolders()))))
        workspacesReduce(state: &state, action: .selectWorkspace(1))

        var visited: [Workspace.ID?] = []

        for _ in 0..<5 {
            workspacesReduce(state: &state, action: .selectNextWorkspace)
            visited.append(state.selection)
        }

        let names = visited.map { id in id.flatMap { state.workspaces[id: $0]?.name } }

        #expect(names == ["Play", "Build", "Lab", "Work", "Lab"])
        #expect(state.workspaces[id: visited[2] ?? 0]?.folder == S.emptyFolderID)
        #expect(state.workspaces[id: visited[3] ?? 0]?.machine == L.work.id)

        workspacesReduce(state: &state, action: .selectPreviousWorkspace)
        workspacesReduce(state: &state, action: .selectPreviousWorkspace)

        #expect(state.selectedWorkspace?.name == "Lab")
        #expect(state.selectedWorkspace?.machine == nil)
    }

    /// Next Workspace into a collapsed group and a collapsed folder in it expands both.
    @Test func aWorkspaceSelectedInACollapsedFolderOfACollapsedGroupExpandsBoth() {
        var state = S.foldersOnBoth()
        let macInfra = WorkspaceFolder.ID(machine: L.mac, folder: S.infraID)

        workspacesReduce(state: &state, action: .selectWorkspace(6))
        state.collapsedSections = [.machine(L.work.id)]
        state.collapsedFolders = [macInfra]
        workspacesReduce(state: &state, action: .selectNextWorkspace)

        #expect(state.selection == 7)
        #expect(state.collapsedSections.isEmpty)
        #expect(state.collapsedFolders.isEmpty)
    }

    /// The selected workspace in a folder closes: the selection goes back to the one
    /// before, whose collapsed folder expands, and the folder left empty stays.
    @Test func closingTheSelectedWorkspaceInAFolderSelectsTheOneBefore() {
        var state = S.mirrored(Self.twoFolders())

        workspacesReduce(state: &state, action: .selectWorkspace(3))
        workspacesReduce(state: &state, action: .selectWorkspace(4))
        state.collapsedFolders = [S.infra]

        var closed = Self.twoFolders()

        closed.revision += 1
        closed.items.removeAll { $0.id == S.labID }
        closed.sessions.removeAll { $0.workspace == S.labID }
        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, .snapshot(closed))))

        #expect(state.selection == 3)
        #expect(state.collapsedFolders.isEmpty)
        #expect(state.folders.map(\.id) == [S.infra, S.emptyFolder])
        #expect(state.sidebarSections.first?.folders.last?.workspaces.isEmpty == true)
    }
}
