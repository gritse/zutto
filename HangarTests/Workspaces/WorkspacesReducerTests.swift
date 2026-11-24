//
//  WorkspacesReducerTests.swift
//  HangarTests
//

import Testing
@testable import Hangar

struct WorkspacesReducerTests {
    /// A state holding workspaces with the given ids, as if they had been created in that
    /// order. They have no tabs, unless a test adds some.
    private func makeState(ids: [Int], selection: Int?) -> WorkspacesState {
        WorkspacesState(
            workspaces: ids.map { Workspace(id: $0, title: "Workspace \($0)") },
            selection: selection,
            createdCount: ids.max() ?? 0
        )
    }

    private func tabID(_ workspace: Int, _ number: Int) -> WorkspaceTab.ID {
        WorkspaceTab.ID(workspace: workspace, number: number)
    }

    // MARK: windowAppeared

    @Test func windowAppearingOpensTheFirstWorkspace() {
        var state = WorkspacesState()

        let effects = workspacesReduce(state: &state, action: .windowAppeared)

        #expect(state.workspaces.map(\.id) == [1])
        #expect(state.selection == 1)
        #expect(effects == [.tabs(.startSession(tabID(1, 1)))])
    }

    @Test func windowAppearingAgainChangesNothing() {
        var state = makeState(ids: [1, 2], selection: 2)
        let before = state

        let effects = workspacesReduce(state: &state, action: .windowAppeared)

        #expect(state == before)
        #expect(effects.isEmpty)
    }

    // MARK: windowClosed

