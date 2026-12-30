//
//  WorkspacesPresenceTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The window telling its agents whether somebody is at this Mac: an agent that connects at
/// once, and each that answers whenever it is looked at. The agent and the person are fakes.
@MainActor
struct WorkspacesPresenceTests {
    private let agent = FakeAgentChannel(catalog: CatalogSamples.catalog(revision: 3))
    private let presence = FakeUserPresence()

    private func store() -> WorkspacesStore {
        let store = WorkspacesStore(
            sessions: FakeTerminalSessions(),
            configLoader: FixedConfigLoader(config: Config(values: ["background-sessions": ["true"]])),
            layoutStore: InMemoryLayoutStore(),
            layoutSaves: FakeLayoutSaveSchedule(),
            recentDirectories: InMemoryRecentDirectoriesStore(),
            presence: presence,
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

    /// What the agent was told, in order.
    private var told: [CatalogPresence] {
        agent.sent.compactMap { $0.ask == CatalogRequest.presenceWord ? $0.presence : nil }
    }

    private var isConnected: Bool {
        agent.sent.contains { $0.ask == CatalogRequest.settingsWord }
    }

    private static let here = CatalogPresence(zutto: ThisZutto.id, seconds: 150)
    private static let gone = CatalogPresence(zutto: ThisZutto.id, seconds: 0)

    @Test func agentIsToldAsItConnectsAndForAsLongAsSomebodyIsThere() async {
        presence.touch()

        let store = store()

        await waitUntil(timeout: .seconds(30)) { !told.isEmpty }
        #expect(told == [Self.here])
        #expect(store.state.isSomebodyThere == true)

        await waitUntil { presence.waiting == 1 }
        presence.elapse(.seconds(60))
        await waitUntil { told.count == 2 }
        #expect(told == [Self.here, Self.here])

        await waitUntil { presence.waiting == 1 }
        presence.elapse(.seconds(60))
        await waitUntil { told.count == 3 }
        #expect(told == [Self.here, Self.here, Self.gone])
        #expect(agent.sent.filter { $0.ask == CatalogRequest.presenceWord }.allSatisfy { $0.id == 0 })
    }

    /// Nothing it was told before is left to take back.
    @Test func agentThatConnectsWhileNobodyIsThereIsToldNothing() async {
        let store = store()

        await waitUntil(timeout: .seconds(30)) { isConnected }
        #expect(isConnected)
        #expect(told.isEmpty)
        #expect(store.state.isSomebodyThere == false)
    }

    /// An agent from before 0.1.12 refuses it, and nothing comes of that.
    @Test func refusalChangesNothing() async {
        presence.touch()

        let store = store()

        await waitUntil(timeout: .seconds(30)) { !told.isEmpty }

        let before = store.state

        store.send(.catalog(.replied(.thisMac, .refused(id: 0))))
        #expect(store.state == before)
    }

    /// Every machine in the list whose agent answers is told, and no other.
    @Test func machinesThatAnswerAreTold() {
        var state = WorkspacesState()
        let ready = CatalogMachine.machine("ready")

        state.catalog = CatalogState(machines: [.thisMac: MachineCatalog(), ready: MachineCatalog(), .machine("away"): MachineCatalog()])
        state.catalog.machines[.thisMac]?.phase = .ready
        state.catalog.machines[ready]?.phase = .ready

        let effects = state.takePresence(true)

        #expect(effects == [.thisMac, ready].map { .catalog(.send($0, .presence(id: 0, Self.here))) })
        #expect(state.tellPresence(to: ready) == [.catalog(.send(ready, .presence(id: 0, Self.here)))])
        #expect(state.takePresence(nil).isEmpty)
        #expect(state.tellPresence(to: ready).isEmpty)
    }
}
