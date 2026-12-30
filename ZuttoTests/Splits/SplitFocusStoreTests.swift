//
//  SplitFocusStoreTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// A window with this Mac's catalog of one tab of two panes side by side: the focus
/// the window keeps is the one its sessions ask for when a view lands, and a pane
/// focused on screen is given the keyboard.
@MainActor
struct SplitFocusStoreTests {
    private static let second = "8F3A1C02-77E4-4B19-9A2B-3C4D5E6F7091"

    private let sessions = FakeTerminalSessions()
    private let store: WorkspacesStore

    init() {
        var catalog = CatalogSamples.catalog(revision: 3)
        var session = CatalogSamples.session

        session.id = Self.second
        session.socket = CatalogSamples.socketFolder + "/" + Self.second
        session.claude = nil
        catalog.sessions.append(session)
        catalog.splits = [CatalogSplit(id: "5C0D1E2F-3A4B-4C5D-8E6F-7A8B9C0D1E2F", layout: .pair(CatalogSamples.sessionID, Self.second, direction: .right))]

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
            daemon: FakeDaemonWatcher(),
            daemonCleanup: FakeDaemonCleanup(),
            agent: FakeAgentChannel(catalog: catalog),
            remoteAgents: { _ in FakeAgentChannel() },
            updates: FakeAppUpdates(),
            catalogTimes: CatalogHandler.Times(pause: .milliseconds(10), tries: 3),
            reattachWait: .milliseconds(10),
            searchDelay: nil
        )

        store.send(.config(.appearanceChanged(isDark: false)))
        store.send(.windowAppeared)
    }

    @Test func theRightPaneFocusedIsGivenTheKeyboardAndAskedForByItsViews() async throws {
        await waitUntil(timeout: .seconds(30)) { store.state.shownTabs.count == 2 }

        let left = try #require(store.state.shownTabs.first)
        let right = try #require(store.state.shownTabs.last)

        store.send(.tabs(.tab(left, .focusRequested), in: left.workspace))

        #expect(sessions.focusedTab() == left)

        store.send(.tabs(.tab(right, .focusRequested), in: right.workspace))

        #expect(sessions.focusedTab() == right)
        #expect(sessions.calls.last == .focus(right))

        store.send(.appWillQuit)
    }

    /// A click into the left pane's find bar focuses that pane and leaves the keyboard
    /// in the field: the terminal is not given it.
    @Test func aClickIntoAFindBarKeepsTheKeyboardThere() async throws {
        await waitUntil(timeout: .seconds(30)) { store.state.shownTabs.count == 2 }

        let left = try #require(store.state.shownTabs.first)
        let right = try #require(store.state.shownTabs.last)

        store.send(.tabs(.tab(right, .focusRequested), in: right.workspace))
        store.send(.tabs(.search(.start, in: left), in: left.workspace))

        let before = sessions.calls.count

        store.send(.tabs(.search(.tookKeyboard, in: left), in: left.workspace))

        #expect(store.state.focusedTab == left)
        #expect(!sessions.calls.dropFirst(before).contains(.focus(left)))

        store.send(.appWillQuit)
    }
}