    @Test func windowClosingEndsEverySession() {
        var state = makeState(ids: [1, 2], selection: 1)

        workspacesReduce(state: &state, action: .tabs(.addTab, in: 1))
        workspacesReduce(state: &state, action: .tabs(.addTab, in: 1))
        workspacesReduce(state: &state, action: .tabs(.addTab, in: 2))

        let effects = workspacesReduce(state: &state, action: .windowClosed)

        #expect(effects == [
            .tabs(.endSession(tabID(1, 1))),
            .tabs(.endSession(tabID(1, 2))),
            .tabs(.endSession(tabID(2, 1))),
        ])
    }

    // MARK: appearanceChanged, configLoaded

    @Test func appearanceChangeAsksForTheSettingsOfThatAppearance() {
        var state = WorkspacesState()

        let effects = workspacesReduce(state: &state, action: .appearanceChanged(isDark: true))

        #expect(effects == [.loadConfig(isDark: true)])
    }

    @Test func loadedConfigIsStoredAndAppliedToTheTerminals() {
        var state = WorkspacesState()
        let config = Config(values: ["font-size": ["18"]])

        let effects = workspacesReduce(state: &state, action: .configLoaded(config))

        #expect(state.config == config)
        #expect(effects == [.applyConfig(config)])
    }

    // MARK: addWorkspace

    @Test func addingWorkspaceAppendsItWithTheNextNumber() {
        var state = makeState(ids: [1, 2], selection: 1)

        workspacesReduce(state: &state, action: .addWorkspace)

        #expect(state.workspaces.map(\.id) == [1, 2, 3])
        #expect(state.workspaces.last?.title == "Workspace 3")
    }

    @Test func addingWorkspaceSelectsIt() {
        var state = makeState(ids: [1, 2], selection: 1)

        workspacesReduce(state: &state, action: .addWorkspace)

        #expect(state.selection == 3)
    }

    @Test func addingWorkspaceNeverReusesTheIdOfAClosedOne() {
        var state = makeState(ids: [1, 2, 3], selection: 1)

        workspacesReduce(state: &state, action: .closeWorkspace(3))
        workspacesReduce(state: &state, action: .addWorkspace)

        #expect(state.workspaces.map(\.id) == [1, 2, 4])
    }

    @Test func addingWorkspaceGivesItOneSelectedTabAndStartsItsSession() {
        var state = makeState(ids: [1], selection: 1)

        let effects = workspacesReduce(state: &state, action: .addWorkspace)

        #expect(state.workspaces[1].tabs.map(\.id) == [tabID(2, 1)])
        #expect(state.workspaces[1].selectedTab == tabID(2, 1))
        #expect(effects == [.tabs(.startSession(tabID(2, 1)))])
    }

    // MARK: closeWorkspace

    @Test func closingSelectedWorkspaceSelectsTheOneThatTakesItsPlace() {
        var state = makeState(ids: [1, 2, 3], selection: 2)

        workspacesReduce(state: &state, action: .closeWorkspace(2))

        #expect(state.workspaces.map(\.id) == [1, 3])
        #expect(state.selection == 3)
    }

    @Test func closingSelectedLastWorkspaceSelectsTheNewLast() {
        var state = makeState(ids: [1, 2, 3], selection: 3)

        workspacesReduce(state: &state, action: .closeWorkspace(3))

        #expect(state.selection == 2)
    }

    @Test func closingUnselectedWorkspaceKeepsTheSelection() {
        var state = makeState(ids: [1, 2, 3], selection: 3)

        workspacesReduce(state: &state, action: .closeWorkspace(1))

        #expect(state.workspaces.map(\.id) == [2, 3])
        #expect(state.selection == 3)
    }

    @Test func closingTheOnlyWorkspaceClearsTheSelection() {
        var state = makeState(ids: [1], selection: 1)

        workspacesReduce(state: &state, action: .closeWorkspace(1))

        #expect(state.workspaces.isEmpty)
        #expect(state.selection == nil)
    }

    @Test func closingWorkspaceEndsTheSessionsOfItsTabsOnly() {
        var state = makeState(ids: [1, 2], selection: 1)

        workspacesReduce(state: &state, action: .tabs(.addTab, in: 1))
        workspacesReduce(state: &state, action: .tabs(.addTab, in: 2))
        workspacesReduce(state: &state, action: .tabs(.addTab, in: 2))

        let effects = workspacesReduce(state: &state, action: .closeWorkspace(2))

        #expect(effects == [.tabs(.endSession(tabID(2, 1))), .tabs(.endSession(tabID(2, 2)))])
    }

    @Test func closingUnknownWorkspaceChangesNothing() {
        var state = makeState(ids: [1, 2], selection: 1)
        let before = state

        let effects = workspacesReduce(state: &state, action: .closeWorkspace(99))

        #expect(state == before)
        #expect(effects.isEmpty)
    }

    // MARK: selectWorkspace

    @Test func selectingWorkspaceUpdatesTheSelection() {
        var state = makeState(ids: [1, 2], selection: 1)

        workspacesReduce(state: &state, action: .selectWorkspace(2))

        #expect(state.selection == 2)
        #expect(state.selectedWorkspace?.id == 2)
    }

    // MARK: moveWorkspaces

    @Test func movingWorkspaceBeforeAnotherPutsItInFront() {
        var state = makeState(ids: [1, 2, 3], selection: 1)

        workspacesReduce(state: &state, action: .moveWorkspaces([3], before: 1))

        #expect(state.workspaces.map(\.id) == [3, 1, 2])
    }

    @Test func movingWorkspaceWithoutTargetPutsItAtTheEnd() {
        var state = makeState(ids: [1, 2, 3], selection: 1)

        workspacesReduce(state: &state, action: .moveWorkspaces([1], before: nil))

        #expect(state.workspaces.map(\.id) == [2, 3, 1])
    }

    @Test func movingSeveralWorkspacesKeepsTheirRelativeOrder() {
        var state = makeState(ids: [1, 2, 3, 4], selection: 1)

        workspacesReduce(state: &state, action: .moveWorkspaces([4, 2], before: 1))

        #expect(state.workspaces.map(\.id) == [2, 4, 1, 3])
    }

    @Test func movingWorkspaceKeepsTheSelection() {
        var state = makeState(ids: [1, 2, 3], selection: 2)

        workspacesReduce(state: &state, action: .moveWorkspaces([2], before: nil))

        #expect(state.selection == 2)
    }

    @Test func movingUnknownWorkspaceChangesNothing() {
        var state = makeState(ids: [1, 2], selection: 1)
        let before = state

        workspacesReduce(state: &state, action: .moveWorkspaces([99], before: 1))

        #expect(state == before)
    }

    // MARK: tabs

    @Test func tabActionChangesOnlyTheNamedWorkspace() {
        var state = makeState(ids: [1, 2], selection: 1)

        let effects = workspacesReduce(state: &state, action: .tabs(.addTab, in: 2))

        #expect(state.workspaces[0].tabs.isEmpty)
        #expect(state.workspaces[1].tabs.count == 1)
        #expect(effects == [.tabs(.startSession(tabID(2, 1)))])
    }

    @Test func tabActionForUnknownWorkspaceChangesNothing() {
        var state = makeState(ids: [1, 2], selection: 1)
        let before = state

        let effects = workspacesReduce(state: &state, action: .tabs(.addTab, in: 99))

        #expect(state == before)
        #expect(effects.isEmpty)
    }

    // MARK: newTab

    @Test func newTabAddsATabToTheSelectedWorkspace() {
        var state = makeState(ids: [1, 2], selection: 2)

        let effects = workspacesReduce(state: &state, action: .newTab)

        #expect(state.workspaces[0].tabs.isEmpty)
        #expect(state.workspaces[1].tabs.count == 1)
        #expect(effects == [.tabs(.startSession(tabID(2, 1)))])
    }

    @Test func newTabWithoutSelectedWorkspaceAddsAWorkspace() {
        var state = makeState(ids: [1], selection: nil)

        workspacesReduce(state: &state, action: .newTab)

        #expect(state.workspaces.map(\.id) == [1, 2])
        #expect(state.selection == 2)
        #expect(state.workspaces[1].tabs.count == 1)
    }

    // MARK: closeTabOrWindow

    @Test func closeTabOrWindowClosesTheSelectedTab() {
        var state = makeState(ids: [1], selection: 1)

        workspacesReduce(state: &state, action: .tabs(.addTab, in: 1))
        workspacesReduce(state: &state, action: .tabs(.addTab, in: 1))

        let effects = workspacesReduce(state: &state, action: .closeTabOrWindow)

        #expect(state.workspaces[0].tabs.map(\.id) == [tabID(1, 1)])
        #expect(effects == [.tabs(.endSession(tabID(1, 2)))])
    }

    @Test func closeTabOrWindowClosesTheWindowWhenTheWorkspaceHasNoTabs() {
        var state = makeState(ids: [1], selection: 1)
        let before = state

        let effects = workspacesReduce(state: &state, action: .closeTabOrWindow)

        #expect(effects == [.closeWindow])
        #expect(state == before)
    }

    @Test func closeTabOrWindowClosesTheWindowWhenNoWorkspaceIsSelected() {
        var state = makeState(ids: [1], selection: nil)

        let effects = workspacesReduce(state: &state, action: .closeTabOrWindow)

        #expect(effects == [.closeWindow])
    }
}
