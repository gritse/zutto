//
//  CatalogEditingStoreTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// Two windows with `background-sessions` on, on one fake agent that keeps a catalog
/// with "Work" ("build", "test") and "Play" ("shell") and answers as an agent does:
/// what one changes, the other follows, and two changes to one thing end as the
/// agent applied them, the last winning in both.
@MainActor
struct CatalogEditingStoreTests {
    private let agent = FakeAgentChannel(catalog: CatalogWindowSamples.twoWorkspaces())
    private let first: WorkspacesStore
    private let second: WorkspacesStore

    init() {
        first = Self.window(on: agent)
        second = Self.window(on: agent.joined())
    }

    private static func window(on agent: FakeAgentChannel) -> WorkspacesStore {
        let store = WorkspacesStore(
            sessions: FakeTerminalSessions(),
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
            agent: agent,
            remoteAgents: { _ in FakeAgentChannel() },
            updates: FakeAppUpdates(),
            catalogTimes: CatalogHandler.Times(pause: .milliseconds(10), tries: 3),
            reattachWait: .milliseconds(10),
            searchDelay: nil
        )

        store.send(.config(.appearanceChanged(isDark: false)))
        store.send(.windowAppeared)

        return store
    }

    /// Waits for both windows to show the catalog.
    private func mirrored() async {
        for store in [first, second] {
            await waitUntil(timeout: .seconds(30)) { store.state.workspaces.count == 2 && store.state.catalog.machines[.thisMac]?.phase == .ready }
        }
    }

    /// Waits until neither window has a change on its way.
    private func settled() async {
        for store in [first, second] {
            await waitUntil(timeout: .seconds(30)) { store.state.catalog.machines[.thisMac]?.pending.isEmpty == true }
        }
    }

    private func quit() {
        first.send(.appWillQuit)
        second.send(.appWillQuit)
    }

    @Test func twoWindowsThatRenameOneWorkspaceEndWithTheLastName() async {
        await mirrored()

        first.send(.workspace(1, .rename("First")))
        second.send(.workspace(1, .rename("Second")))

        await settled()

        #expect(first.state.workspaces[0].name == "Second")
        #expect(second.state.workspaces[0].name == "Second")
        #expect(agent.catalog?.workspaces[0].name == "Second")

        quit()
    }

    @Test func twoWindowsThatReorderTabsEndTheSame() async {
        await mirrored()

        first.send(.tabs(.moveTabs([tabID(1, 2)], before: tabID(1, 1)), in: 1))
        second.send(.tabs(.moveTabs([tabID(1, 1)], before: nil), in: 1))

        await settled()

        #expect(first.state.workspaces[0].tabs.map(\.name) == ["test", "build"])
        #expect(second.state.workspaces[0].tabs.map(\.name) == ["test", "build"])

        quit()
    }

    /// A tab dragged to another workspace in one window moves there in the other, and
    /// a workspace and its look changed in one change in the other.
    @Test func whatOneWindowChangesTheOtherFollows() async {
        await mirrored()

        first.send(.workspace(2, .tabsDropped([tabID(1, 2)])))
        first.send(.workspace(2, .colorPicked(.green)))
        first.send(.moveWorkspaces([2], before: 1))

        await settled()
        await waitUntil(timeout: .seconds(30)) { second.state.workspaces.first?.tabs.count == 2 }

        for store in [first, second] {
            #expect(store.state.workspaces.map(\.name) == ["Play", "Work"])
            #expect(store.state.workspaces[0].tabs.map(\.name) == ["shell", "test"])
            #expect(store.state.workspaces[0].color == .green)
            #expect(store.state.workspaces[1].tabs.map(\.name) == ["build"])
        }

        quit()
    }
}
