//
//  UpdatesStoreTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto

/// What the updater is asked through the window's store, from the launch on: its
/// settings before anything else, each once, and a check when the person asks.
@MainActor
struct UpdatesStoreTests {
    private let updates = FakeAppUpdates()
    private let configLoader = FixedConfigLoader(config: .inAppView)

    private func makeStore() -> WorkspacesStore {
        let store = WorkspacesStore(
            sessions: FakeTerminalSessions(),
            configLoader: configLoader,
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
            agent: FakeAgentChannel(),
            remoteAgents: { _ in FakeAgentChannel() },
            updates: updates,
            searchDelay: nil
        )

        store.appear()

        return store
    }

    @Test func launchTellsTheUpdaterTheSettingsOnceAndAsksNothingElse() {
        let store = makeStore()

        store.send(.config(.appearanceChanged(isDark: true)))

        #expect(updates.calls == [.apply(UpdateSettings())])
    }

    @Test func reloadThatTurnsChecksOffTellsTheUpdater() {
        let store = makeStore()

        configLoader.config = .inAppView(["auto-update": ["off"]])
        store.send(.config(.reloadRequested))
        store.send(.config(.reloadRequested))

        #expect(updates.calls == [.apply(UpdateSettings()), .apply(UpdateSettings(checksAutomatically: false))])
    }

    @Test func checkByHandReachesTheUpdaterOnceItCanCheck() {
        let store = makeStore()

        store.perform(.checkForUpdates)
        updates.say(canCheck: true)
        store.perform(.checkForUpdates)

        #expect(updates.calls == [.apply(UpdateSettings()), .check])
        #expect(store.enabledCommands.contains(.checkForUpdates))
    }

    @Test func updaterThatCannotCheckGreysTheCommandOutAgain() {
        let store = makeStore()

        updates.say(canCheck: true)
        updates.say(canCheck: false)

        #expect(!store.enabledCommands.contains(.checkForUpdates))
    }
}
