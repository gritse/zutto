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

    private static func here(_ idle: Int) -> CatalogPresence {
        CatalogPresence(zutto: ThisZutto.id, seconds: 150, idle: idle)
    }

    private static func gone(_ idle: Int) -> CatalogPresence {
        CatalogPresence(zutto: ThisZutto.id, seconds: 0, idle: idle)
    }

    @Test func agentIsToldAsItConnectsAndForAsLongAsSomebodyIsThere() async {
        presence.touch()

        let store = store()

        await waitUntil(timeout: .seconds(30)) { !told.isEmpty }
        #expect(told == [Self.here(0)])
        #expect(store.state.isSomebodyThere == true)

        await waitUntil { presence.waiting == 1 }
        presence.elapse(.seconds(60))
        await waitUntil { told.count == 2 }
        #expect(told == [Self.here(0), Self.here(60)])

        await waitUntil { presence.waiting == 1 }
        presence.elapse(.seconds(60))
        await waitUntil { told.count == 3 }
        #expect(told == [Self.here(0), Self.here(60), Self.gone(120)])
        #expect(agent.sent.filter { $0.ask == CatalogRequest.presenceWord }.allSatisfy { $0.id == 0 })
    }

    /// One look that comes late, and even one that is missed, lets it not run out.
    @Test func whatAnAgentIsToldOutlivesTwoLooks() {
        #expect(.seconds(MachineCatalog.presenceSeconds) > (PresenceLooks.step + SystemUserPresence.tolerance) * 2)
    }

    /// It is looked at from the first agent that answers to the last that does.
    @Test func macIsLookedAtWhileThereIsAnAgentToTell() {
        var state = WorkspacesState()
        let other = CatalogMachine.machine("other")

        state.catalog = CatalogState(machines: [.thisMac: MachineCatalog(), other: MachineCatalog()])
        #expect(state.followAgentsToTell(wasThereOne: false).isEmpty)
        state.catalog.machines[.thisMac]?.phase = .ready
        #expect(state.followAgentsToTell(wasThereOne: false) == [.presence(.watch)])
        state.catalog.machines[other]?.phase = .ready
        state.isSomebodyThere = true
        state.catalog.machines[.thisMac]?.phase = .connecting
        #expect(state.followAgentsToTell(wasThereOne: true).isEmpty)
        #expect(state.isSomebodyThere == true)
        state.catalog.machines[other] = nil
        #expect(state.followAgentsToTell(wasThereOne: true) == [.presence(.rest)])
        #expect(state.isSomebodyThere == nil)
    }

    /// In the window: the agent that answers has the Mac looked at, and the one that is lost
    /// has it looked at no more.
    @Test func windowStopsLookingOnceItsAgentIsLost() async {
        presence.touch()

        let store = store()

        await waitUntil(timeout: .seconds(30)) { !told.isEmpty && presence.waiting == 1 }
        #expect(presence.waiting == 1)
        store.send(.catalog(.unreachable(.thisMac, .connectionEnded)))
        await waitUntil { presence.waiting == 0 }
        #expect(presence.waiting == 0)
        #expect(store.state.isSomebodyThere == nil)
    }

    @Test func agentIsNeverToldThatSomebodyIsThereWhileNobodyIs() async {
        let store = store()

        await waitUntil(timeout: .seconds(30)) { isConnected }
        #expect(isConnected)
        await waitUntil { store.state.isSomebodyThere == false }
        #expect(store.state.isSomebodyThere == false)
        #expect(told.isEmpty)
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

        // Nobody was here, so that there is nothing to take back.
        #expect(state.takePresence(false, sinceInput: .seconds(300)).isEmpty)
        #expect(state.lookForNewAgent().isEmpty)

        let here = state.takePresence(true, sinceInput: .milliseconds(11_200))

        #expect(here == [.thisMac, ready].map { .catalog(.send($0, .presence(id: 0, Self.here(12)))) })
        #expect(state.lookForNewAgent() == [.presence(.watch)])

        let gone = state.takePresence(false, sinceInput: .seconds(120))

        #expect(gone == [.thisMac, ready].map { .catalog(.send($0, .presence(id: 0, Self.gone(120)))) })
        #expect(state.takePresence(nil, sinceInput: nil).isEmpty)
        #expect(state.takePresence(false, sinceInput: nil).isEmpty)
    }

    /// No agent takes a last input that is longer ago than ten minutes, as after a look that
    /// came very late: what was said has run out by then.
    @Test func inputOfLongAgoIsNotTold() {
        var state = WorkspacesState()

        state.catalog = CatalogState(machines: [.thisMac: MachineCatalog()])
        state.catalog.machines[.thisMac]?.phase = .ready
        #expect(state.takePresence(true, sinceInput: .zero).count == 1)
        #expect(state.takePresence(false, sinceInput: .seconds(601)).isEmpty)
        #expect(MachineCatalog.presence(isSomebodyThere: false, sinceInput: .seconds(600), zutto: "")?.presence?.idle == 600)
    }
}
