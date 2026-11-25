//
//  WorkspacesLayoutTests.swift
//  HangarTests
//

import Testing
@testable import Hangar

/// How the workspaces reducer brings a saved layout back, and when it asks to save one.
struct WorkspacesLayoutTests {
    private func tabID(_ workspace: Int, _ number: Int) -> WorkspaceTab.ID {
        WorkspaceTab.ID(workspace: workspace, number: number)
    }

    /// Two workspaces, as a person might have left them: the second one selected, with
    /// its first tab selected, and with numbers missing where something was closed.
    private func makeLayout() -> SavedLayout {
        SavedLayout(
            workspaces: [
                SavedWorkspace(
                    id: 2,
                    name: "Build server",
                    tabs: [SavedTab(number: 3)],
                    selectedTab: 3,
                    createdTabCount: 3
                ),
                SavedWorkspace(
                    id: 5,
                    tabs: [SavedTab(number: 4, name: "Deploy"), SavedTab(number: 1)],
                    selectedTab: 4,
                    createdTabCount: 6
                ),
            ],
            selection: 5,
            createdCount: 7
        )
    }

    /// The state after `makeLayout()` was brought back.
    private func makeRestoredState() -> WorkspacesState {
        var state = WorkspacesState()

        workspacesReduce(state: &state, action: .layoutLoaded(makeLayout()))

        return state
    }

    // MARK: Restoring

    @Test func nothingSavedOpensTheFirstWorkspace() {
        var state = WorkspacesState()

        let effects = workspacesReduce(state: &state, action: .layoutLoaded(nil))

        #expect(state.workspaces.map(\.id) == [1])
        #expect(state.selection == 1)
        #expect(state.layoutPhase == .loaded)
        #expect(effects == [.tabs(.startSession(tabID(1, 1)))])
    }

    @Test func savedWorkspacesComeBackInOrderWithTheirNames() {
        var state = WorkspacesState()

        workspacesReduce(state: &state, action: .layoutLoaded(makeLayout()))

        #expect(state.workspaces.map(\.id) == [2, 5])
        #expect(state.workspaces.map(\.name) == ["Build server", nil])
        #expect(state.workspaces.map(\.displayName) == ["Build server", "Workspace 5"])
    }

    @Test func savedTabsComeBackInOrderWithTheirNames() {
        var state = WorkspacesState()

        workspacesReduce(state: &state, action: .layoutLoaded(makeLayout()))

        #expect(state.workspaces[1].tabs.map(\.id) == [tabID(5, 4), tabID(5, 1)])
        #expect(state.workspaces[1].tabs.map(\.name) == ["Deploy", nil])
    }

    @Test func savedSelectionsComeBack() {
        var state = WorkspacesState()

        workspacesReduce(state: &state, action: .layoutLoaded(makeLayout()))

        #expect(state.selection == 5)
        #expect(state.workspaces.map(\.selectedTab) == [tabID(2, 3), tabID(5, 4)])
    }

