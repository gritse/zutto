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

    @Test func selectionPropertyReadsAndWritesTheState() {
        store.send(.windowAppeared)
        store.send(.addWorkspace)

        store.selection = 1

        #expect(store.state.selection == 1)
        #expect(store.selection == 1)
    }
}
