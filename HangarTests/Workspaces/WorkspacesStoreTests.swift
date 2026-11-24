//
//  WorkspacesStoreTests.swift
//  HangarTests
//

import Testing
@testable import Hangar

/// The store carries out the effects the reducer returns. These tests run it against
/// fakes, so no shell is started and no file is read.
@MainActor
struct WorkspacesStoreTests {
    private let sessions = FakeTerminalSessions()
    private let config = Config(values: ["font-size": ["18"]])
    private let store: WorkspacesStore

    init() {
        store = WorkspacesStore(sessions: sessions, configLoader: FixedConfigLoader(config: config))
    }

    private func tabID(_ workspace: Int, _ number: Int) -> WorkspaceTab.ID {
        WorkspaceTab.ID(workspace: workspace, number: number)
    }

    @Test func creatingStoreStartsNothing() {
        #expect(store.state.workspaces.isEmpty)
        #expect(sessions.running.isEmpty)
    }

    @Test func windowAppearingStartsTheSessionOfTheFirstTab() {
        store.send(.windowAppeared)

        #expect(sessions.running == [tabID(1, 1)])
    }

    @Test func addingTabStartsItsSession() {
        store.send(.windowAppeared)
        store.send(.newTab)

        #expect(sessions.running == [tabID(1, 1), tabID(1, 2)])
    }

    @Test func closingTabEndsItsSession() {
        store.send(.windowAppeared)
        store.send(.newTab)
        store.send(.tabs(.closeTab(tabID(1, 1)), in: 1))

        #expect(sessions.running == [tabID(1, 2)])
    }

    @Test func closingWorkspaceEndsTheSessionsOfItsTabs() {
        store.send(.windowAppeared)
        store.send(.addWorkspace)
        store.send(.closeWorkspace(1))

        #expect(sessions.running == [tabID(2, 1)])
    }

    @Test func windowClosingEndsEverySession() {
        store.send(.windowAppeared)
        store.send(.newTab)
        store.send(.addWorkspace)
        store.send(.windowClosed)

        #expect(sessions.running.isEmpty)
    }

    @Test func shellExitingClosesItsTab() {
        store.send(.windowAppeared)
        store.send(.newTab)

        // What the terminal reports when its shell exits.
        sessions.onAction(.tabs(.closeTab(tabID(1, 1)), in: 1))

        #expect(store.state.workspaces[0].tabs.map(\.id) == [tabID(1, 2)])
        #expect(sessions.running == [tabID(1, 2)])
    }

    @Test func terminalTitleBecomesTheTabTitle() {
        store.send(.windowAppeared)

        sessions.onAction(.tabs(.titleChanged(tabID(1, 1), "vim"), in: 1))

        #expect(store.state.workspaces[0].tabs[0].title == "vim")
    }

    @Test func appearanceChangeLoadsTheConfigAndAppliesItToTheTerminals() {
        store.send(.appearanceChanged(isDark: true))

        #expect(store.state.config == config)
        #expect(sessions.appliedConfigs == [config])
    }

    @Test func closeTabOrWindowWithoutTabsClosesTheWindow() {
        var closed = false

        store.closeWindow = { closed = true }
        store.send(.closeTabOrWindow)

        #expect(closed)
    }

    // MARK: Asking before closing

    @Test func askingToCloseAnIdleTabClosesIt() {
        store.send(.windowAppeared)
        store.send(.newTab)

        store.send(.tabs(.requestCloseTab(tabID(1, 2)), in: 1))

        #expect(store.state.workspaces[0].tabs.map(\.id) == [tabID(1, 1)])
        #expect(sessions.running == [tabID(1, 1)])
        #expect(!store.isConfirmingClose)
    }

    @Test func askingToCloseABusyTabAsksFirst() {
        store.send(.windowAppeared)
        sessions.runningProcesses[tabID(1, 1)] = "claude"

        store.send(.tabs(.requestCloseTab(tabID(1, 1)), in: 1))

        #expect(store.state.workspaces[0].tabs.count == 1)
        #expect(sessions.running == [tabID(1, 1)])
        #expect(store.state.closeConfirmation == CloseConfirmation(target: .tab(tabID(1, 1)), processNames: ["claude"]))
    }

    @Test func commandWOnABusyTabAsksFirst() {
        store.send(.windowAppeared)
        sessions.runningProcesses[tabID(1, 1)] = "claude"

        store.send(.closeTabOrWindow)

        #expect(store.state.workspaces[0].tabs.count == 1)
        #expect(store.isConfirmingClose)
    }

    @Test func askingToCloseAnIdleWorkspaceClosesIt() {
        store.send(.windowAppeared)
        store.send(.addWorkspace)

        store.send(.requestCloseWorkspace(1))

        #expect(store.state.workspaces.map(\.id) == [2])
        #expect(sessions.running == [tabID(2, 1)])
    }

