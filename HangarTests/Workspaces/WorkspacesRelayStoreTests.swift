//
//  WorkspacesRelayStoreTests.swift
//  HangarTests
//

import Testing
@testable import Hangar

/// The store with the relay turned on in the settings: what Reattach and Detach ask of
/// the sessions, and what the window is told when a tab's terminal reports back. The
/// sessions are a fake, so no shell is started.
@MainActor
struct WorkspacesRelayStoreTests {
    private let sessions = FakeTerminalSessions()
    private let daemon = FakeDaemonWatcher()
    private let cleanup = FakeDaemonCleanup()
    private let store: WorkspacesStore

    private let tab = tabID(1, 1)

    /// A window with the relay turned on and one tab, which is on the relay.
    init() {
        store = WorkspacesStore(
            sessions: sessions,
            configLoader: FixedConfigLoader(config: Config(values: ["experimental-relay": ["true"]])),
            layoutStore: InMemoryLayoutStore(),
            layoutSaves: FakeLayoutSaveSchedule(),
            sounds: FakeSoundPlayer(),
            closeQuestions: FakeCloseQuestions(),
            app: FakeAppTermination(),
            ghosttyImporter: FakeGhosttyConfigImporter(),
            claudeSessions: FakeClaudeSessionListing(),
            remoteMachinesLoader: FakeRemoteMachinesLoader(),
            remoteConnections: FakeRemoteConnections(),
            daemon: daemon,
            daemonCleanup: cleanup,
            searchDelay: nil
        )

        // The settings come first, as in the window, so the first tab opens with them.
        store.send(.config(.appearanceChanged(isDark: false)))
        store.send(.windowAppeared)
    }

    /// What the sessions were asked since the window opened its first tab.
    private func calls(since count: Int) -> [FakeTerminalSessions.Call] {
        Array(sessions.calls.dropFirst(count))
    }

    @Test func firstTabOpensOnTheRelayWithTheSettingsThatSaySo() {
        #expect(store.state.config.usesRelay)
        #expect(store.state.workspaces[0].tabs.map(\.relay) == [TabRelay()])
        #expect(sessions.running == [tab])
    }

    // MARK: The daemon

    /// The window looks at the daemon when it appears and each time the person
    /// comes back to it, and shows what was found while the app starts sessions
    /// itself.
    /// The old copies of the agent are looked at once, when the window first
    /// appears, and not again when it appears another time.
    @Test func windowHasTheOldCopiesCleanedUpOnceAtLaunch() {
        store.send(.windowAppeared)

        #expect(cleanup.calls == [.start])
    }

    @Test func windowLooksAtTheDaemonAndTellsWhileItIsNotInUse() {
        #expect(daemon.calls == [.check])
        #expect(store.daemonNotice == nil)

        daemon.standing = .app(.noAnswer)
        store.send(.windowActivityChanged(isActive: false))
        store.send(.windowActivityChanged(isActive: true))

        #expect(daemon.calls == [.check, .check])
        #expect(store.state.daemon == .app(.noAnswer))
        #expect(store.daemonNotice == DaemonNotice(trouble: .noAnswer))

        // A session is started later, and the daemon says that it is in use.
        daemon.onStanding(.daemon)

        #expect(store.state.daemon == .daemon)
        #expect(store.daemonNotice == nil)
    }

    /// The store hands on what the state decided, and reads no setting for it.
    @Test func sessionOfATabOnTheRelayIsAskedForAsOne() {
        #expect(sessions.calls.contains(.start(tab, shell: .relayed, directory: nil)))
    }

    @Test func tabOpenedAfterTheSettingWasTakenBackIsAskedForWithItsShellInItsView() {
        store.send(.config(.loaded(Config())))

        let before = sessions.calls.count

        store.send(.tabs(.newTabDirectoryChecked(nil), in: 1))

        #expect(calls(since: before).contains(.start(tabID(1, 2), shell: .direct, directory: nil)))
    }

    @Test func reattachingAsksTheSessionsForAFreshView() {
        let before = sessions.calls.count

        store.send(.tabs(.tab(tab, .reattach), in: 1))

        #expect(calls(since: before) == [.reattach(tab)])
        #expect(store.state.workspaces[0].tabs[0].relay == TabRelay())
    }

