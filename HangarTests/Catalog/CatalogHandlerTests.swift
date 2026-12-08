//
//  CatalogHandlerTests.swift
//  HangarTests
//

import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

@MainActor
struct CatalogHandlerTests {
    private static let times = CatalogHandler.Times(pause: .milliseconds(10), tries: 3, reattach: .milliseconds(10))
    private static let workspace = CatalogSamples.workspaceID
    private static let session = "8F3A1C02-77E4-4B19-9A2B-3C4D5E6F7083"

    /// A handler on a fake agent, with what it reported.
    private final class Run {
        let agent: FakeAgentChannel
        let handler: CatalogHandler
        var actions: [CatalogAction] = []

        init(_ agent: FakeAgentChannel) {
            self.agent = agent
            handler = CatalogHandler(agent: agent, build: .tests, times: CatalogHandlerTests.times)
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
    }

    @Test func aReplyIsMatchedByItsIdAndNotSentAgain() async {
        let run = Run(FakeAgentChannel(catalog: CatalogSamples.catalog(revision: 3)))
        let create = CatalogRequest.create(id: 5, session: Self.session, in: Self.workspace)

        run.handler.execute(.connect(.thisMac))
        await waitUntil(timeout: .seconds(30)) { run.connections == 1 }

        run.handler.execute(.send(.thisMac, create))
        await waitUntil(timeout: .seconds(30)) { run.replies.count == 1 }

        run.agent.end()
        await waitUntil(timeout: .seconds(30)) { run.connections == 2 }

        #expect(run.replies.map(\.id) == [5])
        #expect(run.agent.sent == [create])
    }

    @Test func aChangeHandedOverIsSentAgainWithTheSameIdToTheNextAgent() async {
        let run = Run(FakeAgentChannel())
        let create = CatalogRequest.create(id: 3, session: Self.session, in: Self.workspace)

        run.handler.execute(.connect(.thisMac))
        await waitUntil(timeout: .seconds(30)) { run.connections == 1 }

        run.handler.execute(.send(.thisMac, create))
        run.agent.reply(.handingOver(id: 3))
        run.agent.tell(.retiring)
        run.agent.end()

        await waitUntil(timeout: .seconds(30)) { run.agent.sent.count == 2 }

        #expect(run.agent.sent == [create, create])
        #expect(run.connections == 2)
        #expect(run.replies.isEmpty)
        #expect(run.events.isEmpty)
    }

    @Test func aConnectionThatEndsWithoutRetiringIsTakenForAHandOver() async {
        let run = Run(FakeAgentChannel())
        let close = CatalogRequest.close(id: 4, workspace: Self.workspace)

        run.handler.execute(.connect(.thisMac))
        await waitUntil(timeout: .seconds(30)) { run.connections == 1 }

        run.handler.execute(.send(.thisMac, close))
        run.agent.end()

        await waitUntil(timeout: .seconds(30)) { run.agent.sent.count == 2 }

        #expect(run.agent.sent == [close, close])
    }

    @Test func aSubscribeIsNotSentAgain() async {
        let run = Run(FakeAgentChannel())

        run.handler.execute(.connect(.thisMac))
        await waitUntil(timeout: .seconds(30)) { run.connections == 1 }

        run.handler.execute(.send(.thisMac, .subscribe(id: 1, since: 0)))
        run.agent.end()

        await waitUntil(timeout: .seconds(30)) { run.connections == 2 }

        #expect(run.agent.sent == [.subscribe(id: 1, since: 0)])
    }

    @Test func anAgentNotReachedAfterTheTriesIsReportedOnceAndWhatWasAskedIsGivenUp() async {
        let run = Run(FakeAgentChannel(connections: [.notReached(reason: "no socket")]))

        run.handler.execute(.send(.thisMac, .close(id: 2, workspace: Self.workspace)))
        run.handler.execute(.connect(.thisMac))

        await waitUntil(timeout: .seconds(30)) { !run.handler.isConnecting }

        #expect(run.actions == [.unreachable(.thisMac, message: "nobody listens on its socket (no socket)")])
        #expect(run.agent.connects == Self.times.tries)

        run.agent.connections = [nil]
        run.handler.execute(.connect(.thisMac))

        await waitUntil(timeout: .seconds(30)) { run.connections == 1 }

        #expect(run.agent.sent == [])
    }

    @Test func aTabIsAttachedAgainAMomentLater() async {
        let run = Run(FakeAgentChannel())
        var reattached: [WorkspaceTab.ID] = []

        run.handler.onReattach = { reattached.append($0) }
        run.handler.reattachLater(tabID(1, 2))

        await waitUntil(timeout: .seconds(30)) { !reattached.isEmpty }

        #expect(reattached == [tabID(1, 2)])
    }
}
