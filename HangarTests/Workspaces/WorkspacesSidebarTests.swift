//
//  WorkspacesSidebarTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import HangarKit

/// What the sidebar shows of the workspaces and the machines: whether it groups them,
/// the groups and their order, collapsing a group to its header, what is wrong with
/// the list, moving a workspace among those of its machine, and what the window says
/// in place of a terminal.
struct WorkspacesSidebarTests {
    private static let playground = RemoteMachine.sample(name: "Playground")
    private static let attic = RemoteMachine.sample(name: "Attic", destination: "attic")
    private static let buildBox = RemoteMachine.sample(name: "Build box", destination: "build", isEnabled: false)

    /// A window with one workspace for each entry, on the machine it names, numbered
    /// from 1, and these machines in the list.
    private func makeWindow(on machines: [RemoteMachine.ID?], listed: [RemoteMachine]) -> WorkspacesState {
        var state = WorkspacesState.sample(ids: machines.isEmpty ? [] : Array(1...machines.count), selection: machines.isEmpty ? nil : 1)

        for (index, machine) in machines.enumerated() {
            state.workspaces[index].machine = machine
        }

        state.remotes.machines = listed

        return state
    }

    private func ids(_ sections: [SidebarSection]) -> [[Int]] {
        sections.map { $0.workspaces.map(\.id) }
    }

    // MARK: Grouping

    /// Whoever lists no machine has the sidebar they always had.
    @Test func sidebarIsPlainWithoutAMachine() {
        let state = makeWindow(on: [nil, nil], listed: [])

        #expect(!state.isSidebarGrouped)
        #expect(state.sidebarSections == [SidebarSection(id: .thisMac, workspaces: state.workspaces)])
        #expect(state.machinesOffered.isEmpty)
    }

    /// A machine that is switched off is shown nowhere, and does not group the sidebar.
    @Test func machineThatIsSwitchedOffDoesNotGroupTheSidebar() {
        let state = makeWindow(on: [nil, "Build box"], listed: [Self.buildBox])

        #expect(!state.isSidebarGrouped)
        #expect(ids(state.sidebarSections) == [[1]])
        #expect(state.machinesOffered.isEmpty)
    }

    @Test func sidebarIsGroupedOnceAMachineIsListedAndInUse() {
        let state = makeWindow(on: [nil], listed: [Self.playground])

        #expect(state.isSidebarGrouped)
        #expect(state.machinesOffered == [Self.playground])
    }

    /// The list could not be read at launch, and the layout brought a workspace on a
    /// machine back: the sidebar still tells it from those on this Mac.
    @Test func sidebarIsGroupedWhenTheListFailedAndAWorkspaceIsOnAMachine() {
        var state = makeWindow(on: [nil, "Playground"], listed: [])

        state.remotes.failure = "remotes.json could not be read: not JSON"

        #expect(state.isSidebarGrouped)
        #expect(state.sidebarSections.map(\.id) == [.thisMac, .machine("Playground")])
        #expect(state.machinesOffered.isEmpty)
    }

    // MARK: The groups

    /// This Mac first, then the machines in the order the list has them, then those
    /// only a workspace knows. Within a group the workspaces keep the window's order.
    @Test func groupsAreThisMacThenTheMachinesAsListedThenTheOnesNotListed() {
        let state = makeWindow(
            on: ["Attic", nil, "Cellar", "Playground", nil, "Attic", "Loft", "Cellar"],
            listed: [Self.playground, Self.buildBox, Self.attic]
        )

        #expect(state.sidebarSections.map(\.id) == [.thisMac, .machine("Playground"), .machine("Attic"), .machine("Cellar"), .machine("Loft")])
        #expect(ids(state.sidebarSections) == [[2, 5], [4], [1, 6], [3, 8], [7]])
        #expect(state.sidebarSections.flatMap(\.workspaces) == state.shownWorkspaces)
    }

