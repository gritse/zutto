//
//  CatalogServingTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The asks on the agent's socket, served in the test's own process
/// (`ServedCatalog`). The hello is in `CatalogHelloTests`, the daemon's start in
/// `CatalogStartTests`, and subscribing in `CatalogSubscribingTests`.
@Suite(.serialized)
@MainActor
struct CatalogServingTests {
    nonisolated private static let workspace = "0C1D2E3F-0000-4000-8000-000000000001"

    private static func create(id: Int) -> CatalogRequest {
        .create(id: id, CatalogWorkspace(id: workspace, number: 1))
    }

    @Test func askThatIsNotKnownGets64AndTheConnectionGoesOn() async throws {
        let daemon = try ServedCatalog()
        let peer = try await daemon.peer()

        #expect(await peer.ask(CatalogRequest(ask: "fly", id: 4))?.status == SessionExitStatus.usage)
        #expect(await peer.ask(.ping(id: 6)) == .done(id: 6, revision: 0))

        await daemon.end()
    }

    @Test func lineThatIsNoRequestIsRefusedAndTheConnectionGoesOn() async throws {
        let daemon = try ServedCatalog()
        let peer = try await daemon.peer()

        peer.send(line: "[1,2]")

        #expect(await peer.ask(.ping(id: 1))?.status == SessionExitStatus.done)
        #expect(peer.replies.map(\.status) == [nil, SessionExitStatus.usage, SessionExitStatus.done])

        await daemon.end()
    }

    /// A new session is in the catalog, written and told, before its holder is
    /// asked for, and is answered for once the holder listens; its close ends it.
    @Test func sessionIsCommittedBeforeItsHolderStartsAndItsCloseEndsIt() async throws {
        let daemon = try ServedCatalog()
        let holding = try #require(daemon.fakeHolding)
        let peer = try await daemon.peer()
        let session = "8F3A1C02-0000-4000-8000-000000000001"
        let socket = daemon.folder.url.path + "/" + session

        _ = await peer.ask(.subscribe(id: 1, since: 0))
        _ = await peer.ask(Self.create(id: 2))

        #expect(await peer.ask(.create(id: 3, session: session, in: Self.workspace)) == .done(id: 3, revision: 2))
        #expect(holding.started == [socket])
        #expect(peer.events.last?.event == CatalogEvent.sessionAddedWord)
        #expect(try CatalogFile(place: daemon.place).read().session(session)?.state == .running)

        #expect(await peer.ask(.close(id: 4, session: session)) == .done(id: 4, revision: 3))
        #expect(holding.ended == [socket])
        #expect(daemon.kept.sessions.isEmpty)

        await daemon.end()
    }

    /// A holder that does not start asks for a look; when the look ends the
    /// session, the request is answered with why, after the event.
    @Test func holderThatDoesNotStartIsAnsweredWithItsStatusOnceTheSessionEnded() async throws {
        let daemon = try ServedCatalog()
        let holding = try #require(daemon.fakeHolding)
        let peer = try await daemon.peer()
        let session = "8F3A1C02-0000-4000-8000-000000000001"

        holding.outcome = .failed(SessionExitStatus.noAnswer, "the session did not listen in time")
        holding.whenChanged = {
            var changed = daemon.kept

            if let ended = changed.end(session: session) {
                _ = daemon.catalog.keeper.commit(changed, events: [ended])
            }
        }

        _ = await peer.ask(.subscribe(id: 1, since: 0))
        _ = await peer.ask(Self.create(id: 2))

        let reply = await peer.ask(.create(id: 3, session: session, in: Self.workspace))

        #expect(reply?.status == SessionExitStatus.noAnswer)
        #expect(peer.events.map(\.event).suffix(2) == [CatalogEvent.sessionAddedWord, CatalogEvent.sessionEndedWord])

        await daemon.end()
    }

    /// A session that the look leaves running, as one a holder serves after all,
    /// is answered as done.
    @Test func holderThatDoesNotStartWhileOneServesTheSessionIsAnsweredAsDone() async throws {
        let daemon = try ServedCatalog()
        let holding = try #require(daemon.fakeHolding)
        let peer = try await daemon.peer()

        holding.outcome = .failed(SessionExitStatus.listensAlready, "a holder serves it already")
        _ = await peer.ask(Self.create(id: 1))

        let reply = await peer.ask(.create(id: 2, session: "8F3A1C02-0000-4000-8000-000000000001", in: Self.workspace))

        #expect(reply == .done(id: 2, revision: 2))

        await daemon.end()
    }

