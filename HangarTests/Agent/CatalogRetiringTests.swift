//
//  CatalogRetiringTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// An agent hands the catalog over to a newer one that asks with `retire`, served in
/// the test's own process with holders that start nothing (`FakeHolding`): never to
/// an older or an equal one; a change asked before is answered first, one asked
/// after is refused; subscribers are told `retiring`; the lock is let go and the
/// daemon ends with 0. The served agent's build number is 7.
@Suite(.serialized)
@MainActor
struct CatalogRetiringTests {
    private static let workspace = CatalogWorkspace(id: "0C1D2E3F-0000-4000-8000-000000000001", number: 1)

    @Test(arguments: [7, 6, nil])
    func olderOrEqualAgentIsRefusedAndTheCatalogStaysServed(agent: Int?) async throws {
        let served = try ServedCatalog()
        let peer = try await served.peer()
        var retire = CatalogRequest(ask: CatalogRequest.retireWord, id: 1)

        retire.agent = agent

        #expect(await peer.ask(retire)?.status == CatalogReply.notApplicableStatus)
        #expect(await peer.ask(.create(id: 2, Self.workspace))?.status == SessionExitStatus.done)
        #expect(throws: CatalogLock.Failure.held) { try CatalogLock.take(at: served.place.lock) }

        await served.end()
    }

    /// A session being created when the newer agent asks is answered first, and its
    /// holder is started: no holder is without its session. A change asked during
    /// the hand-over is refused, to be asked again of the newer one.
    @Test func createUnderWayIsAnsweredBeforeTheHandOverAndLaterChangesAreRefused() async throws {
        let served = try ServedCatalog()
        let holding = try #require(served.fakeHolding)
        let asker = try await served.peer()
        let subscriber = try await served.peer()
        let newer = try await served.peer()
        let late = try await served.peer()
        let session = UUID().uuidString

        _ = await subscriber.ask(.subscribe(id: 1, since: 0))
        #expect(await asker.ask(.create(id: 1, Self.workspace))?.status == SessionExitStatus.done)

        holding.holdsStarts = true
        asker.send(.create(id: 2, session: session, in: Self.workspace.id))

        await waitUntil(timeout: .seconds(30)) { holding.startsWaiting == 1 }

        newer.send(.retire(id: 1, agent: 8))

        await waitUntil(timeout: .seconds(30)) { served.catalog.keeper.isClosed }

        #expect(await late.ask(.rename(id: 1, workspace: Self.workspace.id, to: "late"))?.status == CatalogReply.handingOverStatus)
        #expect(!newer.replies.contains { $0.id == 1 })

        holding.releaseStarts()

        await waitUntil(timeout: .seconds(30)) {
            newer.replies.contains { $0.id == 1 } && asker.replies.contains { $0.id == 2 }
        }

        #expect(newer.replies.last { $0.id == 1 }?.status == SessionExitStatus.done)
        #expect(asker.replies.last { $0.id == 2 }?.status == SessionExitStatus.done)
        #expect(served.kept.session(session)?.state == .running)
        #expect(holding.started.last == served.kept.session(session)?.socket)

        await waitUntil(timeout: .seconds(30)) { subscriber.hasEnded }

        #expect(subscriber.events.last?.event == CatalogEvent.retiringWord)
        #expect(await served.exitStatus() == EX_OK)
        #expect(!FileManager.default.fileExists(atPath: served.agentSocket))

        let lock = try CatalogLock.take(at: served.place.lock)

        lock.release()
    }
}
