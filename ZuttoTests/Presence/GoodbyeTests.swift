//
//  GoodbyeTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The app quits, with this Mac's agent and one of a machine in the list: both are told that it
/// goes before a connection ends, and the app quits once they answered, or after half
/// a second. The agents, the person, the app and the clock are fakes.
@Suite(.serialized)
@MainActor
struct GoodbyeTests {
    private typealias M = ListedMachineSamples

    private let presence = FakeUserPresence()
    private let timing = FakeRetryTiming()
    private let app = FakeAppTermination()
    private let own = FakeAgentChannel(catalog: CatalogSamples.catalog(revision: 3))
    private let other = FakeAgentChannel(catalog: CatalogSamples.catalog(revision: 3))
    private let store: WorkspacesStore

    init() {
        let remotes = FakeRemoteMachinesLoader()
        let other = other

        remotes.list = RemoteMachineList(machines: [M.work])
        store = WorkspacesStore(
            sessions: FakeTerminalSessions(),
            configLoader: FixedConfigLoader(config: Config(values: ["background-sessions": ["true"]])),
            layoutStore: InMemoryLayoutStore(),
            layoutSaves: FakeLayoutSaveSchedule(),
            recentDirectories: InMemoryRecentDirectoriesStore(),
            presence: presence,
            sounds: FakeSoundPlayer(),
            closeQuestions: FakeCloseQuestions(),
            app: app,
            ghosttyImporter: FakeGhosttyConfigImporter(),
            claudeSkillInstaller: FakeClaudeSkillInstaller(),
            zuttoHome: nil,
            claudeSessions: FakeClaudeSessionListing(),
            remoteMachinesLoader: remotes,
            remoteConnections: FakeRemoteConnections(),
            daemon: FakeDaemonWatcher(),
            daemonCleanup: FakeDaemonCleanup(),
            agent: own,
            remoteAgents: { _ in other },
            updates: FakeAppUpdates(),
            retryTiming: timing,
            searchDelay: nil
        )
    }

    /// The last word on an agent's connection: that the app goes, how long ago the last input was,
    /// and which mark the app had by then.
    private struct Goodbye: Equatable {
        var away: String?
        var idle: CatalogClient.Fact?
        var heard: String?
    }

    private static func goodbyes(to agent: FakeAgentChannel) -> [Goodbye] {
        agent.sent.filter { $0.id == CatalogOwnID.lastClient }.map {
            Goodbye(away: $0.client?.away, idle: $0.client?.facts[CatalogClient.idle], heard: $0.client?.heard.input)
        }
    }

    private static func gone(_ idle: Int, heard: String? = nil) -> Goodbye {
        Goodbye(away: CatalogClient.quit, idle: .secondsAgo(idle), heard: heard)
    }

    private func appear() async {
        presence.touch()
        store.appear()
        await waitUntil(timeout: .seconds(30)) {
            store.state.macFacts.said.count == 2 && presence.waiting == 1
        }
        #expect(store.state.catalog.machines.values.count { $0.phase == .ready } == 2)
    }

    private func quit(isSystemShutdown: Bool = false) {
        store.send(.closing(.quitRequested(isSystemShutdown: isSystemShutdown)))
    }

    /// The person pressed a key four seconds ago, saw something finish, and quits by a key.
    @Test(arguments: [false, true])
    func bothAgentsHearItBeforeTheAppQuits(isSystemShutdown: Bool) async {
        await appear()
        presence.elapse(.seconds(4))
        presence.touch()
        presence.elapse(.milliseconds(100))
        quit(isSystemShutdown: isSystemShutdown)
        #expect(Self.goodbyes(to: own) == [Self.gone(1)])
        #expect(Self.goodbyes(to: other) == [Self.gone(1)])
        #expect(app.calls.isEmpty)
        #expect(own.isConnected && other.isConnected)

        await waitUntil(timeout: .seconds(30)) { !app.calls.isEmpty }
        #expect(app.calls == [.answer(true)])

        store.send(.appWillQuit)
        #expect(!own.isConnected && !other.isConnected)
    }

