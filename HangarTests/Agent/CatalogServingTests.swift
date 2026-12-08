//
//  CatalogServingTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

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
        #expect(await peer.ask(.restart(id: 5, session: "8F3A1C02-0000-4000-8000-000000000001"))?.status == SessionExitStatus.usage)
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

    /// Sessions come with holders: until then a change that names one is not known.
    @Test func changeThatNamesASessionIsRefused() async throws {
        let daemon = try ServedCatalog()
        let peer = try await daemon.peer()

        _ = await peer.ask(Self.create(id: 1))

        let reply = await peer.ask(.create(id: 2, session: "8F3A1C02-0000-4000-8000-000000000001", in: Self.workspace))

        #expect(reply?.status == SessionExitStatus.usage)
        #expect(daemon.kept.sessions.isEmpty)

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
    @Test func changeThatCannotBeWrittenIsNotMade() async throws {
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
