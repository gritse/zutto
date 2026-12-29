//
//  CatalogHandlerTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The connection to the agent against a fake agent: what it reports, what it keeps
/// back, how it connects again and when it gives up. What is asked again on a new
/// connection is the reducer's (`CatalogReducerTests`, `CatalogStoreTests`).
@MainActor
struct CatalogHandlerTests {
    private static let times = CatalogHandler.Times(pause: .milliseconds(10), tries: 3, answer: .seconds(300))
    private static let workspace = CatalogSamples.workspaceID
    private static let session = "8F3A1C02-77E4-4B19-9A2B-3C4D5E6F7083"

    /// A handler on a fake agent, with what it reported.
    private final class Run {
        let agent: FakeAgentChannel
        let handler: CatalogHandler
        var actions: [CatalogAction] = []

        init(_ agent: FakeAgentChannel, times: CatalogHandler.Times = CatalogHandlerTests.times) {
            self.agent = agent
            handler = CatalogHandler(agent: agent, build: .tests, times: times, timing: SystemRetryTiming())
            handler.onAction = { [unowned self] in actions.append($0) }
        }

        var connections: Int {
            actions.count { if case .connected = $0 { true } else { false } }
        }

        var replies: [CatalogReply] {
            actions.compactMap { if case .replied(_, let reply) = $0 { reply } else { nil } }
        }

        var events: [CatalogEvent] {
            actions.compactMap { if case .told(_, let event) = $0 { event } else { nil } }
        }
    }

    @Test func connectsAndReportsWhatTheAgentTellsAndAnswers() async {
        let run = Run(FakeAgentChannel(catalog: CatalogSamples.catalog(revision: 3)))

        run.handler.execute(.connect(.thisMac))

        await waitUntil(timeout: .seconds(30)) { run.connections == 1 }

        run.handler.execute(.send(.thisMac, .subscribe(id: 1, since: 0)))

        await waitUntil(timeout: .seconds(30)) { run.replies.count == 1 }

        #expect(run.events == [.snapshot(CatalogSamples.catalog(revision: 3))])
        #expect(run.replies == [.done(id: 1, revision: 3)])

        run.handler.stop()
    }

    /// The agent hands the catalog over: its refusal and its `retiring` are kept back,
    /// and the next agent is connected to.
    @Test func aChangeHandedOverIsNotReportedAndTheNextAgentIsConnectedTo() async {
        let run = Run(FakeAgentChannel())

        run.handler.execute(.connect(.thisMac))
        await waitUntil(timeout: .seconds(30)) { run.connections == 1 }

        run.handler.execute(.send(.thisMac, .create(id: 3, session: Self.session, in: Self.workspace)))
        run.agent.reply(.handingOver(id: 3))
        run.agent.tell(.retiring)
        run.agent.end()

        await waitUntil(timeout: .seconds(30)) { run.connections == 2 }

        #expect(run.replies.isEmpty)
        #expect(run.events.isEmpty)

        run.handler.stop()
    }

    @Test func aConnectionThatEndsWithoutRetiringIsMadeAgain() async {
        let run = Run(FakeAgentChannel())

        run.handler.execute(.connect(.thisMac))
        await waitUntil(timeout: .seconds(30)) { run.connections == 1 }

        run.agent.end()

        await waitUntil(timeout: .seconds(30)) { run.connections == 2 }

        #expect(run.agent.connects == 2)

        run.handler.stop()
    }

    /// An agent that stops answering loses the connection, which is made again.
    @Test func aRequestLeftUnansweredEndsTheConnection() async {
        var times = Self.times

        times.answer = .milliseconds(200)

        let agent = FakeAgentChannel(catalog: CatalogSamples.catalog(revision: 3))
        let run = Run(agent, times: times)

        agent.answersChanges = false
        run.handler.execute(.connect(.thisMac))
        await waitUntil(timeout: .seconds(30)) { run.connections == 1 }

        run.handler.execute(.send(.thisMac, .close(id: 2, workspace: Self.workspace)))

        await waitUntil(timeout: .seconds(30)) { run.connections == 2 }

        #expect(run.agent.connects == 2)

        run.handler.stop()
    }

    @Test func anAgentNotReachedAfterTheTriesIsReportedOnce() async {
        let run = Run(FakeAgentChannel(connections: [.notListening("no socket")]))

        run.handler.execute(.connect(.thisMac))

        await waitUntil(timeout: .seconds(30)) { !run.handler.isConnecting }

        #expect(run.actions == [.unreachable(.thisMac, .notListening("no socket"))])
        #expect(run.agent.connects == Self.times.tries)
    }

    @Test func stoppingEndsTheConnectionAndReportsNothing() async {
        let run = Run(FakeAgentChannel())

        run.handler.execute(.connect(.thisMac))
        await waitUntil(timeout: .seconds(30)) { run.connections == 1 }

        run.handler.stop()

        #expect(!run.agent.isConnected)
        #expect(!run.handler.isConnecting)

        try? await Task.sleep(for: .milliseconds(100))

        #expect(run.connections == 1)
        #expect(run.agent.connects == 1)
    }

    /// What a handler waits and tries with when an app says nothing else: the times
    /// are written out in the one initializer an app makes them with.
    @Test func timesAreThoseOfThisMacsAgentUnlessSaidOtherwise() {
        let times = CatalogHandler.Times()

        #expect(times.pause == .milliseconds(500))
        #expect(times.tries == 30)
        #expect(times.answer == .seconds(30))
        #expect(times.reconnects == .always)
        #expect(times.heartbeat == nil)
        #expect(times.pingAnswer == .seconds(10))
        #expect(times.healthy == .seconds(60))

        #expect(CatalogHandler.Times.remoteMachine == CatalogHandler.Times(tries: 1, reconnects: .never, heartbeat: .seconds(5)))
        #expect(CatalogHandler.Times.remoteMachine.wakeCheck == nil)
        #expect(times.wakeCheck == nil)
        #expect(CatalogHandler.Times.listedMachine.wakeCheck == CatalogHandler.WakeCheck(suspicion: .seconds(1), answer: .seconds(3)))
    }
}