    /// A machine with no workspace has its header all the same, so that one can be
    /// made on it there. This Mac has its header also with none.
    @Test func machineWithoutAWorkspaceHasAGroupAllTheSame() {
        let state = makeWindow(on: [], listed: [Self.playground, Self.attic])

        #expect(state.sidebarSections == [
            SidebarSection(id: .thisMac),
            SidebarSection(id: .machine("Playground")),
            SidebarSection(id: .machine("Attic")),
        ])
    }

    /// A machine that is switched off has no group, and its workspaces are in none.
    @Test func machineThatIsSwitchedOffHasNoGroup() {
        let state = makeWindow(on: [nil, "Build box", "Playground"], listed: [Self.playground, Self.buildBox])

        #expect(state.sidebarSections.map(\.id) == [.thisMac, .machine("Playground")])
        #expect(ids(state.sidebarSections) == [[1], [3]])
    }

    /// A machine the list does not have keeps its group, under the name the workspace
    /// was saved with, and says what is wrong. Nothing can be made under it.
    @Test func machineThatIsNotListedHasAGroupWithAWarning() {
        let state = makeWindow(on: [nil, "Cellar"], listed: [Self.playground])
        let cellar = state.sidebarSections[2]

        #expect(cellar.id == .machine("Cellar"))
        #expect(cellar.name == "Cellar")
        #expect(cellar.status == .notListed)
        #expect(cellar.warning == "Cellar is not in remotes.json. Its workspaces wait until it is.")
        #expect(!cellar.takesNewWorkspaces)
        #expect(!cellar.offersConnecting)
        #expect(state.sidebarSections.prefix(2).map(\.status) == [.ready, .ready])
        #expect(state.sidebarSections.prefix(2).map(\.warning) == [nil, nil])
        #expect(state.sidebarSections.prefix(2).map(\.takesNewWorkspaces) == [true, true])

        // There is nothing to connect to or to log in to on this Mac.
        #expect(state.sidebarSections.prefix(2).map(\.offersConnecting) == [false, true])
    }

    @Test func groupIsNamedAfterItsMachine() {
        #expect(SidebarSection(id: .thisMac).name == "This Mac")
        #expect(SidebarSection(id: .machine("Playground")).name == "Playground")
        #expect(SidebarSection.ID.thisMac.machine == nil)
        #expect(SidebarSection.ID.machine("Playground").machine == "Playground")
    }

    /// A machine may be named as this Mac is called: the two groups are still two.
    @Test func machineNamedAsThisMacIsCalledIsAGroupOfItsOwn() {
        let state = makeWindow(on: [nil, "This Mac"], listed: [.sample(name: "This Mac", destination: "mini")])

        #expect(state.sidebarSections.map(\.id) == [.thisMac, .machine("This Mac")])
        #expect(Set(state.sidebarSections.map(\.id)).count == 2)
        #expect(ids(state.sidebarSections) == [[1], [2]])
    }

    // MARK: The header

    @Test func newWorkspaceOnThisMacsHeaderMakesOneOnThisMac() {
        var state = makeWindow(on: [nil], listed: [Self.playground])

        workspacesReduce(state: &state, action: .machine(.thisMac, .newWorkspace))

        #expect(state.workspaces.map(\.machine) == [nil, nil])
        #expect(state.selection == 2)
    }

    @Test func newWorkspaceOnAMachinesHeaderMakesOneThere() {
        var state = makeWindow(on: [nil], listed: [Self.playground])

        let effects = workspacesReduce(state: &state, action: .machine(.machine("Playground"), .newWorkspace))

        #expect(effects == [.tabs(.startSession(tabID(2, 1), .relayed, on: .machine(Self.playground)))])
        #expect(state.workspaces.map(\.machine) == [nil, "Playground"])
        #expect(state.selection == 2)
    }

    /// The list changed since the header was drawn.
    @Test(arguments: ["Cellar", "Build box"])
    func newWorkspaceOnAMachineThatIsNotOfferedDoesNothing(name: String) {
        var state = makeWindow(on: [nil, "Cellar"], listed: [Self.buildBox])

        expect(.machine(.machine(name), .newWorkspace), on: &state)
    }

    // MARK: Collapsing a group

    @Test func groupIsCollapsed() {
        var state = makeWindow(on: [nil, "Playground"], listed: [Self.playground])

        expect(.machine(.machine("Playground"), .setExpanded(false)), on: &state) {
            $0.collapsedSections = [.machine("Playground")]
        }
    }

    @Test func collapsedGroupIsExpandedAgain() {
        var state = makeWindow(on: [nil, "Playground"], listed: [Self.playground])

        state.collapsedSections = [.thisMac, .machine("Playground")]

        expect(.machine(.machine("Playground"), .setExpanded(true)), on: &state) {
            $0.collapsedSections = [.thisMac]
        }
    }

    /// The selected workspace goes out of sight with its group, and stays selected.
    @Test func groupCollapsesAroundTheSelectedWorkspace() {
        var state = makeWindow(on: [nil, "Playground"], listed: [Self.playground])

        expect(.machine(.thisMac, .setExpanded(false)), on: &state) {
            $0.collapsedSections = [.thisMac]
        }

        #expect(state.selection == 1)
    }

    /// Its header has no "New Workspace", and can be collapsed all the same.
    @Test func groupOfAMachineThatIsNotListedIsCollapsedToo() {
        var state = makeWindow(on: [nil, "Cellar"], listed: [])

        expect(.machine(.machine("Cellar"), .setExpanded(false)), on: &state) {
            $0.collapsedSections = [.machine("Cellar")]
        }
    }

    /// The click on a header gives the keyboard to the sidebar, and nothing else would
    /// give it back: the terminal in front stays where it is.
    @Test(arguments: [SidebarSection.ID.thisMac, .machine("Playground")], [false, true])
    func collapsingOrExpandingAGroupGivesTheKeyboardToTheTerminalInFront(group: SidebarSection.ID, isExpanded: Bool) {
        var state = WorkspacesState(
            workspaces: [.sample(id: 1, tabs: [1, 2], selected: 2), .sample(id: 2, tabs: [1], selected: 1, machine: "Playground")],
            selection: 1,
            createdCount: 2
        )

        state.remotes.machines = [Self.playground]

        let effects = workspacesReduce(state: &state, action: .machine(group, .setExpanded(isExpanded)))

        #expect(effects == [.tabs(.focusTerminal(tabID(1, 2)))])
    }

    /// The selection never moves to where the person cannot see it: a click cannot
    /// reach a collapsed group, and the next workspace in the sidebar, a new one and
    /// the one that takes the place of a workspace that closed can be in one.
    @Test(arguments: [
        WorkspacesAction.selectWorkspace(2),
        .selectNextWorkspace,
        .selectPreviousWorkspace,
        .machine(.machine("Playground"), .newWorkspace),
        .closing(.runningProcessesChecked(target: .workspace(1), processNames: [])),
    ])
    func workspaceThatGetsSelectedInACollapsedGroupExpandsIt(action: WorkspacesAction) {
        var state = makeWindow(on: [nil, "Playground"], listed: [Self.playground])

        state.collapsedSections = [.machine("Playground")]

        workspacesReduce(state: &state, action: action)

        #expect(state.selectedWorkspace?.machine == "Playground")
        #expect(state.collapsedSections.isEmpty)
    }

    @Test func workspaceThatGetsSelectedLeavesTheOtherGroupsCollapsed() {
        var state = makeWindow(on: [nil, "Playground", nil], listed: [Self.playground])

        state.collapsedSections = [.machine("Playground")]

        expect(.selectWorkspace(3), on: &state) {
            $0.selection = 3
        }
    }

    // MARK: Moving a workspace

    /// A workspace moves among those of its machine, which keep the places they have
    /// among the others in the window.
    @Test func workspaceMovesAmongThoseOfItsMachine() {
        var state = makeWindow(on: [nil, "Playground", nil, "Playground", nil], listed: [Self.playground])

        workspacesReduce(state: &state, action: .moveWorkspaces([5], before: 1, in: .thisMac))

        #expect(state.workspaces.map(\.id) == [5, 2, 1, 4, 3])
        #expect(ids(state.sidebarSections) == [[5, 1, 3], [2, 4]])

        workspacesReduce(state: &state, action: .moveWorkspaces([2], before: nil, in: .machine("Playground")))

        #expect(state.workspaces.map(\.id) == [5, 4, 1, 2, 3])
        #expect(ids(state.sidebarSections) == [[5, 1, 3], [4, 2]])
    }

    /// A workspace keeps its machine: one that is dragged into another machine's
    /// group stays where it is.
    @Test(arguments: [
        ([2], nil as Int?, SidebarSection.ID.thisMac),
        ([2], 1, .thisMac),
        ([1], 4, .machine("Playground")),
        ([1], nil, .machine("Playground")),
        ([2], nil, .machine("Attic")),
    ])
    func workspaceDraggedIntoAnotherMachinesGroupStaysWhereItIs(ids: [Int], target: Int?, section: SidebarSection.ID) {
        var state = makeWindow(on: [nil, "Playground", nil, "Playground"], listed: [Self.playground, Self.attic])

        expect(.moveWorkspaces(ids, before: target, in: section), on: &state)
    }

    /// Of several that are dragged, those of the group move and the others stay.
    @Test func ofSeveralDraggedWorkspacesOnlyThoseOfTheGroupMove() {
        var state = makeWindow(on: [nil, "Playground", nil, "Playground", nil], listed: [Self.playground])

        workspacesReduce(state: &state, action: .moveWorkspaces([5, 4], before: 1, in: .thisMac))

        #expect(state.workspaces.map(\.id) == [5, 2, 1, 4, 3])
    }

    /// Nothing moves in front of a workspace that is not in the group.
    @Test func moveInFrontOfAWorkspaceOfAnotherGroupDoesNothing() {
        var state = makeWindow(on: [nil, "Playground", nil], listed: [Self.playground])

        expect(.moveWorkspaces([3], before: 2, in: .thisMac), on: &state)
    }

    /// In a plain sidebar every workspace is on this Mac, and moves as it always did.
    @Test func workspaceInAPlainSidebarMovesAsBefore() {
        var state = makeWindow(on: [nil, nil, nil], listed: [])

        workspacesReduce(state: &state, action: .moveWorkspaces([3], before: 1))

        #expect(state.workspaces.map(\.id) == [3, 1, 2])
    }

    // MARK: What is wrong with the list

    @Test func nothingIsToldWhileTheListIsFine() {
        #expect(makeWindow(on: [nil], listed: [Self.playground]).remotesNotice == nil)
    }

    @Test func fileThatCouldNotBeReadAndWhatWasLeftOutAreTold() {
        var state = makeWindow(on: [nil], listed: [Self.playground])

        state.remotes.problems = [.duplicateName("Playground"), .badDestination(machine: "Attic", .startsWithDash)]

        #expect(state.remotesNotice == RemotesNotice(ignored: [
            "a second machine named \"Playground\"",
            "the machine \"Attic\", whose destination starts with \"-\" and would be an option to ssh",
        ]))

        state.remotes.failure = "remotes.json could not be read: not JSON"

        #expect(state.remotesNotice?.failure == "remotes.json could not be read: not JSON")
        #expect(state.remotesNotice?.ignored.count == 2)

        state.remotes.problems = []

        #expect(state.remotesNotice == RemotesNotice(failure: "remotes.json could not be read: not JSON"))
    }

    // MARK: In place of the terminal

    private func makeWindowWithARemoteTab(_ phase: TabRelayPhase, listed: [RemoteMachine]) -> WorkspacesState {
        var state = makeWindow(on: ["Playground"], listed: listed)

        state.workspaces[0] = .sample(id: 1, tabs: [1, 2], selected: 2, machine: "Playground")
        state.workspaces[0].tabs[1].relay = TabRelay(phase: phase)

        return state
    }

    @Test func tabThatIsFindingItsSessionOnAMachineSaysWhichItConnectsTo() {
        let state = makeWindowWithARemoteTab(.rejoining, listed: [Self.playground])

        #expect(state.selectedWorkspaceNote == .connecting(machine: "Playground"))
        #expect(state.selectedWorkspaceNote?.text == "Connecting to Playground…")
    }

    @Test(arguments: [TabRelayPhase.attached, .detached, .lost(.connectionLost)])
    func tabOnAMachineThatHasItsSessionOrSaysItLostItShowsNoNote(phase: TabRelayPhase) {
        #expect(makeWindowWithARemoteTab(phase, listed: [Self.playground]).selectedWorkspaceNote == nil)
    }

    @Test(arguments: [TabRelayPhase.rejoining, .attached])
    func workspaceWhoseMachineIsNotListedSaysSoWhateverItsTabsAre(phase: TabRelayPhase) {
        let state = makeWindowWithARemoteTab(phase, listed: [Self.attic])

        #expect(state.selectedWorkspaceNote == .waiting(machine: "Playground", .notListed))
        #expect(state.selectedWorkspaceNote?.text == "Playground is not in remotes.json. Its sessions may still run there.")
    }

    /// A tab on this Mac that comes back from the last launch shows its background
    /// until it is painted, as before.
    @Test func tabOnThisMacShowsNoNote() {
        var state = makeWindow(on: [nil], listed: [Self.playground])

        state.workspaces[0] = .sample(id: 1, tabs: [1], selected: 1)
        state.workspaces[0].tabs[0].relay = TabRelay(phase: .rejoining)

        #expect(state.selectedWorkspaceNote == nil)
        #expect(WorkspacesState().selectedWorkspaceNote == nil)
    }
}