    @Test func askingToCloseABusyWorkspaceNamesOnlyItsOwnProcesses() {
        store.send(.windowAppeared)
        store.send(.newTab)
        store.send(.addWorkspace)
        sessions.runningProcesses[tabID(1, 2)] = "claude"
        sessions.runningProcesses[tabID(2, 1)] = "vim"

        store.send(.requestCloseWorkspace(1))

        #expect(store.state.workspaces.count == 2)
        #expect(store.state.closeConfirmation == CloseConfirmation(target: .workspace(1), processNames: ["claude"]))
    }

    @Test func askingToCloseAnIdleWindowClosesIt() {
        var closed = false

        store.closeWindow = { closed = true }
        store.send(.windowAppeared)

        store.send(.requestCloseWindow)

        #expect(closed)
    }

    @Test func askingToCloseABusyWindowNamesEveryProcessAndStaysOpen() {
        var closed = false

        store.closeWindow = { closed = true }
        store.send(.windowAppeared)
        store.send(.addWorkspace)
        sessions.runningProcesses[tabID(1, 1)] = "claude"
        sessions.runningProcesses[tabID(2, 1)] = "vim"

        store.send(.requestCloseWindow)

        #expect(!closed)
        #expect(store.state.closeConfirmation == CloseConfirmation(target: .window, processNames: ["claude", "vim"]))
    }

    @Test func confirmingClosesTheBusyWindow() {
        var closed = false

        store.closeWindow = { closed = true }
        store.send(.windowAppeared)
        sessions.runningProcesses[tabID(1, 1)] = "claude"
        store.send(.requestCloseWindow)

        store.send(.confirmClose)

        #expect(closed)
        #expect(!store.isConfirmingClose)
    }

    @Test func confirmingClosesTheBusyTabAndEndsItsSession() {
        store.send(.windowAppeared)
        sessions.runningProcesses[tabID(1, 1)] = "claude"
        store.send(.tabs(.requestCloseTab(tabID(1, 1)), in: 1))

        store.send(.confirmClose)

        #expect(store.state.workspaces[0].tabs.isEmpty)
        #expect(sessions.running.isEmpty)
        #expect(!store.isConfirmingClose)
    }

    @Test func dismissingTheQuestionKeepsEverything() {
        store.send(.windowAppeared)
        sessions.runningProcesses[tabID(1, 1)] = "claude"
        store.send(.tabs(.requestCloseTab(tabID(1, 1)), in: 1))

        // What the alert does when it is dismissed.
        store.isConfirmingClose = false

        #expect(store.state.workspaces[0].tabs.count == 1)
        #expect(sessions.running == [tabID(1, 1)])
        #expect(store.state.closeConfirmation == nil)
    }

    // MARK: What the app asks before quitting

    @Test func runningProcessNamesCoverEveryTabInTheWindow() {
        store.send(.windowAppeared)
        store.send(.newTab)
        store.send(.addWorkspace)
        sessions.runningProcesses[tabID(1, 2)] = "claude"
        sessions.runningProcesses[tabID(2, 1)] = "vim"

        #expect(store.runningProcessNames == ["claude", "vim"])
    }

    @Test func openWindowsCollectProcessNamesFromEveryWindow() {
        let otherSessions = FakeTerminalSessions()
        let other = WorkspacesStore(sessions: otherSessions, configLoader: FixedConfigLoader())
        let openWindows = OpenWindows()

        store.send(.windowAppeared)
        other.send(.windowAppeared)
        sessions.runningProcesses[tabID(1, 1)] = "claude"
        otherSessions.runningProcesses[tabID(1, 1)] = "vim"

        openWindows.add(store)
        openWindows.add(other)

        #expect(openWindows.runningProcessNames == ["claude", "vim"])

        openWindows.remove(store)

        #expect(openWindows.runningProcessNames == ["vim"])
    }

    // MARK: Renaming

    @Test func renamingGoesIntoTheState() {
        store.send(.windowAppeared)

        store.send(.renameWorkspace(1, "Build server"))
        store.send(.tabs(.renameTab(tabID(1, 1), "Deploy"), in: 1))

        #expect(store.state.workspaces[0].displayName == "Build server")
        #expect(store.state.workspaces[0].tabs[0].label == "Deploy")
    }

    @Test func focusingTheTerminalFocusesTheSelectedTabsSession() {
        store.send(.windowAppeared)
        store.send(.newTab)

        store.send(.focusTerminal)

        #expect(sessions.focused == [tabID(1, 2)])
    }

    // MARK: Selection

    @Test func selectionPropertyReadsAndWritesTheState() {
        store.send(.windowAppeared)
        store.send(.addWorkspace)

        store.selection = 1

        #expect(store.state.selection == 1)
        #expect(store.selection == 1)
    }
}