    @Test func detachingAsksTheSessionsToLetGoOfTheView() {
        let before = sessions.calls.count

        store.send(.tabs(.tab(tab, .detach), in: 1))

        #expect(calls(since: before) == [.detach(tab)])
        #expect(store.state.workspaces[0].tabs[0].relay == TabRelay())
    }

    /// The search is forgotten in the view first, and then the view goes.
    @Test func findBarIsClosedInTheTerminalBeforeItsViewGoes() {
        store.send(.tabs(.search(.start, in: tab), in: 1))
        store.send(.tabs(.search(.textChanged("error"), in: tab), in: 1))

        let before = sessions.calls.count

        store.send(.tabs(.tab(tab, .detach), in: 1))

        #expect(calls(since: before) == [.clearSearch(tab), .detach(tab)])
        #expect(store.state.workspaces[0].tabs[0].search == nil)
    }

    /// The window reads the selected tab's terminal again when the selected workspace
    /// changes, and the count of views is part of it.
    @Test func freshViewTellsWhoReadsTheSelectedWorkspace() {
        let wasTold = isToldOfChange(to: store.selectedWorkspace) {
            sessions.onEvent(tab, .attached(title: nil, status: nil))
        }

        #expect(wasTold)
        #expect(store.state.workspaces[0].tabs[0].relay == TabRelay(phase: .attached, viewCount: 2))
    }

    @Test func tabThatLostItsViewIsShownAsDetached() {
        let wasTold = isToldOfChange(to: store.selectedWorkspace) {
            sessions.onEvent(tab, .detached)
        }

        #expect(wasTold)
        #expect(store.selectedWorkspace?.isSelectedTabDetached == true)

        sessions.onEvent(tab, .attached(title: nil, status: nil))

        #expect(store.selectedWorkspace?.isSelectedTabDetached == false)
    }

    /// The menu follows the store: its items come with the first tab on the relay and
    /// go with the last, once the setting is off.
    @Test func menuIsToldWhenTheRelayCommandsComeAndGo() {
        #expect(store.showsRelayCommands)

        let toldBySetting = isToldOfChange(to: store.showsRelayCommands) {
            store.send(.config(.loaded(Config())))
        }

        // The tab is still on the relay.
        #expect(!toldBySetting)
        #expect(store.showsRelayCommands)

        store.perform(.newTab)

        let toldByClosing = isToldOfChange(to: store.showsRelayCommands) {
            store.send(.tabs(.tab(tab, .closeRequested), in: 1))
        }

        #expect(toldByClosing)
        #expect(!store.showsRelayCommands)
    }

    @Test func commandsAskTheSessionsForTheSelectedTab() {
        let before = sessions.calls.count

        store.perform(.detachTab)
        sessions.onEvent(tab, .detached)
        store.perform(.detachTab)
        store.perform(.startSearch)
        store.perform(.reattachTab)

        #expect(calls(since: before) == [.detach(tab), .reattach(tab)])
        #expect(store.enabledCommands.contains(.reattachTab))
        #expect(!store.enabledCommands.contains(.detachTab))
        #expect(!store.enabledCommands.contains(.startSearch))
    }

    /// A tab opened before the setting was turned on runs its own shell.
    @Test func tabThatIsNotOnTheRelayAsksTheSessionsForNothing() {
        store.send(.config(.loaded(Config())))
        store.perform(.newTab)

        let before = sessions.calls.count

        store.send(.tabs(.tab(tabID(1, 2), .reattach), in: 1))
        store.send(.tabs(.tab(tabID(1, 2), .detach), in: 1))

        #expect(store.state.workspaces[0].tabs.map(\.relay) == [TabRelay(), nil])
        #expect(calls(since: before).isEmpty)
    }

    @Test func closingADetachedTabEndsItsSession() {
        store.perform(.newTab)
        sessions.onEvent(tab, .detached)

        store.send(.tabs(.tab(tab, .closeRequested), in: 1))

        #expect(sessions.running == [tabID(1, 2)])
        #expect(sessions.calls.contains(.end(tab)))
    }

    /// A shell that ends while its tab has no view closes the tab as any other does.
    @Test func shellThatEndsInADetachedTabClosesTheTab() {
        store.perform(.newTab)
        sessions.onEvent(tab, .detached)
        sessions.onEvent(tab, .exited(code: 0, ranFor: .seconds(60)))

        #expect(store.state.workspaces[0].tabs.map(\.id) == [tabID(1, 2)])
        #expect(sessions.running == [tabID(1, 2)])
    }
}
