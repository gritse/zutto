//
//  RecentDirectoriesStoreTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The whole way a directory takes into the list: a tab in front, the time, the file.
@MainActor
struct RecentDirectoriesStoreTests {
    private let sessions = FakeTerminalSessions()
    private let recents = InMemoryRecentDirectoriesStore(directories: [RecentDirectory(path: "/Users/me/infra")])
    private let timing = FakeRetryTiming()
    private let store: WorkspacesStore

    init() {
        store = WorkspacesStore(
            sessions: sessions,
            configLoader: FixedConfigLoader(config: Config()),
            layoutStore: InMemoryLayoutStore(),
            layoutSaves: FakeLayoutSaveSchedule(),
            recentDirectories: recents,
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
            agent: FakeAgentChannel(catalog: CatalogSamples.catalog(revision: 3)),
            remoteAgents: { _ in FakeAgentChannel() },
            updates: FakeAppUpdates(),
            retryTiming: timing,
            searchDelay: nil
        )
    }

    @Test func aDirectoryThePersonStaysInIsWrittenFirst() async {
        store.appear()
        await waitUntil(timeout: .seconds(30)) { store.state.catalog.machines[.thisMac]?.phase == .ready }

        #expect(store.state.recentDirectories.entries.map(\.path) == ["/Users/me/infra"])

        sessions.onEvent(tabID(1, 1), .attached(title: nil, status: nil))
        #expect(store.state.recentDirectories.isCounting)
        await waitUntil(timeout: .seconds(30)) { timing.waits.contains(.seconds(10)) }

        timing.elapse(.seconds(10))
        await waitUntil(timeout: .seconds(30)) { recents.calls.count > 1 }

        #expect(recents.directories.map(\.path) == ["/Users/me/work", "/Users/me/infra"])
        #expect(!store.state.recentDirectories.isCounting)
    }
}