    @Test func everyRestoredTabGetsAFreshShell() {
        var state = WorkspacesState()

        let effects = workspacesReduce(state: &state, action: .layoutLoaded(makeLayout()))

        #expect(effects == [
            .tabs(.startSession(tabID(2, 3))),
            .tabs(.startSession(tabID(5, 4))),
            .tabs(.startSession(tabID(5, 1))),
        ])
    }

    @Test func savedCountersComeBack() {
        var state = WorkspacesState()

        workspacesReduce(state: &state, action: .layoutLoaded(makeLayout()))

        #expect(state.createdCount == 7)
        #expect(state.workspaces.map(\.createdTabCount) == [3, 6])
    }

    @Test func newWorkspaceAfterRestoringNeverReusesANumber() {
        var state = makeRestoredState()

        workspacesReduce(state: &state, action: .addWorkspace)

        #expect(state.workspaces.map(\.id) == [2, 5, 8])
    }

    @Test func newTabAfterRestoringNeverReusesANumber() {
        var state = makeRestoredState()

        workspacesReduce(state: &state, action: .tabs(.addTab, in: 5))

        #expect(state.workspaces[1].tabs.map(\.id.number) == [4, 1, 7])
    }

    @Test func counterBehindAnIdInUseIsRaisedToIt() {
        var layout = makeLayout()
        var state = WorkspacesState()

        layout.createdCount = 1
        layout.workspaces[1].createdTabCount = 0

        workspacesReduce(state: &state, action: .layoutLoaded(layout))

        #expect(state.createdCount == 5)
        #expect(state.workspaces[1].createdTabCount == 4)
    }

    @Test func selectionThatPointsAtNothingMovesToTheFirst() {
        var layout = makeLayout()
        var state = WorkspacesState()

        layout.selection = 99
        layout.workspaces[1].selectedTab = nil

        workspacesReduce(state: &state, action: .layoutLoaded(layout))

        #expect(state.selection == 2)
        #expect(state.workspaces[1].selectedTab == tabID(5, 4))
    }

    @Test func savedLayoutWithoutWorkspacesOpensOneWithTheNextNumber() {
        var state = WorkspacesState()

        workspacesReduce(state: &state, action: .layoutLoaded(SavedLayout(createdCount: 3)))

        #expect(state.workspaces.map(\.id) == [4])
        #expect(state.selection == 4)
    }

    @Test func layoutIsBroughtBackOnlyOnce() {
        var state = makeRestoredState()
        let before = state

        let effects = workspacesReduce(state: &state, action: .layoutLoaded(nil))

        #expect(state == before)
        #expect(effects.isEmpty)
    }

    @Test func failedLoadOpensTheFirstWorkspaceAndRecordsTheFailure() {
        var state = WorkspacesState()

        let effects = workspacesReduce(state: &state, action: .layoutLoadFailed(message: "damaged"))

        #expect(state.workspaces.map(\.id) == [1])
        #expect(state.layoutPhase == .failed(message: "damaged"))
        #expect(effects == [.tabs(.startSession(tabID(1, 1)))])
    }

    @Test func restoringTheLayoutOfAStateGivesTheSameLayout() {
        var state = WorkspacesState()

        workspacesReduce(state: &state, action: .layoutLoaded(makeLayout()))

        #expect(state.layout == makeLayout())
    }

    // MARK: Saving

    @Test(arguments: [
        WorkspacesAction.addWorkspace,
        .closeWorkspace(2),
        .selectWorkspace(2),
        .moveWorkspaces([5], before: 2),
        .renameWorkspace(5, "Notes"),
        .newTab,
        .tabs(.addTab, in: 2),
        .tabs(.closeTab(WorkspaceTab.ID(workspace: 5, number: 1)), in: 5),
        .tabs(.selectTab(WorkspaceTab.ID(workspace: 5, number: 1)), in: 5),
        .tabs(
            .moveTabs([WorkspaceTab.ID(workspace: 5, number: 1)], before: WorkspaceTab.ID(workspace: 5, number: 4)),
            in: 5
        ),
        .tabs(.renameTab(WorkspaceTab.ID(workspace: 5, number: 1), "Logs"), in: 5),
    ])
    func changeToTheLayoutIsSaved(action: WorkspacesAction) {
        var state = makeRestoredState()
        let before = state.layout

        let effects = workspacesReduce(state: &state, action: action)

        #expect(state.layout != before)
        #expect(effects.last == .saveLayout(state.layout))
    }

    @Test(arguments: [
        WorkspacesAction.tabs(.titleChanged(WorkspaceTab.ID(workspace: 5, number: 1), "vim"), in: 5),
        .selectWorkspace(5),
        .configLoaded(Config()),
        .focusTerminal,
        .requestCloseWorkspace(2),
        .runningProcessesChecked(target: .workspace(2), processNames: ["claude"]),
    ])
    func whatLeavesTheLayoutAloneIsNotSaved(action: WorkspacesAction) {
        var state = makeRestoredState()
        let before = state.layout

        let effects = workspacesReduce(state: &state, action: action)

        #expect(state.layout == before)
        #expect(!effects.contains(.saveLayout(before)))
    }

    @Test func changeIsSavedOnceEvenWhenItTakesSeveralSteps() {
        var state = makeRestoredState()

        // Adding a workspace also adds its first tab.
        let effects = workspacesReduce(state: &state, action: .addWorkspace)

        #expect(effects == [.tabs(.startSession(tabID(8, 1))), .saveLayout(state.layout)])
    }

    @Test func nothingIsSavedBeforeTheLayoutIsBroughtBack() {
        var state = WorkspacesState()

        let effects = workspacesReduce(state: &state, action: .addWorkspace)

        #expect(effects == [.tabs(.startSession(tabID(1, 1)))])
    }

    @Test func bringingTheLayoutBackDoesNotSaveIt() {
        var state = WorkspacesState()

        let effects = workspacesReduce(state: &state, action: .layoutLoaded(makeLayout()))

        #expect(!effects.contains(.saveLayout(state.layout)))
    }

    @Test func quittingStopsTheSaving() {
        var state = makeRestoredState()

        let effects = workspacesReduce(state: &state, action: .appWillQuit)

        #expect(state.layoutPhase == .closed)
        #expect(effects.isEmpty)
    }

    @Test func tabClosingWhileTheAppQuitsIsNotSaved() {
        var state = makeRestoredState()

        state.layoutPhase = .closed

        let effects = workspacesReduce(state: &state, action: .tabs(.closeTab(tabID(5, 1)), in: 5))

        #expect(effects == [.tabs(.endSession(tabID(5, 1)))])
    }

    @Test func failedSaveIsRecorded() {
        var state = makeRestoredState()

        let effects = workspacesReduce(state: &state, action: .layoutSaveFailed(message: "disk full"))

        #expect(state.layoutPhase == .failed(message: "disk full"))
        #expect(effects.isEmpty)
    }

    @Test func changesAreStillSavedAfterAFailure() {
        var state = makeRestoredState()

        state.layoutPhase = .failed(message: "disk full")

        let effects = workspacesReduce(state: &state, action: .renameWorkspace(5, "Notes"))

        #expect(effects == [.saveLayout(state.layout)])
    }

    @Test func failedSaveWhileTheAppQuitsChangesNothing() {
        var state = makeRestoredState()

        state.layoutPhase = .closed

        workspacesReduce(state: &state, action: .layoutSaveFailed(message: "disk full"))

        #expect(state.layoutPhase == .closed)
    }
}
