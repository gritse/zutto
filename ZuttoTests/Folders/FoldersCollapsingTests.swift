//
//  FoldersCollapsingTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// A folder collapsed and expanded by a click on its row, which leaves the keyboard
/// with the terminal; the selection that stays in a folder collapsed around it; and a
/// folder that a selection lands in while it is collapsed, which expands.
///
/// The window: Work (1, selected, two tabs), Lab (2), and Infra with Play (3) and
/// Build (4).
struct FoldersCollapsingTests {
    private typealias S = CatalogWindowSamples

    private static let infra = WorkspaceFolder.ID(machine: .thisMac, folder: S.infraID)

    private static func window(selecting selection: Workspace.ID = 1) -> WorkspacesState {
        var state = S.mirrored(S.withFolders())

        workspacesReduce(state: &state, action: .selectWorkspace(selection))

        return state
    }

    /// The terminal in front of a window, which a click in the sidebar gives the
    /// keyboard back to, and the save of the layout, which keeps the collapsed folders.
    private static func focusing(_ state: WorkspacesState) -> [WorkspacesEffect] {
        (state.selectedWorkspace?.selectedTab.map { [.tabs(.focusTerminal($0))] } ?? []) + [.layout(.scheduleSave)]
    }

    @Test func aClickCollapsesTheFolderAndTheKeyboardStaysWithTheTerminal() {
        var state = Self.window()

        expect(.folder(Self.infra, .setExpanded(false)), on: &state, effects: Self.focusing(state)) {
            $0.collapsedFolders = [Self.infra]
        }
    }

    @Test func aClickExpandsACollapsedFolder() {
        var state = Self.window()

        state.collapsedFolders = [Self.infra]

        expect(.folder(Self.infra, .setExpanded(true)), on: &state, effects: Self.focusing(state)) {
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

        expect(.folder(Self.infra, .setExpanded(false)), on: &state, effects: Self.focusing(state)) {
            $0.collapsedFolders = [Self.infra]
        }
        #expect(state.selection == 3)
    }

    /// Next Workspace into a collapsed folder expands it.
    @Test func aWorkspaceSelectedInACollapsedFolderExpandsIt() {
        var state = Self.window(selecting: 2)

        state.collapsedFolders = [Self.infra]
        workspacesReduce(state: &state, action: .selectNextWorkspace)

        #expect(state.selection == 3)
        #expect(state.collapsedFolders.isEmpty)
    }

    /// Selecting what is selected already expands nothing.
    @Test func theSelectionThatStaysExpandsNothing() {
        var state = Self.window(selecting: 3)

        state.collapsedFolders = [Self.infra]
        workspacesReduce(state: &state, action: .selectWorkspace(3))

        #expect(state.collapsedFolders == [Self.infra])
    }

    /// The layout's collapsed folders come back with the selection in one of them, and
    /// it stays collapsed, as a group does.
    @Test func aFolderThatComesBackCollapsedStaysSoAroundTheSelection() {
        var state = S.connected()

        state.savedCatalogViews = [SavedCatalogView(selection: S.otherWorkspaceID, collapsedFolders: [S.infraID, "7E0F1A2B-0000-4000-8000-0000000000FF"])]
        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, .snapshot(S.withFolders()))))

        #expect(state.selection == 3)
        #expect(state.collapsedFolders == [Self.infra])
    }
}
