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

/// The window telling its agent of this Mac, from the look to the word on the connection. The
/// agent and the person are fakes. What is said when is in `MacFactsTests`.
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
    private var told: [CatalogClient] {
        agent.sent.compactMap { $0.ask == CatalogRequest.clientWord ? $0.client : nil }
    }

    /// How long ago the last input was, as it was told.
    private var idle: [CatalogClient.Fact?] {
        told.map { $0.facts[CatalogClient.idle] }
    }

    /// Time goes by, look by look.
    private func elapse(_ seconds: Int) async {
        for _ in 0..<seconds / 5 {
            await waitUntil { presence.waiting == 1 }

            let waits = presence.waits.count

            presence.elapse(.seconds(5))
            await waitUntil { presence.waits.count > waits }
        }
    }

    @Test func agentIsToldAsItConnectsAndAsTimeGoesOn() async throws {
        presence.touch()

        let store = store()

        await waitUntil(timeout: .seconds(30)) { !told.isEmpty }
        #expect(idle.first == .secondsAgo(0))

        let word = try #require(told.first)

        #expect(word.app == ThisZutto.id)
        #expect(word.kind == CatalogClient.mac)

        // Its first tab attaches, and a window that is not on a screen has nothing to be read.
        store.send(.windowCovered(true))
        await waitUntil { store.state.macFacts.said[.thisMac]?.shown.visible.isEmpty == true }

        let count = told.count

        await elapse(60)
        #expect(idle.count >= count + 1)
        #expect(idle.last == .secondsAgo(60))
        presence.touch()
        await elapse(5)
        #expect(idle.last == .secondsAgo(5))
        #expect(agent.sent.filter { $0.ask == CatalogRequest.clientWord }.allSatisfy { $0.id == CatalogOwnID.client })
    }

    /// The first mark comes with the snapshot, before the agent answered: it is there for the first
    /// word, and an input from before it is none that heard of it.
    @Test func firstWordHasTheMarkOfTheSnapshot() async throws {
        agent.mark = "r-1"
        presence.touch()
        presence.elapse(.seconds(1))

        let store = store()

        await waitUntil(timeout: .seconds(30)) { !told.isEmpty }
        #expect(told.first?.heard == CatalogClient.Heard(now: "r-1", input: nil))

        var event = CatalogEvent.status([:])

        event.mark = "r-2"
        presence.elapse(.seconds(3))
        agent.happen(event)
        await waitUntil { store.state.macFacts.marks[.thisMac]?.last == "r-2" }
        presence.elapse(.seconds(1))
        presence.touch()
        store.send(.windowActivityChanged(isActive: false))
        #expect(told.last?.heard == CatalogClient.Heard(now: "r-2", input: "r-2"))
    }

    /// It is looked at from the first agent that answers to the last that does.
    @Test func macIsLookedAtWhileThereIsAnAgentToTell() {
        var state = WorkspacesState()
        let other = CatalogMachine.machine("other")

        state.catalog = CatalogState(machines: [.thisMac: MachineCatalog(), other: MachineCatalog()])
        #expect(state.followMacFacts(wasThereOne: false).isEmpty)
        state.catalog.machines[.thisMac]?.phase = .ready
        #expect(state.followMacFacts(wasThereOne: false) == [.presence(.watch)])
        #expect(state.takePresence(.looked(PresenceLook(at: .seconds(9), lastInput: .seconds(8)))).count == 1)
        state.catalog.machines[other]?.phase = .ready
        #expect(state.followMacFacts(wasThereOne: true) == [.presence(.look(after: .zero))])
        state.catalog.machines[.thisMac]?.phase = .connecting
        #expect(state.followMacFacts(wasThereOne: true).isEmpty)
        #expect(state.macFacts.said.isEmpty)
        state.catalog.machines[other] = nil
        #expect(state.followMacFacts(wasThereOne: true) == [.presence(.rest)])
        #expect(!state.macFacts.isWatched)
    }

    /// In the window: the agent that is lost has the Mac looked at no more.
    @Test func windowStopsLookingOnceItsAgentIsLost() async {
        presence.touch()

        let store = store()

        await waitUntil(timeout: .seconds(30)) { !told.isEmpty && presence.waiting == 1 }
        #expect(presence.waiting == 1)
        store.send(.catalog(.unreachable(.thisMac, .connectionEnded)))
        await waitUntil { presence.waiting == 0 }
        #expect(presence.waiting == 0)
        #expect(store.state.macFacts.said.isEmpty)
    }

    /// An agent from before 0.1.12 refuses it, and is told no more; the window goes on.
    @Test func refusalEndsIt() async {
        presence.touch()

        let store = store()

        await waitUntil(timeout: .seconds(30)) { !told.isEmpty }
        store.send(.catalog(.replied(.thisMac, .refused(id: CatalogOwnID.client))))

        let count = told.count

        // Nor is this Mac looked at for nobody.
        await waitUntil { presence.waiting == 0 }
        #expect(presence.waiting == 0)
        #expect(!presence.isOnTime)
        store.send(.windowActivityChanged(isActive: false))
        presence.touch()
        #expect(told.count == count)
        #expect(store.state.catalog.machines[.thisMac]?.phase == .ready)
    }
}
