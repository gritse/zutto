//
//  CatalogServingTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// The catalog as the daemon serves it on the agent's socket, in the test's own
/// process (`ServedCatalog`): the hello, the asks, the lock, the file, and the
/// per-build socket that still answers one line as before. Subscribing is in
/// `CatalogSubscribingTests`.
@Suite(.serialized)
@MainActor
struct CatalogServingTests {
    nonisolated private static let workspace = "0C1D2E3F-0000-4000-8000-000000000001"

    private static func create(id: Int, _ workspace: String = workspace, name: String? = nil) -> CatalogRequest {
        .create(id: id, CatalogWorkspace(id: workspace, number: 1, name: name))
    }

    @Test func helloSaysTheVersionsTheAgentAndItsCatalog() async throws {
        let daemon = try ServedCatalog()
        let peer = try CatalogPeer(socket: daemon.agentSocket)

        #expect(await peer.hello() == ServedCatalog.hello(catalog: daemon.kept.id))

        await daemon.end()
    }

    /// The first line on the agent's socket is `hello` with a version: what else
    /// comes is refused, and the connection is closed.
    @Test(arguments: ["{\"ask\":\"list\",\"id\":1}", "{\"ask\":\"hello\"}", "not json"])
    func firstLineThatIsNoHelloWithAVersionIsRefusedAndTheConnectionClosed(line: String) async throws {
        let daemon = try ServedCatalog()
        let peer = try CatalogPeer(socket: daemon.agentSocket)

        peer.send(line: line)

        await waitUntil(timeout: .seconds(60)) { peer.hasEnded }

        #expect(peer.replies.map(\.status) == [SessionExitStatus.usage])
        #expect(peer.hasEnded)

        await daemon.end()
    }

    @Test func helloWithNoVersionInCommonIsAnsweredWithTheAgentsAndClosed() async throws {
        let daemon = try ServedCatalog()
        let peer = try CatalogPeer(socket: daemon.agentSocket)

        peer.send(line: "{\"ask\":\"hello\",\"min_version\":9,\"version\":9}")

        await waitUntil(timeout: .seconds(60)) { peer.hasEnded }

        #expect(peer.replies.first?.status == SessionExitStatus.usage)
        #expect(peer.replies.first?.catalog == .current)
        #expect(peer.hasEnded)

        await daemon.end()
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

    /// A line before the hello has the per-build socket's limit; after it, a long
    /// one is taken.
    @Test func longLineIsTakenAfterTheHelloAndRefusedBeforeIt() async throws {
        let daemon = try ServedCatalog()
        let peer = try await daemon.peer()

        peer.send(line: "{\"ask\":\"ping\",\"id\":1,\"pad\":\"" + String(repeating: "p", count: 2 * DaemonLine.maxLength) + "\"}")

        await waitUntil(timeout: .seconds(60)) { peer.replies.count == 2 || peer.hasEnded }

        #expect(peer.replies.last == .done(id: 1, revision: 0))

        let early = try CatalogPeer(socket: daemon.agentSocket)

        early.send(line: String(repeating: "a", count: DaemonLine.maxLength + 1))

        await waitUntil(timeout: .seconds(60)) { early.hasEnded }

        #expect(early.replies.map(\.status) == [SessionExitStatus.usage])

        await daemon.end()
    }

    /// One agent keeps the catalog: a second finds the lock held and serves nothing.
    @Test func secondDaemonFindsTheLockHeldAndServesNothing() async throws {
        let daemon = try ServedCatalog()
        let second = daemon.folder.url.path + "/b"
        let opening = DaemonCatalog.open(daemon.place, socket: second, log: .none) { ServedCatalog.hello(catalog: $0) }

        guard case .held = opening else {
            Issue.record("a second daemon serves the catalog: \(opening)")

            return
        }

        #expect(!FileManager.default.fileExists(atPath: second))
        #expect(SessionDaemon.Status.catalogKept == 0)

        await daemon.end()
    }

    @Test func catalogOutlivesTheDaemonWithItsIdAndRevision() async throws {
        let first = try ServedCatalog()
        let peer = try await first.peer()

        _ = await peer.ask(Self.create(id: 1))
        _ = await peer.ask(.rename(id: 2, workspace: Self.workspace, to: "Web"))

        let before = first.kept

        await first.end()

        let second = try ServedCatalog(in: first.folder)
        let again = try await second.peer()

        #expect(await again.ask(.list(id: 1)) == .list(id: 1, before))
        #expect(before.revision == 2)

        await second.end()
    }

    /// A change the file did not take is not made, and nobody is told of it.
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
        #expect(peer.events.map(\.event) == [CatalogEvent.snapshotWord])

        await daemon.end()
    }

    /// Local relay tabs ask the per-build socket as before, one line each way.
    @Test func perBuildSocketStillAnswersHelloSessionsAndStart() async throws {
        let daemon = try ServedCatalog()

        #expect(try await daemon.connection.hello().pid == 77)
        #expect(try await daemon.connection.sessions() == 0)
        #expect(try await daemon.connection.start(socket: "/t/hangar/one") == 4321)
        #expect(daemon.started == ["/t/hangar/one"])

        await daemon.end()
    }
}
