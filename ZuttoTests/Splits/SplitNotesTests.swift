//
//  SplitNotesTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// What is said in place of the panes: one note over the whole area while a machine's
/// agent is not reached and no pane on screen is connected, also for a workspace with
/// no tabs; this Mac's note fills the window only while no pane on screen is connected;
/// and what each pane shows by its tab's phase.
struct SplitNotesTests {
    private typealias M = ListedMachineSamples

    /// The Mac's workspace selected, its agent not running.
    private static func unreached() throws -> (state: WorkspacesState, workspace: Workspace.ID) {
        var state = M.both()
        let workspace = try #require(M.macWorkspace(state)).id

        state.selection = workspace
        state.catalog.machines[M.mac]?.phase = .unreachable(.agentNotRunning)

        return (state, workspace)
    }

    @Test func oneNoteCoversTheAreaWhileNoPaneIsConnected() throws {
        var (state, workspace) = try Self.unreached()
        let note = WorkspaceNote.waiting(machine: "Work", .agentUnreachable(.agentNotRunning))

        #expect(state.areaNote == note)

        state.workspaces[id: workspace]?.tabs[0].relay?.phase = .attached

        #expect(state.areaNote == nil)
    }

    /// A tab that waits for its machine shows its last screen, dimmed, with Reconnect,
    /// in place of the whole area's note.
    @Test func aTabWaitingForItsMachineKeepsItsOwnView() throws {
        var (state, workspace) = try Self.unreached()

        state.workspaces[id: workspace]?.tabs[0].relay?.phase = .reconnecting(hasView: true)

        #expect(state.areaNote == nil)
        #expect(state.shownPanes?.panes.map(\.content) == [.reconnecting(.notTried(machine: "Work", .agentUnreachable(.agentNotRunning)))])
    }

    /// No "No Tabs" with a New Tab that cannot be asked for.
    @Test func aWorkspaceWithNoTabsOnAnUnreachedMachineKeepsItsNote() throws {
        var (state, workspace) = try Self.unreached()

        state.workspaces[id: workspace]?.tabs = []
        state.workspaces[id: workspace]?.selectedTab = nil

        #expect(state.areaNote == .waiting(machine: "Work", .agentUnreachable(.agentNotRunning)))
    }

    @Test func thisMacsNoteFillsTheWindowOnlyWhileNoPaneOnScreenIsConnected() {
        var state = WorkspacesState.sample(ids: [], selection: nil)

        state.workspaces = [.sample(tabs: [1, 2], selected: 1, splits: [[1, 2]])]
        state.selection = 1
        state.catalog.machines[.thisMac] = MachineCatalog(phase: .unreachable(.noAnswer))
        state.workspaces[0].tabs[0].relay?.phase = .unattached

        #expect(state.catalogNote != nil)
        #expect(!state.catalogNoteFillsTheWindow)

        state.workspaces[0].tabs[1].relay?.phase = .unattached

        #expect(state.catalogNoteFillsTheWindow)
    }

    /// A connecting pane, one that waits for its machine, one whose session ended and
    /// one of a machine whose agent is not reached, beside a connected pane.
    @Test func eachPaneShowsItsOwnNoteBesideAConnectedOne() throws {
        var (state, workspace) = try Self.unreached()
        let tab = try #require(state.workspaces[id: workspace]?.tabs.first?.id)

        state.workspaces[id: workspace]?.tabs[0].relay?.phase = .unattached

        #expect(state.shownPanes?.panes.map(\.content) == [.note(.waiting(machine: "Work", .agentUnreachable(.agentNotRunning)))])

        state.catalog.machines[M.mac]?.phase = .ready
        state.workspaces[id: workspace]?.tabs[0].relay?.phase = .rejoining

        #expect(state.shownPanes?.panes.map(\.content) == [.note(.connecting(machine: "Work"))])

        state.workspaces[id: workspace]?.tabs[0].relay?.phase = .reconnecting(hasView: true)

        #expect(state.shownPanes?.panes.first?.content == .reconnecting(.reconnecting(machine: "Work")))

        state.workspaces[id: workspace]?.tabs[0].relay?.phase = .unattached
        state.catalog.machines[M.mac]?.mirror?.sessions[0].state = .ended

        #expect(state.shownPanes?.panes.first?.content == .ended(EndedTab(tab: tab, reason: nil, startFailed: false, canStartAgain: true)))
    }
}
