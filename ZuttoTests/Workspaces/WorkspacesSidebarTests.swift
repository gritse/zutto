//
//  WorkspacesSidebarTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto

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

        // Each machine's agent answered.
        for machine in listed {
            state.catalog.machines[.machine(machine.id)] = MachineCatalog(phase: .ready)
        }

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

    // MARK: The groups

    /// This Mac first, then the machines in the order the list has them. Within a
    /// group the workspaces keep the window's order.
    @Test func groupsAreThisMacThenTheMachinesAsListed() {
        let state = makeWindow(
            on: ["Attic", nil, "Playground", nil, "Attic"],
            listed: [Self.playground, Self.buildBox, Self.attic]
        )

        #expect(state.sidebarSections.map(\.id) == [.thisMac, .machine("Playground"), .machine("Attic")])
        #expect(ids(state.sidebarSections) == [[2, 4], [3], [1, 5]])
        #expect(state.sidebarSections.flatMap(\.workspaces) == state.shownWorkspaces)
    }

    /// A machine with no workspace has its header all the same, so that one can be
    /// made on it there. This Mac has its header also with none.
    @Test func machineWithoutAWorkspaceHasAGroupAllTheSame() {
        let state = makeWindow(on: [], listed: [Self.playground, Self.attic])

        #expect(state.sidebarSections == [
            SidebarSection(id: .thisMac),
            SidebarSection(id: .machine("Playground"), takesNewFolders: true, takesDroppedWorkspaces: true),
            SidebarSection(id: .machine("Attic"), takesNewFolders: true, takesDroppedWorkspaces: true),
        ])
    }

    /// A machine that is switched off has no group, and its workspaces are in none.
    @Test func machineThatIsSwitchedOffHasNoGroup() {
        let state = makeWindow(on: [nil, "Build box", "Playground"], listed: [Self.playground, Self.buildBox])

        #expect(state.sidebarSections.map(\.id) == [.thisMac, .machine("Playground")])
        #expect(ids(state.sidebarSections) == [[1], [3]])
    }

    /// A machine whose agent answered warns of nothing, and takes new workspaces.
    @Test func groupOfAMachineThatAnswersWarnsOfNothing() {
        let state = makeWindow(on: [nil], listed: [Self.playground])

        #expect(state.sidebarSections.map(\.status) == [.ready, .ready])
        #expect(state.sidebarSections.map(\.warning) == [nil, nil])
        #expect(state.sidebarSections.map(\.takesNewWorkspaces) == [true, true])

        // There is nothing to connect to or to log in to on this Mac.
        #expect(state.sidebarSections.map(\.offersConnecting) == [false, true])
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

        expect(.moveWorkspaces(ids, before: target, in: SidebarRowsID(section: section)), on: &state)
    }

    /// Of several that are dragged, those of the group move and the others stay.
    @Test func ofSeveralDraggedWorkspacesOnlyThoseOfTheGroupMove() {
        var state = makeWindow(on: [nil, "Playground", nil, "Playground", nil], listed: [Self.playground])

        workspacesReduce(state: &state, action: .moveWorkspaces([5, 4], before: 1, in: SidebarRowsID(section: .thisMac)))

        #expect(state.workspaces.map(\.id) == [5, 2, 1, 4, 3])
    }

    /// Nothing moves in front of a workspace that is not in the group.
    @Test func moveInFrontOfAWorkspaceOfAnotherGroupDoesNothing() {
        var state = makeWindow(on: [nil, "Playground", nil], listed: [Self.playground])

        expect(.moveWorkspaces([3], before: 2, in: SidebarRowsID(section: .thisMac)), on: &state)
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

        #expect(state.workspaceNote(for: tabID(1, 2)) == .connecting(machine: "Playground"))
        #expect(state.workspaceNote(for: tabID(1, 2))?.text == "Connecting to Playground…")
        #expect(state.shownPanes?.panes.map(\.content) == [.note(.connecting(machine: "Playground"))])
    }

    @Test(arguments: [TabRelayPhase.attached, .detached, .lost(.connectionLost)])
    func tabOnAMachineThatHasItsSessionOrSaysItLostItShowsNoNote(phase: TabRelayPhase) {
        #expect(makeWindowWithARemoteTab(phase, listed: [Self.playground]).workspaceNote(for: tabID(1, 2)) == nil)
    }

    /// A tab on this Mac that comes back from the last launch shows its background
    /// until it is painted, as before.
    @Test func tabOnThisMacShowsNoNote() {
        var state = makeWindow(on: [nil], listed: [Self.playground])

        state.workspaces[0] = .sample(id: 1, tabs: [1], selected: 1)
        state.workspaces[0].tabs[0].relay = TabRelay(phase: .rejoining)

        #expect(state.workspaceNote(for: tabID(1, 1)) == nil)
        #expect(WorkspacesState().areaNote == nil)
    }
}
