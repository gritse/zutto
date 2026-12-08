//
//  RemoteCatalogHandlerTests.swift
//  HangarTests
//

import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// The connection to another Mac's agent against a fake agent: tried once, its end
/// reported at once with why (the window decides the next try, `CatalogRetryTests`),
/// kept alive with a `ping`, and what it reports names the Mac.
@MainActor
struct RemoteCatalogHandlerTests {
    private static let machine = CatalogMachine.mac("Work")

    private final class Run {
        let agent: FakeAgentChannel
        let handler: CatalogHandler
        var actions: [CatalogAction] = []

        init(
            _ agent: FakeAgentChannel,
            answer: Duration = .seconds(300),
            heartbeat: Duration? = .seconds(300),
            healthy: Duration = .seconds(300)
        ) {
            var times = CatalogHandler.Times.remoteMac

            times.pause = .milliseconds(10)
            times.answer = answer
            times.heartbeat = heartbeat
            times.pingAnswer = .milliseconds(300)
            times.healthy = healthy

            self.agent = agent
            handler = CatalogHandler(agent: agent, build: .tests, times: times, machine: RemoteCatalogHandlerTests.machine)
            handler.onAction = { [unowned self] in actions.append($0) }
        }

        var connections: Int {
            actions.count { if case .connected = $0 { true } else { false } }
        }

        var unreachable: [CatalogTrouble] {
            actions.compactMap { if case .unreachable(_, let trouble) = $0 { trouble } else { nil } }
        }
    }

    @Test func whatTheAgentTellsNamesTheMac() async {
        let run = Run(FakeAgentChannel(catalog: CatalogSamples.catalog(revision: 3)))

        run.handler.execute(.connect(Self.machine))
        await waitUntil(timeout: .seconds(30)) { run.connections == 1 }

        run.handler.execute(.send(Self.machine, .subscribe(id: 1, since: 0)))
        await waitUntil(timeout: .seconds(30)) { run.actions.count == 3 }

        #expect(run.actions.dropFirst() == [
            .told(Self.machine, .snapshot(CatalogSamples.catalog(revision: 3))),
            .replied(Self.machine, .done(id: 1, revision: 3)),
        ])

        run.handler.stop()
    }

    @Test func aMacNotReachedIsReportedAfterOneTryWithWhy() async {
        let run = Run(FakeAgentChannel(connections: [.notInstalled]))

        run.handler.execute(.connect(Self.machine))
        await waitUntil(timeout: .seconds(30)) { !run.handler.isConnecting }

        #expect(run.actions == [.unreachable(Self.machine, .notInstalled)])
        #expect(run.agent.connects == 1)
    }

    /// `ssh` failed, or the agent ended: said at once, not tried again by itself.
    @Test func aConnectionThatEndsOtherwiseIsReportedWithWhyAndNotMadeAgain() async {
        let run = Run(FakeAgentChannel())

        run.handler.execute(.connect(Self.machine))
        await waitUntil(timeout: .seconds(30)) { run.connections == 1 }

        run.agent.end(.notReached("Connection reset by peer"))
        await waitUntil(timeout: .seconds(30)) { !run.handler.isConnecting }

        #expect(run.unreachable == [.notReached("Connection reset by peer")])
        #expect(run.agent.connects == 1)
    }

    /// An update on the Mac hands the catalog over: said at once, for the window to
    /// connect to the next agent a moment later.
    @Test func aHandOverIsReportedAtOnce() async {
        let run = Run(FakeAgentChannel())

        run.handler.execute(.connect(Self.machine))
        await waitUntil(timeout: .seconds(30)) { run.connections == 1 }

        run.agent.tell(.retiring)
        run.agent.end()
        await waitUntil(timeout: .seconds(30)) { !run.handler.isConnecting }

        #expect(run.unreachable == [.handingOver])
        #expect(run.agent.connects == 1)
    }

    /// A `connect` that meets a hand-over before the agent's `hello` (75, 76) is a
    /// hand-over too.
    @Test func aHandOverMetAtHelloIsReportedAsOne() async {
        let run = Run(FakeAgentChannel(connections: [.handingOver]))

        run.handler.execute(.connect(Self.machine))
        await waitUntil(timeout: .seconds(30)) { !run.handler.isConnecting }

        #expect(run.unreachable == [.handingOver])
    }

    /// A connection that says nothing for a while is sent a `ping`, whose reply is
    /// nobody else's business.
    @Test func aQuietConnectionIsPingedAndItsReplyIsKept() async {
        let run = Run(FakeAgentChannel(catalog: CatalogSamples.catalog(revision: 3)), heartbeat: .milliseconds(50))

        run.handler.execute(.connect(Self.machine))
        await waitUntil(timeout: .seconds(30)) { run.agent.sent.count { $0.ask == CatalogRequest.pingWord } >= 2 }

        #expect(run.agent.sent.allSatisfy { $0 == .ping(id: CatalogHandler.pingID) })
        #expect(run.actions == [.connected(Self.machine, seed: run.handler.seed, build: .tests)])
        #expect(run.handler.isConnecting)

        run.handler.stop()
    }

    /// A network that went says nothing: the `ping` left unanswered gives the
    /// connection up, as one that stopped answering.
    @Test func aPingLeftUnansweredGivesTheConnectionUp() async {
        let agent = FakeAgentChannel(catalog: CatalogSamples.catalog(revision: 3))
        let run = Run(agent, heartbeat: .milliseconds(50))

        agent.answersPings = false
        run.handler.execute(.connect(Self.machine))
        await waitUntil(timeout: .seconds(30)) { !run.handler.isConnecting }

        #expect(run.unreachable == [.noReply])
        #expect(agent.sent == [.ping(id: CatalogHandler.pingID)])
    }

    /// A connection that stayed a while lets the window count its tries anew.
    @Test func aConnectionThatStaysIsSaidToHaveStayed() async {
        let run = Run(FakeAgentChannel(), healthy: .milliseconds(50))

        run.handler.execute(.connect(Self.machine))
        await waitUntil(timeout: .seconds(30)) { run.actions.count == 2 }

        #expect(run.actions.last == .stayedConnected(Self.machine))

        run.handler.stop()
    }

    /// The handler gave a connection up for a request left unanswered: it says so,
    /// whatever `ssh` said of the end after it.
    @Test func aConnectionGivenUpForNoReplySaysSo() async {
        let agent = FakeAgentChannel(catalog: CatalogSamples.catalog(revision: 3))
        let run = Run(agent, answer: .milliseconds(200))

        agent.answersChanges = false
        run.handler.execute(.connect(Self.machine))
        await waitUntil(timeout: .seconds(30)) { run.connections == 1 }

        run.handler.execute(.send(Self.machine, .close(id: 2, workspace: CatalogSamples.workspaceID)))
        await waitUntil(timeout: .seconds(30)) { !run.handler.isConnecting }

        #expect(run.unreachable == [.noReply])
    }
}
