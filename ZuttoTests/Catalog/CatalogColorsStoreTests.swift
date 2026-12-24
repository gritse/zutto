//
//  CatalogColorsStoreTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The store with `background-sessions` on telling this Mac's agent the colors in
/// effect, for the tabs no view shows: at its connection, as the launch has them, and
/// again when a theme or the appearance changes them. The agent is a fake.
@MainActor
struct CatalogColorsStoreTests {
    private let configLoader = FixedConfigLoader(config: Config(values: ["background-sessions": ["true"]]))
    private let agent = FakeAgentChannel(catalog: CatalogSamples.catalog(revision: 3))
    private let store: WorkspacesStore

    init() {
        store = WorkspacesStore(
            sessions: FakeTerminalSessions(),
            configLoader: configLoader,
            layoutStore: InMemoryLayoutStore(),
            layoutSaves: FakeLayoutSaveSchedule(),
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
    }

    /// The colors the agent was told, in order.
    private var toldColors: [WindowColors] {
        agent.sent.compactMap { $0.ask == CatalogRequest.settingsWord ? $0.settings?.colors : nil }
    }

    @Test func theAgentIsToldTheColorsAtItsConnectionAndWhenTheyChange() async {
        let launched = configLoader.config.windowColorsInEffect

        await waitUntil(timeout: .seconds(30)) { !toldColors.isEmpty }

        #expect(store.state.windowColors == launched)
        #expect(toldColors == [launched])

        // The other appearance's theme is a light one.
        configLoader.config = Config(values: ["background-sessions": ["true"], "background": ["#f0f0f0"], "foreground": ["#202020"]])
        store.send(.config(.appearanceChanged(isDark: true)))

        let turned = configLoader.config.windowColorsInEffect

        await waitUntil(timeout: .seconds(30)) { toldColors.count == 2 }

        #expect(turned.background.isLight)
        #expect(toldColors == [launched, turned])

        // Read again, the same colors are no news.
        store.send(.config(.reloadRequested))

        #expect(toldColors == [launched, turned])
    }
}
