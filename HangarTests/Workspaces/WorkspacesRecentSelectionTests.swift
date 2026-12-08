//
//  WorkspacesRecentSelectionTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// A workspace that closes while selected gives the selection back to the workspace
/// selected before it that is still in sight.
struct WorkspacesRecentSelectionTests {
    /// Workspaces 1 to 4 of the old view, with a tab each, where 4, 1 and 2 were
    /// selected in that order.
    private func makeStateWithWorkspacesSelected() -> WorkspacesState {
        var state = WorkspacesState(
            workspaces: [1, 2, 3, 4].map { .sample(id: $0, tabs: [1], selected: 1) },
            selection: 3,
            createdCount: 4
        )

        for id in [4, 1, 2] {
            workspacesReduce(state: &state, action: .selectWorkspace(id))
        }

        return state
    }

    private func close(_ workspace: Workspace.ID, in state: inout WorkspacesState) {
        workspacesReduce(state: &state, action: .closing(.runningProcessesChecked(target: .workspace(workspace), processNames: [])))
    }

    @Test func closingTheSelectedWorkspaceSelectsTheOneSelectedBefore() {
        var state = makeStateWithWorkspacesSelected()

        close(2, in: &state)

        #expect(state.selection == 1)

        close(1, in: &state)

        #expect(state.selection == 4)
    }

    @Test func closingAWorkspaceThatIsNotSelectedKeepsTheSelection() {
        var state = makeStateWithWorkspacesSelected()

        close(1, in: &state)

        #expect(state.selection == 2)

        close(2, in: &state)

        #expect(state.selection == 4)
    }

    @Test func closingTheLastTabOfTheSelectedWorkspaceSelectsTheOneSelectedBefore() {
        var state = makeStateWithWorkspacesSelected()

        workspacesReduce(state: &state, action: .closing(.runningProcessesChecked(target: .tab(tabID(2, 1)), processNames: [])))

        #expect(state.workspaces.map(\.id) == [1, 3, 4])
        #expect(state.selection == 1)
    }

    @Test func withoutAWorkspaceSelectedBeforeTheNeighbourIsSelected() {
        var state = WorkspacesState.sample(ids: [1, 2, 3], selection: 2)

        close(2, in: &state)

        #expect(state.selection == 3)
    }

    /// This Mac's "Work" (1) and "Play" (3), and a Mac's "Work" (2) in its own group:
    /// the Mac's and then this Mac's "Work" were selected. Another Hangar closes this
    /// Mac's "Work", and the selection goes back to the Mac's group, not to "Play",
    /// which takes its place.
    @Test func aWorkspaceClosedElsewhereSelectsTheOneSelectedBeforeInAnotherGroup() {
        var state = RemoteMacSamples.both()
        let play = CatalogWorkspace(id: CatalogWindowSamples.otherWorkspaceID, number: 4, name: "Play")

        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, .workspace(CatalogEvent.workspaceAddedWord, play, at: 1, revision: 4))))

        #expect(state.shownWorkspaces.map(\.id) == [1, 3, 2])

        for id in [2, 1] {
            workspacesReduce(state: &state, action: .selectWorkspace(id))
        }

        let closed = CatalogEvent.workspace(CatalogEvent.workspaceClosedWord, CatalogSamples.workspace, revision: 5)

        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, closed)))

        #expect(state.shownWorkspaces.map(\.id) == [3, 2])
        #expect(state.selection == 2)
    }

    @Test func theHistoryKeepsAtMostItsLimit() {
        var recent = RecentSelections<Int>()

        for id in 0..<(RecentSelections<Int>.limit + 5) {
            recent.note(id) { _ in true }
        }

        #expect(recent.ids.count == RecentSelections<Int>.limit)
        #expect(recent.ids.first == RecentSelections<Int>.limit + 4)
    }
}