    /// While a `create` waits for its holder, another connection's change is made
    /// and answered; the subscriber is told both in the order they were made.
    @Test func otherConnectionsChangeIsAnsweredWhileACreateWaitsForItsHolder() async throws {
        let daemon = try ServedCatalog()
        let holding = try #require(daemon.fakeHolding)
        let asker = try await daemon.peer()
        let other = try await daemon.peer()
        let session = "8F3A1C02-0000-4000-8000-000000000001"

        _ = await other.ask(.subscribe(id: 1, since: 0))
        _ = await other.ask(Self.create(id: 2))
        holding.holdsStarts = true
        asker.send(.create(id: 1, session: session, in: Self.workspace))

        await waitUntil(timeout: .seconds(20)) { holding.startsWaiting == 1 }

        #expect(await other.ask(.rename(id: 3, workspace: Self.workspace, to: "Web")) == .done(id: 3, revision: 3))
        #expect(asker.replies.count == 1)

        holding.releaseStarts()

        #expect(await asker.ask(.ping(id: 2)) == .done(id: 2, revision: 3))
        #expect(asker.replies.map(\.id) == [nil, 1, 2])
        #expect(other.events.compactMap(\.revision).suffix(2) == [2, 3])
        #expect(other.events.map(\.event).suffix(2) == [CatalogEvent.sessionAddedWord, CatalogEvent.workspaceChangedWord])

        await daemon.end()
    }

    /// A restart of a session that runs is done with no event and no holder.
    @Test func restartOfARunningSessionStartsNoHolder() async throws {
        let daemon = try ServedCatalog()
        let holding = try #require(daemon.fakeHolding)
        let peer = try await daemon.peer()
        let session = "8F3A1C02-0000-4000-8000-000000000001"

        _ = await peer.ask(Self.create(id: 1))
        _ = await peer.ask(.create(id: 2, session: session, in: Self.workspace))

        #expect(await peer.ask(.restart(id: 3, session: session)) == .done(id: 3, revision: 2))
        #expect(holding.started.count == 1)

        await daemon.end()
    }

    @Test func listAnswersWithTheWholeCatalog() async throws {
        let daemon = try ServedCatalog()
        let peer = try await daemon.peer()

        _ = await peer.ask(Self.create(id: 1))

        #expect(await peer.ask(.list(id: 2)) == .list(id: 2, daemon.kept))
        #expect(daemon.kept.workspaces.map(\.id) == [Self.workspace])

        await daemon.end()
    }

    /// A change the file did not take is not made, and nobody is told of it; the
    /// next one is made as if it had never been asked.
    @Test(.enabled(if: getuid() != 0, "root writes into a folder it may not"))
    func changeThatCannotBeWrittenIsNotMade() async throws {
        let daemon = try ServedCatalog()
        let peer = try await daemon.peer()

        _ = await peer.ask(.subscribe(id: 1, since: 0))

        chmod(daemon.place.folder, 0o500)

        defer {
            chmod(daemon.place.folder, 0o700)
        }

        #expect(await peer.ask(Self.create(id: 2)) == .cannotWrite(id: 2))
        #expect(daemon.kept.revision == 0)
        #expect(peer.events.map(\.event) == [CatalogEvent.snapshotWord, CatalogEvent.factsWord])

        chmod(daemon.place.folder, 0o700)

        #expect(await peer.ask(Self.create(id: 3)) == .done(id: 3, revision: 1))
        #expect(peer.events.last?.revision == 1)

        await daemon.end()
    }

    /// Only a few connections are served at once: one more is closed at once.
    @Test func connectionOverTheMostIsClosedAtOnce() async throws {
        let daemon = try ServedCatalog(limits: CatalogServingLimits(helloTime: .seconds(60), connections: 2))
        let first = try await daemon.peer()
        let second = try await daemon.peer()
        let third = try CatalogPeer(socket: daemon.agentSocket)

        await waitUntil(timeout: .seconds(60)) { third.hasEnded }

        #expect(third.hasEnded)
        #expect(third.lines.isEmpty)
        #expect(await first.ask(.ping(id: 1))?.status == SessionExitStatus.done)
        #expect(await second.ask(.ping(id: 1))?.status == SessionExitStatus.done)

        await daemon.end()
    }
}
