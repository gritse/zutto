//
//  WorkspacesRelayStoreTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The store with the relay turned on in the settings: what Reattach and Detach ask of
/// the sessions, and what the window is told when a tab's terminal reports back. This
/// Mac's tabs are then its agent's, a fake that keeps one workspace with one tab, and
/// the sessions are a fake, so no shell is started.
@MainActor
struct WorkspacesRelayStoreTests {
    private let sessions = FakeTerminalSessions()
    private let daemon = FakeDaemonWatcher()
    private let cleanup = FakeDaemonCleanup()
    private let agent = FakeAgentChannel(catalog: CatalogSamples.catalog(revision: 3))
    private let store: WorkspacesStore

    private let tab = tabID(1, 1)

    /// The tab's relay once it is attached to its session.
    private let attached = TabRelay(
        session: SessionID(build: .ofThisApp, uuid: UUID(uuidString: CatalogSamples.sessionID) ?? UUID()),
        phase: .attached,
        viewCount: 2
    )

    /// A window with the relay turned on and the agent's one tab, which is on the
    /// relay, shown and attached.
    init() async {
        store = WorkspacesStore(
            sessions: sessions,
            configLoader: FixedConfigLoader(config: Config(values: ["background-sessions": ["true"]])),
            layoutStore: InMemoryLayoutStore(),
            layoutSaves: FakeLayoutSaveSchedule(),
            recentDirectories: InMemoryRecentDirectoriesStore(),
            presence: FakeUserPresence(),
            sounds: FakeSoundPlayer(),
            closeQuestions: FakeCloseQuestions(),
            app: FakeAppTermination(),
            ghosttyImporter: FakeGhosttyConfigImporter(),
            claudeSkillInstaller: FakeClaudeSkillInstaller(),
            zuttoHome: nil,
            claudeSessions: FakeClaudeSessionListing(),
            remoteMachinesLoader: FakeRemoteMachinesLoader(),
            remoteConnections: FakeRemoteConnections(),
            daemon: daemon,
            daemonCleanup: cleanup,
            agent: agent,
            remoteAgents: { _ in FakeAgentChannel() },
            updates: FakeAppUpdates(),
            catalogTimes: CatalogHandler.Times(pause: .milliseconds(10), tries: 3),
            reattachWait: .milliseconds(10),
            searchDelay: nil
        )

        // The settings come first, as in the window, so the first tab opens with them.
        store.send(.config(.appearanceChanged(isDark: false)))
        store.send(.windowAppeared)

        await waitUntil(timeout: .seconds(30)) { store.state.workspaces.first?.tabs.isEmpty == false && store.state.catalog.machines[.thisMac]?.phase == .ready }

        sessions.onEvent(tab, .attached(title: nil, status: nil))
    }

    /// What the sessions were asked since the window opened its first tab.
    private func calls(since count: Int) -> [FakeTerminalSessions.Call] {
        Array(sessions.calls.dropFirst(count))
    }

    @Test func firstTabComesFromTheAgentOnTheRelayAndIsAttachedToItsSession() {
        #expect(store.state.config.usesBackgroundSessions)
        #expect(store.state.workspaces[0].tabs.map(\.relay) == [attached])
        #expect(sessions.calls.contains(.rejoin(tab, session: attached.session ?? SessionID(build: .ofThisApp, uuid: UUID()))))
        #expect(!sessions.calls.contains { if case .start = $0 { true } else { false } })
    }

    // MARK: The daemon

    /// The window looks at the daemon when it appears and each time the person
    /// comes back to it, and shows what was found while the app starts sessions
    /// itself.
    /// The old copies of the agent are looked at once, when the window first
    /// appears, and not again when it appears another time.
    @Test func windowHasTheOldCopiesCleanedUpOnceAtLaunch() {
        store.send(.windowAppeared)

        #expect(cleanup.calls == [.start(keepsLoginJob: true)])
    }

    /// What is wrong is the catalog's note: no session is started by the app itself.
    @Test func windowLooksAtTheDaemonAndTellsNothingOfIt() {
        #expect(daemon.calls == [.check])

        daemon.standing = .unusable(.noAnswer)
        store.send(.windowActivityChanged(isActive: false))
        store.send(.windowActivityChanged(isActive: true))

        #expect(daemon.calls == [.check, .check])
        #expect(store.state.daemon == .unusable(.noAnswer))

        // The daemon is found later, and says that it is in use.
        daemon.onStanding(.daemon)

        #expect(store.state.daemon == .daemon)
    }