    /// A machine that hangs is waited for half a second and no longer. Asked to quit again
    /// meanwhile, the app has one answer to both.
    @Test func machineThatHangsHoldsNothingUp() async {
        await appear()
        other.answersChanges = false

        let waits = timing.waiting

        quit()
        quit()
        await waitUntil(timeout: .seconds(30)) { timing.waiting == waits + 1 && store.state.macFacts.saysGoodbyeTo == [M.mac] }
        #expect(store.state.macFacts.saysGoodbyeTo == [M.mac])
        timing.elapse(.milliseconds(499))
        try? await Task.sleep(for: .milliseconds(50))
        #expect(app.calls.isEmpty)
        timing.elapse(.milliseconds(1))
        await waitUntil(timeout: .seconds(30)) { !app.calls.isEmpty }
        #expect(app.calls == [.answer(true)])
        #expect(Self.goodbyes(to: other).count == 1)
    }

    /// One whose connection ends meanwhile is not waited for.
    @Test func machineThatIsLostIsNotWaitedFor() async {
        await appear()
        other.answersChanges = false
        quit()
        other.end(.notReached("Broken pipe"))
        await waitUntil(timeout: .seconds(30)) { !app.calls.isEmpty }
        #expect(app.calls == [.answer(true)])
    }

    /// Nor is a machine whose connection is suspected to be dead, which is told nothing.
    @Test func suspectedMachineIsNotWaitedFor() async {
        await appear()
        other.answersChanges = false
        store.send(.catalog(.suspected(M.mac)))
        quit()
        await waitUntil(timeout: .seconds(30)) { !app.calls.isEmpty }
        #expect(app.calls == [.answer(true)])
        #expect(Self.goodbyes(to: own).count == 1)
        #expect(Self.goodbyes(to: other).isEmpty)
    }

    /// A tab finishes, the person sees it, and quits by a key, or closes the window, which quits
    /// the app too: both agents hear that they had heard of it by then.
    @Test(arguments: [false, true])
    func whoQuitsRightAfterItFinishedSawIt(byClosingTheWindow: Bool) async {
        own.mark = "a-1"
        other.mark = "b-1"
        await appear()

        var finished = CatalogEvent.status([:])

        presence.elapse(.seconds(3))
        finished.mark = "a-2"
        own.happen(finished)
        await waitUntil(timeout: .seconds(30)) { store.state.macFacts.marks[.thisMac]?.last == "a-2" }
        presence.elapse(.milliseconds(800))
        presence.touch()
        presence.elapse(.milliseconds(50))

        if byClosingTheWindow {
            store.send(.closing(.windowCloseRequested))
            #expect(app.calls == [.quit])
            // The window goes meanwhile, which says that nothing of it can be seen.
            store.send(.windowCovered(true))
        }

        quit()
        #expect(Self.goodbyes(to: own) == [Self.gone(1, heard: "a-2")])
        #expect(Self.goodbyes(to: other) == [Self.gone(1, heard: "b-1")])
        await waitUntil(timeout: .seconds(30)) { app.calls.last == .answer(true) }
        #expect(app.calls.last == .answer(true))
    }

    /// And one that finished after the last key, just before the app is quit by something else.
    @Test func whatFinishedAfterTheLastInputWasNotSeen() async {
        own.mark = "a-1"
        await appear()

        var finished = CatalogEvent.status([:])

        presence.elapse(.seconds(3))
        finished.mark = "a-2"
        own.happen(finished)
        await waitUntil(timeout: .seconds(30)) { store.state.macFacts.marks[.thisMac]?.last == "a-2" }
        quit(isSystemShutdown: true)
        #expect(Self.goodbyes(to: own) == [Self.gone(3, heard: "a-1")])
    }

    /// Quit after a sleep that nobody touched the Mac since: the agents know that it went, so
    /// nothing is said, and nothing waited for.
    @Test func nothingIsSaidAfterASleep() async {
        await appear()
        presence.onEvent(.willSleep)
        presence.sleep(.seconds(600))
        quit()
        #expect(app.calls == [.answer(true)])
        #expect(Self.goodbyes(to: own).isEmpty)
    }

    /// Without an agent that answers the app quits at once.
    @Test func withoutAnAgentTheAppQuitsAtOnce() {
        quit()
        #expect(app.calls == [.answer(true)])
    }

    /// After the goodbye no agent is told that somebody is here.
    @Test func nothingIsLookedAtAfterTheGoodbye() async {
        await appear()
        other.answersChanges = false
        quit()
        presence.touch()
        presence.elapse(.seconds(120))
        store.send(.catalog(.stayedConnected(.thisMac)))
        #expect(own.sent.last?.id == CatalogOwnID.lastClient)
        #expect(presence.isOnTime == false)
    }
}
