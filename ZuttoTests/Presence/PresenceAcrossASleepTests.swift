//
//  PresenceAcrossASleepTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// A sleep of this Mac with a machine in the list, whose connection is looked at after it
/// (`CatalogHandler+Waking`) while its agent is told who is here (`WorkspacesState+Presence`):
/// what the agent hears before the sleep and after it, over a connection that survived and
/// over one that did not. The agent, the person and both clocks are fakes.
@Suite(.serialized)
@MainActor
struct PresenceAcrossASleepTests {
    private typealias M = ListedMachineSamples

    private let presence = FakeUserPresence()
    private let timing = FakeRetryTiming()
    private let agent = FakeAgentChannel(catalog: CatalogSamples.catalog(revision: 3))
    private let store: WorkspacesStore

    init() {
        let remotes = FakeRemoteMachinesLoader()
        let agent = agent

        remotes.list = RemoteMachineList(machines: [M.work])
        store = WorkspacesStore(
            sessions: FakeTerminalSessions(),
            configLoader: FixedConfigLoader(config: .inAppView),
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
            remoteMachinesLoader: remotes,
            remoteConnections: FakeRemoteConnections(),
            daemon: FakeDaemonWatcher(),
            daemonCleanup: FakeDaemonCleanup(),
            agent: FakeAgentChannel(),
            remoteAgents: { _ in agent },
            updates: FakeAppUpdates(),
            retryTiming: timing,
            searchDelay: nil
        )
    }

    /// What the agent was told: whether the app goes, and how long ago the last input was.
    private struct Word: Equatable {
        var away: String?
        var idle: CatalogClient.Fact?

        init(_ idle: Int, away: String? = nil) {
            self.idle = .secondsAgo(idle)
            self.away = away
        }

        init(_ client: CatalogClient?) {
            idle = client?.facts[CatalogClient.idle]
            away = client?.away
        }
    }

    private var told: [Word] {
        agent.sent.filter { $0.ask == CatalogRequest.clientWord }.map { Word($0.client) }
    }

    /// Somebody is here, the machine's agent was told so, and then the lid is closed.
    private func appearAndCloseTheLid() async {
        presence.touch()
        store.appear()
        await waitUntil(timeout: .seconds(30)) { told.count == 1 && presence.waiting == 1 && timing.waiting >= 2 }
        #expect(told == [Word(0)])

        presence.elapse(.seconds(3))
        presence.onEvent(.willSleep)
        #expect(told == [Word(0), Word(3, away: CatalogClient.sleep)])
        await waitUntil(timeout: .seconds(30)) { presence.waiting == 1 }
    }

    /// Ten minutes later the lid is opened: whatever waited goes on, and the system says that
    /// the Mac woke.
    private func wake() async {
        timing.elapse(.seconds(600))
        presence.sleep(.seconds(600))
        timing.wake()
        await waitUntil(timeout: .seconds(30)) { looks == 1 }
        #expect(looks == 1)
    }

    /// How often the connection was looked at.
    private var looks: Int {
        agent.sent.count { ($0.id ?? 0) <= CatalogOwnID.firstCheck }
    }

    /// Moves the connection's time on in small steps, each of which its waits take before the
    /// next, until this is so.
    private func timePasses(until isSo: () -> Bool) async {
        for _ in 0..<60 where !isSo() {
            timing.elapse(.milliseconds(250))
            try? await Task.sleep(for: .milliseconds(20))
        }
    }

    /// The person types a moment after they opened the lid, and it is looked at.
    private func type() async {
        await waitUntil(timeout: .seconds(30)) { presence.waiting == 1 }
        presence.elapse(.seconds(3))
        presence.touch()
        presence.elapse(.seconds(2))
    }

    /// The connection survived the sleep: over the same one the agent hears that somebody is
    /// here once they touched the Mac, and nothing before.
    @Test func agentThatIsStillThereHearsOfWhoOpenedTheLid() async {
        await appearAndCloseTheLid()
        await wake()
        #expect(told.count == 2)

        await type()
        await waitUntil(timeout: .seconds(30)) { told.count == 3 }
        #expect(told.last == Word(2))
        await timePasses { false }
        #expect(agent.connects == 1)
        #expect(agent.givenUp + agent.givenUpAsDead == 0)
    }

    /// The connection did not survive it, and the word falls into the look at it, which is not
    /// kept from giving it up. The agent hears it anew over the next one, with how long ago the
    /// last input is by then.
    @Test func wordOfAConnectionThatIsLookedAtIsSaidAgainOverTheNext() async {
        await appearAndCloseTheLid()
        agent.answersPings = false
        agent.answersChanges = false
        await wake()
        await type()
        await waitUntil(timeout: .seconds(30)) { told.count == 3 }
        #expect(told.last == Word(2))
        #expect(agent.connects == 1)

        presence.elapse(.seconds(1))
        agent.waitsToConnect = true
        await timePasses { agent.connects == 2 }
        #expect(agent.givenUpAsDead == 1)
        #expect(agent.givenUp == 0)

        agent.answersPings = true
        agent.answersChanges = true
        agent.waitsToConnect = false
        agent.letConnect()
        await waitUntil(timeout: .seconds(30)) { told.count == 4 }
        #expect(told.last == Word(3))
        #expect(store.state.catalog.machines[M.mac]?.phase == .ready)
    }
}