    /// The setting is read at launch: a new tab is the agent's after it was taken back.
    @Test func tabOpenedAfterTheSettingWasTakenBackIsAskedOfTheAgent() async {
        store.send(.config(.loaded(Config())))
        store.send(.tabs(.newTabDirectoryChecked(nil), in: 1))

        await waitUntil(timeout: .seconds(30)) { agent.catalog?.sessions.count == 2 }

        #expect(store.state.workspaces[0].tabs.count == 2)
        #expect(!sessions.calls.contains { if case .start = $0 { true } else { false } })
    }

    /// A new tab's holder does not listen yet: the tab lets go of what it had, waits
    /// a moment, which the store's own driver waits for (`TabReattaching`), and
    /// attaches again when that says it is due.
    @Test func aTabWhoseHolderDoesNotListenYetAttachesAgainAMomentLater() async throws {
        store.send(.tabs(.newTabDirectoryChecked(nil), in: 1))

        let added = try #require(store.state.workspaces[0].tabs.last)
        let session = try #require(added.relay?.session)

        await waitUntil(timeout: .seconds(30)) { sessions.calls.last == .rejoin(added.id, session: session) }

        #expect(store.state.workspaces[0].tabs[id: added.id]?.relay?.phase == .rejoining)

        let before = sessions.calls.count

        sessions.onEvent(added.id, .sessionLost(.unreachable))

        #expect(calls(since: before).contains(.letGo(added.id)))
        #expect(!calls(since: before).contains(.rejoin(added.id, session: session)))

        await waitUntil(timeout: .seconds(30)) { calls(since: before).contains(.rejoin(added.id, session: session)) }

        #expect(calls(since: before).contains(.rejoin(added.id, session: session)))
        #expect(store.state.workspaces[0].tabs[id: added.id]?.relay?.phase == .rejoining)
        #expect(store.state.workspaces[0].tabs[id: added.id]?.relay?.attachTries == 1)
    }

    @Test func reattachingAsksTheSessionsForAFreshView() {
        let before = sessions.calls.count

        store.send(.tabs(.tab(tab, .reattach), in: 1))

        #expect(calls(since: before) == [.reattach(tab)])
        #expect(store.state.workspaces[0].tabs[0].relay == attached)
    }

    @Test func detachingAsksTheSessionsToLetGoOfTheView() {
        let before = sessions.calls.count

        store.send(.tabs(.tab(tab, .detach), in: 1))

        #expect(calls(since: before) == [.detach(tab)])
        #expect(store.state.workspaces[0].tabs[0].relay == attached)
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
        #expect(store.state.workspaces[0].tabs[0].relay?.viewCount == 3)
    }

    @Test func tabThatLostItsViewIsShownAsDetached() {
        let wasTold = isToldOfChange(to: store.selectedWorkspace) {
            sessions.onEvent(tab, .detached)
        }

        #expect(wasTold)
        #expect(store.shownPanes?.panes.first?.content == .detached)

        sessions.onEvent(tab, .attached(title: nil, status: nil))

        #expect(store.shownPanes?.panes.first?.content != .detached)
    }

    /// The menu follows the store: a window that mirrors this Mac's catalog shows the
    /// items for its life, whatever the setting says later and with no tab left.
    @Test func menuKeepsTheRelayCommandsOfAWindowThatMirrorsTheCatalog() {
        #expect(store.showsRelayCommands)

        let toldBySetting = isToldOfChange(to: store.showsRelayCommands) {
            store.send(.config(.loaded(Config())))
        }

        // The tab is still on the relay.
        #expect(!toldBySetting)
        #expect(store.showsRelayCommands)

        let toldByClosing = isToldOfChange(to: store.showsRelayCommands) {
            store.send(.tabs(.tab(tab, .closeRequested), in: 1))
        }

        #expect(!toldByClosing)
        #expect(store.showsRelayCommands)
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

    /// The agent ends the session of a tab of its catalog: the window lets go of it.
    @Test func closingADetachedTabHasTheAgentEndItsSession() async {
        sessions.onEvent(tab, .detached)

        store.send(.tabs(.tab(tab, .closeRequested), in: 1))

        #expect(store.state.workspaces[0].tabs.isEmpty)
        #expect(sessions.calls.contains(.letGo(tab)))
        #expect(!sessions.calls.contains(.end(tab)))

        await waitUntil(timeout: .seconds(30)) { agent.catalog?.sessions.isEmpty == true }
    }

    /// A shell that ends while its tab has no view closes the tab as any other does.
    @Test func shellThatEndsInADetachedTabClosesTheTab() async {
        sessions.onEvent(tab, .detached)
        sessions.onEvent(tab, .exited(code: 0, ranFor: .seconds(60)))

        #expect(store.state.workspaces[0].tabs.isEmpty)

        await waitUntil(timeout: .seconds(30)) { agent.catalog?.sessions.isEmpty == true }
    }
}
