//
//  RemoteCatalogHandlerTests.swift
//  HangarTests
//

import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// The connection to another Mac's agent against a fake agent: tried once, connected
/// to again by itself only after a hand-over, once in a row, and what it reports
/// names the Mac.
@MainActor
struct RemoteCatalogHandlerTests {
    private static let machine = CatalogMachine.mac("Work")

    private final class Run {
        let agent: FakeAgentChannel
        let handler: CatalogHandler
        var actions: [CatalogAction] = []

        init(_ agent: FakeAgentChannel) {
            var times = CatalogHandler.Times.remoteMac

            times.pause = .milliseconds(10)
            times.answer = .seconds(300)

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

    /// An update on the Mac hands the catalog over: the next agent is connected to
    /// by itself, and the window does not hear of it but as a new connection.
    @Test func aHandOverIsFollowedByOneConnectionMadeByItself() async {
        let run = Run(FakeAgentChannel())

        run.handler.execute(.connect(Self.machine))
        await waitUntil(timeout: .seconds(30)) { run.connections == 1 }

        run.agent.tell(.retiring)
        run.agent.end(.handingOver)
        await waitUntil(timeout: .seconds(30)) { run.connections == 2 }

        #expect(run.unreachable.isEmpty)
        #expect(run.agent.connects == 2)

        run.handler.stop()
    }

    /// A second hand-over in a row, with nothing said on the connection between,
    /// is said: the person asks for the next try.
    @Test func aSecondHandOverInARowIsReported() async {
        let run = Run(FakeAgentChannel())

        run.handler.execute(.connect(Self.machine))
        await waitUntil(timeout: .seconds(30)) { run.connections == 1 }

        run.agent.end(.handingOver)
        await waitUntil(timeout: .seconds(30)) { run.connections == 2 }

        run.agent.end(.handingOver)
        await waitUntil(timeout: .seconds(30)) { !run.handler.isConnecting }

        #expect(run.unreachable == [.handingOver])
        #expect(run.agent.connects == 2)
    }
}
