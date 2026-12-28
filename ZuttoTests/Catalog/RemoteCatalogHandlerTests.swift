//
//  RemoteCatalogHandlerTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The connection to another Mac's agent against a fake agent: tried once, its end
/// reported at once with why (the window decides the next try, `CatalogRetryTests`),
/// kept alive with a `ping`, and what it reports names the Mac.
@MainActor
struct RemoteCatalogHandlerTests {
    private static let machine = CatalogMachine.machine("Work")

    private final class Run {
        let agent: FakeAgentChannel
        let timing = FakeRetryTiming()
        let handler: CatalogHandler
        var actions: [CatalogAction] = []

        init(_ agent: FakeAgentChannel) {
            var times = CatalogHandler.Times.remoteMachine

            times.pause = .milliseconds(10)

            self.agent = agent
            handler = CatalogHandler(agent: agent, build: .tests, times: times, timing: timing, machine: RemoteCatalogHandlerTests.machine)
            handler.onAction = { [unowned self] in actions.append($0) }
        }

        /// Moves the time on, once the watches of the connection wait.
        func pass(_ time: Duration, waiting: Int = 2) async {
            await waitUntil(timeout: .seconds(30)) { self.timing.waiting == waiting }

            timing.elapse(time)
        }

        var pings: Int {
            agent.sent.count { $0 == .ping(id: CatalogHandler.pingID) }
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
        let run = Run(FakeAgentChannel(catalog: CatalogSamples.catalog(revision: 3)))

        run.handler.execute(.connect(Self.machine))
        await waitUntil(timeout: .seconds(30)) { run.connections == 1 }

        await run.pass(.seconds(4))

        #expect(run.pings == 0)

        await run.pass(.seconds(2))
        await waitUntil(timeout: .seconds(30)) { run.pings == 1 }

        #expect(run.actions == [.connected(Self.machine, seed: run.handler.seed, build: .tests)])
        #expect(run.handler.isConnecting)

        run.handler.stop()
    }

    /// A network that went says nothing: the `ping` left unanswered gives the
    /// connection up, as one that stopped answering.
    @Test func aPingLeftUnansweredGivesTheConnectionUp() async {
        let agent = FakeAgentChannel(catalog: CatalogSamples.catalog(revision: 3))
        let run = Run(agent)

        agent.answersPings = false
        run.handler.execute(.connect(Self.machine))
        await waitUntil(timeout: .seconds(30)) { run.connections == 1 }

        await run.pass(.seconds(6))
        await waitUntil(timeout: .seconds(30)) { run.pings == 1 }
        await run.pass(.seconds(11))
        await waitUntil(timeout: .seconds(30)) { !run.handler.isConnecting }

        #expect(run.unreachable == [.noReply])
        #expect(agent.sent == [.ping(id: CatalogHandler.pingID)])
    }

    /// The answer waits behind a terminal's output on a slow line: while that arrives, the
    /// connection lives. Once nothing does, it is given up as ever, and after a minute
    /// whatever arrives, as the agent may be silent beside a terminal that is not.
    @Test(arguments: [true, false])
    func aLateAnswerGivesNothingUpWhileOtherThingsArrive(fallsSilent: Bool) async {
        let agent = FakeAgentChannel(catalog: CatalogSamples.catalog(revision: 3))
        let run = Run(agent)

        agent.answersPings = false
        run.handler.execute(.connect(Self.machine))
        await waitUntil(timeout: .seconds(30)) { run.connections == 1 }

        await run.pass(.seconds(6))
        await waitUntil(timeout: .seconds(30)) { run.pings == 1 }

        for _ in 0..<9 {
            agent.heard = run.timing.now + .seconds(6)
            await run.pass(.seconds(6))
            await waitUntil(timeout: .seconds(30)) { run.timing.waiting == 2 }
            #expect(run.handler.isConnecting)
        }

        if !fallsSilent {
            agent.heard = run.timing.now + .seconds(11)
        }

        await run.pass(.seconds(11))
        await waitUntil(timeout: .seconds(30)) { !run.handler.isConnecting }

        #expect(run.unreachable == [.noReply])
    }

