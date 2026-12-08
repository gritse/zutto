//
//  WorkspacesRecentSelectionMachinesTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// Workspaces that go out of sight with their machine: the selection returns to the
/// workspace selected before that is in sight, and skips one that is not.
struct WorkspacesRecentSelectionMachinesTests {
    private static let playground = RemoteMachine.sample(name: "Playground")

    private func list(_ machines: [RemoteMachine]) -> WorkspacesAction {
        .remotes(.loaded(RemoteMachineList(machines: machines)))
    }

    private func select(_ ids: [Workspace.ID], in state: inout WorkspacesState) {
        for id in ids {
            workspacesReduce(state: &state, action: .selectWorkspace(id))
        }
    }

    /// Workspaces 1, 3 and 4 on this Mac and 2 on the playground, which is listed.
    private func makeOldView() -> WorkspacesState {
        var state = WorkspacesState.sample(ids: [1, 2, 3, 4], selection: 1)

        state.workspaces[1].machine = Self.playground.id
        state.remotes.machines = [Self.playground]

        return state
    }

    /// The window of `RemoteMacSamples.both()` with a second workspace of this Mac's
    /// catalog, "Play" (3), after its "Work": in sight 1, 3, then the Mac's 2.
    private func makeTwoCatalogs() -> WorkspacesState {
        var state = RemoteMacSamples.both()
        let play = CatalogWorkspace(id: CatalogWindowSamples.otherWorkspaceID, number: 4, name: "Play")

        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, .workspace(CatalogEvent.workspaceAddedWord, play, at: 1, revision: 4))))

        return state
    }

    /// Not the first in sight, 1.
    @Test func aLinuxMachineSwitchedOffReturnsToTheWorkspaceSelectedBefore() {
        var state = makeOldView()

        select([3, 2], in: &state)
        workspacesReduce(state: &state, action: list([.sample(name: "Playground", isEnabled: false)]))

        #expect(state.selection == 3)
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

    /// A Linux machine's workspace set aside, as the machine is listed as a Mac now:
    /// the selection returns to 1, not to the neighbour in sight, "Play".
    @Test func workspacesSetAsideReturnToTheWorkspaceSelectedBefore() throws {
        var state = CatalogWindowSamples.mirrored()
        let linux = RemoteMachine.sample(name: "Work", destination: "work-mac")
        let play = CatalogWorkspace(id: CatalogWindowSamples.otherWorkspaceID, number: 4, name: "Play")

        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, .workspace(CatalogEvent.workspaceAddedWord, play, at: 1, revision: 4))))
        workspacesReduce(state: &state, action: list([linux]))
        workspacesReduce(state: &state, action: .machine(.machine("Work"), .newWorkspace))

        let onLinux = try #require(state.workspaces.first { $0.machine == "Work" })

        select([1, onLinux.id], in: &state)
        workspacesReduce(state: &state, action: list([RemoteMacSamples.work]))

        #expect(state.setAside.map(\.id) == [onLinux.id])
        #expect(state.selection == 1)
    }

    /// The playground's workspace, selected before 4, is out of sight when 4 closes:
    /// the selection goes on to 1, selected before it, not to the neighbour, 3.
    @Test func aWorkspaceOutOfSightIsSkipped() {
        var state = makeOldView()

        select([1, 2, 4], in: &state)
        workspacesReduce(state: &state, action: list([.sample(name: "Playground", isEnabled: false)]))
        workspacesReduce(state: &state, action: .closing(.runningProcessesChecked(target: .workspace(4), processNames: [])))

        #expect(state.selection == 1)
    }
}
