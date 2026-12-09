//
//  WorkspacesRemotesTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay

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

    @Test func workspaceIsOnWhatTheListSaysItsMachineIsNow() {
        var state = makeWindowWithARemoteWorkspace()

        #expect(state.host(of: state.workspaces[0]) == .thisMac)
        #expect(state.host(of: state.workspaces[1]) == .machine(Self.playground))
        #expect(state.host(ofWorkspace: 2) == .machine(Self.playground))
        #expect(state.host(ofWorkspace: 9) == .thisMac)

        state.remotes.machines = [.sample(name: "Playground", isEnabled: false)]

        #expect(state.host(ofWorkspace: 2) == .unavailable("Playground", .switchedOff))

        state.remotes.machines = [Self.attic]

        #expect(state.host(ofWorkspace: 2) == .unavailable("Playground", .notListed))
    }

    @Test func hostSaysWhatCanBeDoneOnIt() {
        let off = WorkspaceHost.unavailable("Playground", .switchedOff)
        let gone = WorkspaceHost.unavailable("Playground", .notListed)
        let there = WorkspaceHost.machine(Self.playground)

        #expect([WorkspaceHost.thisMac, there, off, gone].map(\.isRemote) == [false, true, true, true])
        #expect([WorkspaceHost.thisMac, there, off, gone].map(\.isAvailable) == [true, true, false, false])
        #expect([WorkspaceHost.thisMac, there, off, gone].map(\.isShown) == [true, true, false, true])
        #expect([WorkspaceHost.thisMac, there, off, gone].map(\.machine) == [nil, Self.playground, nil, nil])
        #expect([WorkspaceHost.thisMac, there, off, gone].map(\.name) == [nil, "Playground", "Playground", "Playground"])
    }

    // MARK: Making a workspace on a machine

    /// Its first tab is a session there: behind the relay whatever the settings say,
    /// in no directory of this Mac, and started on the machine as the list has it.
    @Test func workspaceOnAMachineStartsWithATabThatIsASessionThere() {
        var state = makeWindow()

        state.config = .inAppView

        #expect(!state.config.usesBackgroundSessions)

        expect(
            .machine(.machine("Playground"), .newWorkspace),
            on: &state,
            effects: [.tabs(.startSession(tabID(2, 1), .relayed, on: .machine(Self.playground)))]
        ) {
            var workspace = Workspace.sample(id: 2, tabs: [1], selected: 1, machine: "Playground")

            workspace.tabs[0].relay = TabRelay()

            $0.workspaces.append(workspace)
            $0.selection = 2
            $0.createdCount = 2
        }
    }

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

    @Test func newTabInAWorkspaceOnAMachineIsASessionThereAndAsksNothingOfThisMac() {
        var state = makeWindowWithARemoteWorkspace()

        state.config = Config(values: ["tab-inherit-working-directory": ["true"]])

        expect(.tabs(.newTab, in: 2), on: &state, effects: [.tabs(.startSession(tabID(2, 3), .relayed, on: .machine(Self.playground)))]) {
            $0.workspaces[1].tabs.append(WorkspaceTab(id: tabID(2, 3), relay: TabRelay()))
            $0.workspaces[1].selectedTab = tabID(2, 3)
            $0.workspaces[1].createdTabCount = 3
        }
    }

    // MARK: A machine that is gone

    /// Every tab lets go of its session, which runs on there, and waits. The
    /// connection the tabs shared is ended at once. A workspace on this Mac, and one
    /// on another machine, is left alone.
    @Test func machineThatIsRemovedParksItsTabsAndEndsItsConnection() {
        var state = makeWindowWithARemoteWorkspace()

        expect(
            list([Self.attic]),
            on: &state,
            effects: [
                .tabs(.letGoOfSession(tabID(2, 1))),
                .tabs(.letGoOfSession(tabID(2, 2))),
                .remotes(.disconnect(Self.playground)),
            ]
        ) {
            $0.remotes.machines = [Self.attic]
            $0.workspaces[1].tabs[0].relay?.phase = .rejoining
            $0.workspaces[1].tabs[1].relay?.phase = .rejoining
        }

        // It stays in sight, under its saved name, and selected.
        #expect(state.shownWorkspaces.map(\.id) == [1, 2])
        #expect(state.host(ofWorkspace: 2) == .unavailable("Playground", .notListed))
    }

    /// A workspace whose machine is switched off goes out of sight, and the window
    /// shows one that is in sight.
    @Test func machineThatIsSwitchedOffParksItsTabsAndTakesItsWorkspacesOutOfSight() {
        var state = makeWindowWithARemoteWorkspace()
        let off = RemoteMachine.sample(name: "Playground", isEnabled: false)

        expect(
            list([off, Self.attic]),
            on: &state,
            effects: [
                .tabs(.letGoOfSession(tabID(2, 1))),
                .tabs(.letGoOfSession(tabID(2, 2))),
                .remotes(.disconnect(Self.playground)),
            ]
        ) {
            $0.remotes.machines = [off, Self.attic]
            $0.workspaces[1].tabs[0].relay?.phase = .rejoining
            $0.workspaces[1].tabs[1].relay?.phase = .rejoining
            $0.selection = 1
        }

        #expect(state.shownWorkspaces.map(\.id) == [1])
        #expect(state.workspaces.map(\.id) == [1, 2])
    }

    /// With nothing left in sight, the window gets a workspace on this Mac.
    @Test func machineThatIsSwitchedOffWithNoOtherWorkspaceLeavesTheWindowOneOnThisMac() {
        var state = makeWindowWithARemoteWorkspace(machines: [Self.playground])

        state.workspaces.removeFirst()

        let effects = workspacesReduce(state: &state, action: list([.sample(name: "Playground", isEnabled: false)]))

        #expect(effects == [
            .tabs(.letGoOfSession(tabID(2, 1))),
            .tabs(.letGoOfSession(tabID(2, 2))),
            .remotes(.disconnect(Self.playground)),
            .tabs(.startSession(tabID(3, 1), .direct)),
        ])
        #expect(state.workspaces.map(\.id) == [2, 3])
        #expect(state.workspaces[1].machine == nil)
        #expect(state.selection == 3)
        #expect(state.shownWorkspaces.map(\.id) == [3])
    }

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
        #expect(state.host(ofWorkspace: 2) == .unavailable("Playground", .notListed))
        #expect(state.remotes.problems == [.badDestination(machine: "Playground", .startsWithDash)])
    }

    // MARK: A machine that is back

    /// Its tabs find their sessions again, on the machine as the list has it now.
    @Test func machineThatIsBackConnectsItsTabsToTheirSessions() {
        var state = makeWindowWithARemoteWorkspace()

        workspacesReduce(state: &state, action: list([Self.attic]))

        expect(
            list([Self.attic, Self.playground]),
            on: &state,
            effects: [
                .tabs(.rejoinSession(tabID(2, 1), Self.first, on: .machine(Self.playground))),
                .tabs(.rejoinSession(tabID(2, 2), Self.second, on: .machine(Self.playground))),
            ]
        ) {
            $0.remotes.machines = [Self.attic, Self.playground]
        }
    }

    /// A tab that had no session yet when its machine went gets one when it is back.
    @Test func tabThatWaitedWithoutASessionGetsOneWhenItsMachineIsBack() {
        var state = makeWindowWithARemoteWorkspace()

        state.workspaces[1].tabs[1].relay = TabRelay()

        workspacesReduce(state: &state, action: list([]))

        #expect(state.workspaces[1].tabs[1].relay == TabRelay(phase: .rejoining))

        expect(
            list([Self.playground]),
            on: &state,
            effects: [
                .tabs(.rejoinSession(tabID(2, 1), Self.first, on: .machine(Self.playground))),
                .tabs(.startSession(tabID(2, 2), .relayed, on: .machine(Self.playground))),
            ]
        ) {
            $0.remotes.machines = [Self.playground]
            $0.workspaces[1].tabs[1].relay = TabRelay()
        }
    }

    /// The machine is reached elsewhere: its tabs let go, the connection to where it
    /// was is ended, and the tabs find their sessions where it is now.
    @Test func machineWithAnotherDestinationIsLetGoOfAndFoundAgainThere() {
        var state = makeWindowWithARemoteWorkspace(machines: [Self.playground])
        let moved = RemoteMachine.sample(name: "Playground", destination: "claude@192.168.34.6")

        expect(
            list([moved]),
            on: &state,
            effects: [
                .tabs(.letGoOfSession(tabID(2, 1))),
                .tabs(.letGoOfSession(tabID(2, 2))),
                .remotes(.disconnect(Self.playground)),
                .tabs(.rejoinSession(tabID(2, 1), Self.first, on: .machine(moved))),
                .tabs(.rejoinSession(tabID(2, 2), Self.second, on: .machine(moved))),
            ]
        ) {
            $0.remotes.machines = [moved]
            $0.workspaces[1].tabs[0].relay?.phase = .rejoining
            $0.workspaces[1].tabs[1].relay?.phase = .rejoining
        }
    }

    /// A tab that had lost its session, whatever it was, is tried again with the
    /// machine: what the machine says then decides.
    @Test func tabThatHadLostItsSessionIsTriedAgainWhenItsMachineIsBack() {
        var state = makeWindowWithARemoteWorkspace(machines: [Self.playground])

        state.workspaces[1].tabs[0].relay?.phase = .lost(.couldNotReach(.toolMissing))

        workspacesReduce(state: &state, action: list([]))

        let effects = workspacesReduce(state: &state, action: list([Self.playground]))

        #expect(effects == [
            .tabs(.rejoinSession(tabID(2, 1), Self.first, on: .machine(Self.playground))),
            .tabs(.rejoinSession(tabID(2, 2), Self.second, on: .machine(Self.playground))),
        ])
    }

    /// A machine that is switched on again brings its workspaces back into sight. The
    /// window keeps showing what it shows.
    @Test func machineThatIsSwitchedOnBringsItsWorkspacesBackIntoSight() {
        var state = makeWindowWithARemoteWorkspace(machines: [Self.playground])

        workspacesReduce(state: &state, action: list([.sample(name: "Playground", isEnabled: false)]))

        #expect(state.selection == 1)

        workspacesReduce(state: &state, action: list([Self.playground]))

        #expect(state.shownWorkspaces.map(\.id) == [1, 2])
        #expect(state.selection == 1)
        #expect(state.workspaces[1].tabs.map(\.relay?.phase) == [.rejoining, .rejoining])
    }

    // MARK: The header's Reconnect and Log In

    /// Every tab on the machine that lost its session in a way that can mend is tried
    /// again, each as "Reconnect Tab" tries one. A tab that has its session is left
    /// alone, and so is everything on this Mac and on other machines.
    @Test func reconnectOnAMachinesHeaderTriesEveryLostTabOnItAgain() {
        var state = makeWindowWithARemoteWorkspace()
        var other = Workspace.sample(id: 3, tabs: [1, 2], selected: 1, machine: "Playground")
        var elsewhere = Workspace.sample(id: 4, tabs: [1], selected: 1, machine: "Attic")
        let third = SessionID(build: .debug, uuid: UUID(uuidString: "CCCCCCCC-0000-0000-0000-000000000001")!)

        state.workspaces[1].tabs[0].relay?.phase = .lost(.connectionLost)
        other.tabs[0].relay = TabRelay(session: third, phase: .lost(.couldNotStart(.toolMissing)))
        other.tabs[1].relay = TabRelay(session: third, phase: .lost(.sessionEnded))
        elsewhere.tabs[0].relay = TabRelay(session: third, phase: .lost(.connectionLost))
        state.workspaces += [other, elsewhere]

        expect(
            .machine(.machine("Playground"), .reconnect),
            on: &state,
            effects: [
                .tabs(.letGoOfSession(tabID(2, 1))),
                .tabs(.rejoinSession(tabID(2, 1), Self.first, on: .machine(Self.playground))),
                .tabs(.letGoOfSession(tabID(3, 1))),
                .tabs(.startSession(tabID(3, 1), .relayed, on: .machine(Self.playground))),
            ]
        ) {
            $0.workspaces[1].tabs[0].relay?.phase = .rejoining
            $0.workspaces[2].tabs[0].relay = TabRelay()
        }
    }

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

    // MARK: Bringing a layout back

    private func makeLayout() -> SavedLayout {
        var session = Self.first.saved

        session.machine = "Playground"

        return SavedLayout(
            version: 2,
            workspaces: [
                SavedWorkspace(id: 1, tabs: [SavedTab(number: 1, directory: "/work")], selectedTab: 1, createdTabCount: 1),
                SavedWorkspace(
                    id: 2,
                    machine: "Playground",
                    tabs: [SavedTab(number: 1, session: session), SavedTab(number: 2)],
                    selectedTab: 1,
                    createdTabCount: 2
                ),
            ],
            selection: 2,
            createdCount: 2
        )
    }

    /// A tab finds its session on the machine again, and one that had none gets one
    /// there. Nothing of this Mac is started for either.
    @Test func workspaceOnAMachineComesBackWithItsTabsConnectedThere() {
        var state = WorkspacesState()

        state.remotes.machines = [Self.playground]

        let effects = workspacesReduce(state: &state, action: .layout(.loaded(makeLayout())))

        #expect(effects == [
            .tabs(.startSession(tabID(1, 1), .direct)),
            .tabs(.rejoinSession(tabID(2, 1), Self.first, on: .machine(Self.playground))),
            .tabs(.startSession(tabID(2, 2), .relayed, on: .machine(Self.playground))),
        ])
        #expect(state.workspaces[1].machine == "Playground")
        #expect(state.workspaces[1].tabs.map(\.relay) == [TabRelay(session: Self.first, phase: .rejoining), TabRelay()])
        #expect(state.selection == 2)
    }

    /// The list could not be read, or does not have the machine: nothing is started
    /// anywhere for its tabs, least of all on this Mac. They wait, in sight.
    @Test func workspaceWhoseMachineIsNotListedComesBackParkedAndStartsNothing() {
        var state = WorkspacesState()

        state.remotes.failure = "remotes.json could not be read"

        let effects = workspacesReduce(state: &state, action: .layout(.loaded(makeLayout())))

        #expect(effects == [.tabs(.startSession(tabID(1, 1), .direct))])
        #expect(state.workspaces[1].tabs.map(\.relay?.phase) == [.rejoining, .rejoining])
        #expect(state.shownWorkspaces.map(\.id) == [1, 2])
        #expect(state.selection == 2)

        // The list is read after all: the tabs are connected, each once.
        let later = workspacesReduce(state: &state, action: list([Self.playground]))

        #expect(later == [
            .tabs(.rejoinSession(tabID(2, 1), Self.first, on: .machine(Self.playground))),
            .tabs(.startSession(tabID(2, 2), .relayed, on: .machine(Self.playground))),
        ])
    }

    /// A workspace whose machine is switched off comes back out of sight, and the
    /// window shows another.
    @Test func workspaceWhoseMachineIsSwitchedOffComesBackOutOfSight() {
        var state = WorkspacesState()

        state.remotes.machines = [.sample(name: "Playground", isEnabled: false)]

        let effects = workspacesReduce(state: &state, action: .layout(.loaded(makeLayout())))

        #expect(effects == [.tabs(.startSession(tabID(1, 1), .direct))])
        #expect(state.workspaces.map(\.id) == [1, 2])
        #expect(state.shownWorkspaces.map(\.id) == [1])
        #expect(state.selection == 1)
    }

    /// It is still kept: its sessions run on, and switching the machine on finds them.
    @Test func workspaceThatIsOutOfSightIsStillSaved() {
        var state = WorkspacesState()

        state.remotes.machines = [.sample(name: "Playground", isEnabled: false)]
        workspacesReduce(state: &state, action: .layout(.loaded(makeLayout())))

        #expect(state.layout.workspaces.map(\.id) == [1, 2])
        #expect(state.layout.workspaces[1].tabs[0].session?.id == Self.first.uuid.uuidString)
        #expect(state.layout.version == 2)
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
    /// them, then machines the list does not have, each in the window's order.
    @Test func workspacesInSightAreInTheOrderOfTheSidebar() {
        let state = makeWindowWithWorkspaces(
            on: ["Attic", nil, "Cellar", "Playground", nil, "Attic", "Build box"],
            listed: [Self.playground, .sample(name: "Build box", isEnabled: false), Self.attic]
        )

        #expect(state.shownWorkspaces.map(\.id) == [2, 5, 4, 1, 6, 3])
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

    /// Closing a workspace on a machine ends its sessions there: a tab that speaks to
    /// its session tells it, and for one that cannot the machine is asked.
    @Test func closingAWorkspaceOnAMachineEndsItsSessionsThere() {
        var state = makeWindowWithARemoteWorkspace()

        state.workspaces[1].tabs[1].relay?.phase = .lost(.connectionLost)

        let effects = workspacesReduce(state: &state, action: .closing(.runningProcessesChecked(target: .workspace(2), processNames: [])))

        #expect(effects == [
            .tabs(.endSession(tabID(2, 1))),
            .tabs(.endSession(tabID(2, 2))),
            .tabs(.endSessionNow(tabID(2, 2), Self.second, on: .machine(Self.playground))),
        ])
        #expect(state.workspaces.map(\.id) == [1])
        #expect(state.selection == 1)
    }

    /// A workspace whose machine is not in the list closes without asking that
    /// machine anything: its sessions stay there.
    @Test func closingAParkedWorkspaceLeavesItsSessionsOnTheirMachine() {
        var state = makeWindowWithARemoteWorkspace()

        workspacesReduce(state: &state, action: list([]))

        let effects = workspacesReduce(state: &state, action: .closing(.runningProcessesChecked(target: .workspace(2), processNames: [])))

        #expect(effects == [.tabs(.endSession(tabID(2, 1))), .tabs(.endSession(tabID(2, 2)))])
        #expect(state.workspaces.map(\.id) == [1])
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

    /// A tab is a session on its workspace's machine, and stays there.
    @Test(arguments: [(2, 1), (1, 2), (2, 3)])
    func tabDroppedOnAWorkspaceOfAnotherMachineStaysWhereItIs(source: Int, target: Int) {
        var state = makeWindowWithWorkspaces(on: [nil, "Playground", "Attic"], listed: [Self.playground, Self.attic])

        for index in state.workspaces.indices {
            state.workspaces[index] = .sample(id: index + 1, tabs: [1], selected: 1, machine: state.workspaces[index].machine)
        }

        expect(.workspace(target, .tabsDropped([tabID(source, 1)])), on: &state)
    }

    /// Between two workspaces of one machine it moves, with its session.
    @Test func tabDroppedOnAWorkspaceOfTheSameMachineMovesWithItsSession() {
        var state = makeWindowWithWorkspaces(on: ["Playground", "Playground"], listed: [Self.playground])

        state.workspaces[0] = .sample(id: 1, tabs: [1, 2], selected: 1, machine: "Playground")
        state.workspaces[1] = .sample(id: 2, tabs: [1], selected: 1, machine: "Playground")
        state.workspaces[0].tabs[1].status = .claudeCode()
        state.config = Config(values: ["tab-restore-claude-code-session": ["true"]])

        let effects = workspacesReduce(state: &state, action: .workspace(2, .tabsDropped([tabID(1, 2)])))

        #expect(effects == [.tabs(.moveSession(tabID(1, 2), to: tabID(2, 2)))])
        #expect(state.workspaces[0].tabs.map(\.id) == [tabID(1, 1)])
        #expect(state.workspaces[1].tabs.map(\.id) == [tabID(2, 1), tabID(2, 2)])
    }

    @Test func tabsAreNotMovedBetweenWorkspacesOfAMachineThatCannotBeWorkedOn() {
        var state = makeWindowWithWorkspaces(on: ["Playground", "Playground"], listed: [])

        state.workspaces[0] = .sample(id: 1, tabs: [1, 2], selected: 1, machine: "Playground")
        state.workspaces[1] = .sample(id: 2, tabs: [1], selected: 1, machine: "Playground")

        expect(.workspace(2, .tabsDropped([tabID(1, 2)])), on: &state)
    }

    // MARK: Quitting without a layout

    /// With no layout kept, nobody would find the sessions again: those on a machine
    /// that can be worked on are ended by asking it, on the way out. A machine that
    /// cannot be worked on is not connected to, and keeps its sessions.
    @Test func quittingWithoutALayoutEndsTheSessionsOnMachinesThatCanBeWorkedOn() {
        var state = makeWindowWithARemoteWorkspace(machines: [Self.playground])
        var parked = Workspace.sample(id: 3, tabs: [1], selected: 1, machine: "Cellar")
        let third = SessionID(build: .debug, uuid: UUID())

        parked.tabs[0].relay = TabRelay(session: third, phase: .rejoining)

        state.workspaces.append(parked)
        state.layoutPhase = .off

        let effects = workspacesReduce(state: &state, action: .appWillQuit)

        #expect(effects == [
            .tabs(.endSessionNow(tabID(2, 1), Self.first, on: .machine(Self.playground))),
            .tabs(.endSessionNow(tabID(2, 2), Self.second, on: .machine(Self.playground))),
            .remotes(.disconnectAll),
        ])
    }

    /// With a layout kept, quitting ends nothing: the sessions are found again.
    @Test func quittingWithALayoutEndsNoSessionOnAnyMachine() {
        var state = makeWindowWithARemoteWorkspace()

        state.layoutPhase = .loaded

        let effects = workspacesReduce(state: &state, action: .appWillQuit)

        #expect(!effects.contains { effect in
            if case .tabs(.endSessionNow) = effect {
                return true
            }

            return false
        })
    }

    /// Quitting never asks about a tab on another machine: its session outlives the app.
    @Test func tabsOnAMachineAreNotAmongThoseThatEndWithTheApp() {
        let state = makeWindowWithARemoteWorkspace()

        #expect(state.tabsThatEndWithTheApp == [tabID(1, 1)])
    }
}
