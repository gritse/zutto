//
//  WorkspacesRecentSelectionMachinesTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// Workspaces that go out of sight with their machine: the selection returns to the
/// workspace selected before that is in sight, and skips one that is not.
struct WorkspacesRecentSelectionMachinesTests {
    private func list(_ machines: [RemoteMachine]) -> WorkspacesAction {
        .remotes(.loaded(RemoteMachineList(machines: machines)))
    }

    private func select(_ ids: [Workspace.ID], in state: inout WorkspacesState) {
        for id in ids {
            workspacesReduce(state: &state, action: .selectWorkspace(id))
        }
    }

    /// The window of `ListedMachineSamples.both()` with a second workspace of this Mac's
    /// catalog, "Play" (3), after its "Work": in sight 1, 3, then the Mac's 2.
    private func makeTwoCatalogs() -> WorkspacesState {
        var state = ListedMachineSamples.both()
        let play = CatalogWorkspace(id: CatalogWindowSamples.otherWorkspaceID, number: 4, name: "Play")

        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, .workspace(CatalogEvent.workspaceAddedWord, play, at: 1, revision: 4))))

        return state
    }

    /// Not the first in sight, 1.
    @Test func aMacSwitchedOffReturnsToTheWorkspaceSelectedBefore() {
        var state = makeTwoCatalogs()

        #expect(state.shownWorkspaces.map(\.id) == [1, 3, 2])

        select([3, 2], in: &state)
        workspacesReduce(state: &state, action: list([.sampleMac(isEnabled: false)]))

        #expect(state.selection == 3)
    }

    /// Not the neighbour in sight, 3.
    @Test func aMacThatLeavesTheListReturnsToTheWorkspaceSelectedBefore() {
        var state = makeTwoCatalogs()

        select([1, 2], in: &state)
        workspacesReduce(state: &state, action: list([]))

        #expect(state.workspaces[id: 2] == nil)
        #expect(state.selection == 1)
    }
}