    /// A `ping` behind a `create` would wait for it: none goes while a request is on
    /// its way, which has a limit of its own.
    @Test func noPingGoesWhileARequestIsOnItsWay() async {
        let agent = FakeAgentChannel(catalog: CatalogSamples.catalog(revision: 3))
        let run = Run(agent)

        agent.answersChanges = false
        run.handler.execute(.connect(Self.machine))
        await waitUntil(timeout: .seconds(30)) { run.connections == 1 }

        run.handler.execute(.send(Self.machine, .create(id: 2, session: CatalogSamples.sessionID, in: CatalogSamples.workspaceID)))
        await run.pass(.seconds(6))
        await run.pass(.seconds(6))

        #expect(run.pings == 0)
        #expect(run.handler.isConnecting)

        // Its own limit gives it up.
        await run.pass(.seconds(30))
        await waitUntil(timeout: .seconds(30)) { !run.handler.isConnecting }

        #expect(run.unreachable == [.noReply])
    }

    /// A connection that stayed a while lets the window count its tries anew.
    @Test func aConnectionThatStaysIsSaidToHaveStayed() async {
        let run = Run(FakeAgentChannel(catalog: CatalogSamples.catalog(revision: 3)))

        run.handler.execute(.connect(Self.machine))
        await waitUntil(timeout: .seconds(30)) { run.connections == 1 }

        await run.pass(.seconds(61))
        await waitUntil(timeout: .seconds(30)) { run.actions.contains(.stayedConnected(Self.machine)) }

        run.handler.stop()
    }

    /// Stopped, a connection says nothing more, not even that it stayed.
    @Test func aStoppedConnectionSaysNothingMore() async {
        let run = Run(FakeAgentChannel(catalog: CatalogSamples.catalog(revision: 3)))

        run.handler.execute(.connect(Self.machine))
        await waitUntil(timeout: .seconds(30)) { run.connections == 1 }
        await waitUntil(timeout: .seconds(30)) { run.timing.waiting == 2 }

        run.handler.stop()
        await waitUntil(timeout: .seconds(30)) { run.timing.waiting == 0 }

        run.timing.elapse(.seconds(61))
        try? await Task.sleep(for: .milliseconds(100))

        #expect(run.actions == [.connected(Self.machine, seed: run.handler.seed, build: .tests)])
    }

    /// A connection made after the handler was stopped is ended, and said nowhere.
    @Test func aConnectionMadeAfterStopIsEndedUnsaid() async {
        let agent = FakeAgentChannel(catalog: CatalogSamples.catalog(revision: 3))
        let run = Run(agent)

        agent.waitsToConnect = true
        run.handler.execute(.connect(Self.machine))
        await waitUntil(timeout: .seconds(30)) { agent.connects == 1 }

        run.handler.stop()
        agent.letConnect()
        try? await Task.sleep(for: .milliseconds(100))

        #expect(run.actions.isEmpty)
        #expect(!agent.isConnected)
    }

    /// The handler gave a connection up for a request left unanswered: it says so,
    /// whatever `ssh` said of the end after it.
    @Test func aConnectionGivenUpForNoReplySaysSo() async {
        let agent = FakeAgentChannel(catalog: CatalogSamples.catalog(revision: 3))
        let run = Run(agent)

        agent.answersChanges = false
        run.handler.execute(.connect(Self.machine))
        await waitUntil(timeout: .seconds(30)) { run.connections == 1 }

        run.handler.execute(.send(Self.machine, .close(id: 2, workspace: CatalogSamples.workspaceID)))
        await run.pass(.seconds(31))
        await waitUntil(timeout: .seconds(30)) { !run.handler.isConnecting }

        #expect(run.unreachable == [.noReply])
    }
}
