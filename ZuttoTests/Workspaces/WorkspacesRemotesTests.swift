//
//  WorkspacesRemotesTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoRelay

/// Workspaces on other machines, in the window's reducer: making one, bringing one
/// back, what a change to the list of machines does to those that are open, which
/// workspaces are in sight, and what stays on its machine.
struct WorkspacesRemotesTests {
    private static let playground = RemoteMachine.sample(name: "Playground")
    private static let attic = RemoteMachine.sample(name: "Attic", destination: "attic")
    private static let first = SessionID(build: .debug, uuid: UUID(uuidString: "11111111-2222-3333-4444-555555555555")!)
    private static let second = SessionID(build: .debug, uuid: UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE")!)

    private func list(_ machines: [RemoteMachine]) -> WorkspacesAction {
        .remotes(.loaded(RemoteMachineList(machines: machines)))
    }

    /// A window that knows these machines, with a workspace on this Mac (1) that has
    /// one tab and is selected.
    private func makeWindow(machines: [RemoteMachine] = [playground, attic]) -> WorkspacesState {
        var state = WorkspacesState.sample(ids: [1], selection: 1)

        state.workspaces[0] = .sample(id: 1, tabs: [1], selected: 1)
        state.remotes.machines = machines

        return state
    }

    /// The window with a second workspace (2), on the playground and selected, whose
    /// two tabs have sessions and views.
    private func makeWindowWithARemoteWorkspace(machines: [RemoteMachine] = [playground, attic]) -> WorkspacesState {
        var state = makeWindow(machines: machines)
        var workspace = Workspace.sample(id: 2, tabs: [1, 2], selected: 2, machine: "Playground")

        workspace.tabs[0].relay = TabRelay(session: Self.first)
        workspace.tabs[1].relay = TabRelay(session: Self.second)

        state.workspaces.append(workspace)
        state.selection = 2
        state.createdCount = 2

        return state
    }

    // MARK: Hosts

    /// A machine that is switched off or gone from the list has no workspace in use:
    /// its catalog's left the window with it.
    @Test func workspaceIsOnWhatTheListSaysItsMachineIsNow() {
        var state = makeWindowWithARemoteWorkspace()

        #expect(state.host(of: state.workspaces[0]) == .thisMac)
        #expect(state.host(of: state.workspaces[1]) == .machine(Self.playground))

        state.remotes.machines = [.sample(name: "Playground", isEnabled: false)]

        #expect(state.host(of: state.workspaces[1]) == nil)

        state.remotes.machines = [Self.attic]

        #expect(state.host(of: state.workspaces[1]) == nil)
    }

    @Test func hostSaysWhereItsSessionsAre() {
        let there = WorkspaceHost.machine(Self.playground)

        #expect([WorkspaceHost.thisMac, there].map(\.machine) == [nil, Self.playground])
        #expect([WorkspaceHost.thisMac, there].map(\.place) == [.thisMac, .machine(Self.playground)])
    }

    // MARK: Making a workspace on a machine

    /// The list may have changed since the menu that offered the machine was drawn.
    @Test(arguments: ["Cellar", "Build box", ""])
    func workspaceOnAMachineThatIsNotOfferedIsNotMade(name: String) {
        var state = makeWindow(machines: [Self.playground, .sample(name: "Build box", isEnabled: false)])

        expect(.machine(.machine(name), .newWorkspace), on: &state)
    }

    /// The plain "New Workspace" stays on this Mac while a workspace of this Mac is
    /// selected, with machines listed or not (at home, without the tab's directory).
    @Test func plainNewWorkspaceIsOnThisMac() {
        var state = makeWindow()
        state.config = Config(values: ["workspace-inherit-working-directory": ["false"]])

        workspacesReduce(state: &state, action: .addWorkspace)

        #expect(state.workspaces.last?.machine == nil)
        #expect(state.workspaces.last?.tabs.first?.relay == nil)
    }

    // MARK: A machine that is gone

    /// A question about closing what went out of sight goes with it.
    @Test func questionAboutAWorkspaceThatWentOutOfSightIsWithdrawn() {
        var state = makeWindowWithARemoteWorkspace()

        state.closing.confirmation = CloseConfirmation(target: .workspace(2), processNames: ["a program on the remote machine"])

        let effects = workspacesReduce(state: &state, action: list([.sample(name: "Playground", isEnabled: false)]))

        #expect(state.closing.confirmation == nil)
        #expect(effects.last == .closing(.withdrawQuestion))
    }

    /// A list that could not be read takes no machine away: nothing is let go of.
    @Test func listThatCouldNotBeReadLeavesEveryConnectionAsItIs() {
        var state = makeWindowWithARemoteWorkspace()

        expect(.remotes(.loadFailed(message: "not JSON")), on: &state) {
            $0.remotes.failure = "not JSON"
        }
    }

    @Test func listThatIsReadAgainUnchangedTouchesNothing() {
        var state = makeWindowWithARemoteWorkspace()

        expect(list([Self.playground, Self.attic]), on: &state)
    }

    /// An entry that fails its check is no machine any more: it does not keep the
    /// entry it had, which would hide the mistake.
    @Test func machineWhoseEntryIsRefusedOnAReloadIsGone() {
        var state = makeWindowWithARemoteWorkspace()
        let refused = RemoteMachineList(machines: [Self.attic], problems: [.badDestination(machine: "Playground", .startsWithDash)])

        let effects = workspacesReduce(state: &state, action: .remotes(.loaded(refused)))

        #expect(effects.contains(.remotes(.disconnect(Self.playground))))
        #expect(state.remotes.problems == [.badDestination(machine: "Playground", .startsWithDash)])
    }

    // MARK: The header's Reconnect and Log In

    @Test func reconnectOnThisMacsHeaderOrOnAMachineThatCannotBeWorkedOnDoesNothing() {
        var state = makeWindowWithARemoteWorkspace()

        state.workspaces[1].tabs[0].relay?.phase = .lost(.connectionLost)

        expect(.machine(.thisMac, .reconnect), on: &state)

        state.remotes.machines = [Self.attic]

        expect(.machine(.machine("Playground"), .reconnect), on: &state)
    }

    /// Logging in happens in a terminal, where ssh can ask: a workspace on this Mac
    /// is added, and the machine's login line is entered in its tab.
    @Test func logInOnAMachinesHeaderOpensATabOnThisMacAndEntersTheLoginLineThere() {
        var state = makeWindowWithARemoteWorkspace()

        expect(
            .machine(.machine("Playground"), .logIn),
            on: &state,
            effects: [.tabs(.startSession(tabID(3, 1), .direct)), .remotes(.logIn(Self.playground, inTab: tabID(3, 1)))]
        ) {
            $0.workspaces.append(.sample(id: 3, tabs: [1], selected: 1))
            $0.selection = 3
            $0.createdCount = 3
        }

        #expect(state.workspaces[2].machine == nil)
    }

    /// There is nothing to log in to on this Mac, and no line for a machine that is
    /// switched off or gone from the list.
    @Test(arguments: [SidebarSection.ID.thisMac, .machine("Build box"), .machine("Cellar")])
    func logInOnAnyOtherHeaderDoesNothing(section: SidebarSection.ID) {
        var state = makeWindowWithARemoteWorkspace(machines: [Self.playground, .sample(name: "Build box", isEnabled: false)])

        expect(.machine(section, .logIn), on: &state)
    }

    // MARK: Disable

    @Test func disableOnAMachinesHeaderWritesThatItIsOff() {
        var state = makeWindowWithARemoteWorkspace()

        expect(
            .machine(.machine("Playground"), .disable),
            on: &state,
            effects: [.remotes(.write(.change("Playground", MachineChange(isEnabled: false))))]
        )
    }

    @Test(arguments: [SidebarSection.ID.thisMac, .machine("Build box"), .machine("Cellar")])
    func disableOnAnyOtherHeaderDoesNothing(section: SidebarSection.ID) {
        var state = makeWindowWithARemoteWorkspace(machines: [Self.playground, .sample(name: "Build box", isEnabled: false)])

        expect(.machine(section, .disable), on: &state)
    }

    @Test func changeThatWasNotMadeIsSaidWhereThePersonAsked() {
        var state = makeWindow()

        expect(.remotes(.writeFailed(message: "No")), on: &state, effects: [.remotes(.load)]) { $0.remotes.writeFailure = "No" }
        expect(.remotes(.writeFailureDismissed), on: &state) { $0.remotes.writeFailure = nil }

        state.frontWindow = .settings

        expect(.remotes(.writeFailed(message: "No")), on: &state, effects: [.remotes(.load)]) { $0.settings.failure = "No" }
    }

    /// The sidebar follows the list's order, and nothing else happens.
    @Test func machinesInAnotherOrderTouchNothing() {
        var state = makeWindowWithARemoteWorkspace()

        expect(list([Self.attic, Self.playground]), on: &state) { $0.remotes.machines = [Self.attic, Self.playground] }

        #expect(state.sidebarSections.map(\.id) == [.thisMac, .machine("Attic"), .machine("Playground")])
    }

    // MARK: Selecting

    private func makeWindowWithWorkspaces(on machines: [RemoteMachine.ID?], listed: [RemoteMachine]) -> WorkspacesState {
        var state = WorkspacesState.sample(ids: Array(1...machines.count), selection: 1)

        for (index, machine) in machines.enumerated() {
            state.workspaces[index].machine = machine
        }

        state.remotes.machines = listed

        return state
    }

    /// The order is the sidebar's: this Mac first, then each machine as the list has
    /// them, each in the window's order.
    @Test func workspacesInSightAreInTheOrderOfTheSidebar() {
        let state = makeWindowWithWorkspaces(
            on: ["Attic", nil, "Playground", nil, "Attic"],
            listed: [Self.playground, .sample(name: "Build box", isEnabled: false), Self.attic]
        )

        #expect(state.shownWorkspaces.map(\.id) == [2, 4, 3, 1, 5])
    }

    @Test func nextAndPreviousWorkspaceStepThroughThoseInSightInTheSidebarsOrder() {
        var state = makeWindowWithWorkspaces(
            on: ["Attic", nil, "Build box", "Playground"],
            listed: [Self.playground, .sample(name: "Build box", isEnabled: false), Self.attic]
        )

        // In sight, in order: 2 (this Mac), 4 (Playground), 1 (Attic).
        state.selection = 2

        workspacesReduce(state: &state, action: .selectNextWorkspace)
        #expect(state.selection == 4)

        workspacesReduce(state: &state, action: .selectNextWorkspace)
        #expect(state.selection == 1)

        workspacesReduce(state: &state, action: .selectNextWorkspace)
        #expect(state.selection == 2)

        workspacesReduce(state: &state, action: .selectPreviousWorkspace)
        #expect(state.selection == 1)
    }

    @Test func commandsThatStepThroughWorkspacesCountThoseInSight() {
        var state = makeWindowWithWorkspaces(on: [nil, "Build box"], listed: [.sample(name: "Build box", isEnabled: false)])

        #expect(!AppCommand.nextWorkspace.isEnabled(in: state))
        #expect(!AppCommand.previousWorkspace.isEnabled(in: state))

        state.remotes.machines = [.sample(name: "Build box")]

        #expect(AppCommand.nextWorkspace.isEnabled(in: state))
    }

    /// With one workspace in sight, "Close Tab" on its empty tab strip closes the
    /// window, also while another workspace is out of sight.
    @Test func closeTabOnTheOnlyWorkspaceInSightClosesTheWindow() {
        let state = makeWindowWithWorkspaces(on: [nil, "Build box"], listed: [.sample(name: "Build box", isEnabled: false)])

        #expect(AppCommand.closeTab.action(in: state) == .closing(.windowCloseRequested))
    }

    /// The only workspace in sight stays when its last tab goes, so that the window
    /// does, whatever is out of sight.
    @Test func onlyWorkspaceInSightStaysWhenItsLastTabCloses() {
        var state = makeWindowWithWorkspaces(on: [nil, "Build box"], listed: [.sample(name: "Build box", isEnabled: false)])

        state.config = Config(values: ["workspace-close-on-last-tab": ["true"]])
        state.workspaces[0] = .sample(id: 1, tabs: [1], selected: 1)

        workspacesReduce(state: &state, action: .tabs(.terminal(tabID(1, 1), .exited(code: 0, ranFor: .seconds(60))), in: 1))

        #expect(state.workspaces.map(\.id) == [1, 2])
        #expect(state.workspaces[0].tabs.isEmpty)
    }

    // MARK: Closing

    /// The selection moves to the workspace that takes its place in the sidebar,
    /// among those in sight.
    @Test func closingTheSelectedWorkspaceSelectsItsNeighborInTheSidebar() {
        var state = makeWindowWithWorkspaces(
            on: ["Playground", nil, "Build box", "Playground"],
            listed: [Self.playground, .sample(name: "Build box", isEnabled: false)]
        )

        // In sight, in order: 2 (this Mac), 1 and 4 (Playground).
        state.selection = 1

        workspacesReduce(state: &state, action: .closing(.runningProcessesChecked(target: .workspace(1), processNames: [])))

        #expect(state.workspaces.map(\.id) == [2, 3, 4])
        #expect(state.selection == 4)

        workspacesReduce(state: &state, action: .closing(.runningProcessesChecked(target: .workspace(4), processNames: [])))

        #expect(state.selection == 2)
    }

    // MARK: Tabs stay on their machine

    @Test func tabsCanBeDroppedOnlyOnWorkspacesOfTheSameMachineThatAreInSight() {
        var state = makeWindowWithWorkspaces(
            on: [nil, "Playground", nil, "Playground", "Attic", "Build box", "Build box"],
            listed: [Self.playground, Self.attic, .sample(name: "Build box", isEnabled: false)]
        )

        state.selection = 1
        #expect(state.tabDropTargets == [3])

        state.selection = 2
        #expect(state.tabDropTargets == [4])

        state.selection = 5
        #expect(state.tabDropTargets == [])

        // A machine that cannot be worked on has no session to move.
        state.remotes.machines = [Self.attic]
        state.selection = 2
        #expect(state.tabDropTargets == [])
    }
}
