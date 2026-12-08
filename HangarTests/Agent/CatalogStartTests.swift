//
//  CatalogStartTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// How a daemon comes to keep the catalog: the lock, the file across a restart,
/// what it does without a catalog it can read, and its per-build socket, which
/// answers one line as before. In the test's own process (`ServedCatalog`), and as
/// the real program where it ends or does not serve.
@Suite(.serialized)
@MainActor
struct CatalogStartTests {
    private static let workspace = CatalogWorkspace(id: "0C1D2E3F-0000-4000-8000-000000000001", number: 1)

    /// One agent keeps the catalog: a second finds the lock held and serves nothing.
    @Test func secondDaemonFindsTheLockHeldAndServesNothing() async throws {
        let daemon = try ServedCatalog()
        let second = daemon.folder.url.path + "/b"
        let opening = DaemonCatalog.open(daemon.place, socket: second, hello: ServedCatalog.hello(catalog: ""), holding: FakeHolding(), log: .none)

        guard case .held = opening else {
            Issue.record("a second daemon serves the catalog: \(opening)")

            return
        }

        #expect(!FileManager.default.fileExists(atPath: second))

        await daemon.end()
    }

    /// The real program does not listen; nobody says on the agent's socket that it
    /// keeps the catalog, so it ends with a status that is not 0, for the system to
    /// start it again (0 is for an agent that said it is as new or newer,
    /// `CatalogHandoverTests`).
    @Test func programThatFindsTheLockHeldAndNobodyToAskIsStartedAgain() async throws {
        let folder = try TemporaryFolder()
        let lock = try CatalogLock.take(at: CatalogPlace(folder: folder.url.path).lock)

        try await SessionSandbox.run { sandbox in
            let socket = sandbox.newSocket()
            let run = try await sandbox.runAgent([DaemonProgram.daemonWord, DaemonProgram.socketOption, socket, DaemonProgram.catalogOption, folder.url.path])

            #expect(run.status == SessionDaemon.Status.notTakenOver)
            #expect(!FileManager.default.fileExists(atPath: socket))
        }

        withExtendedLifetime(lock) {}
    }

    /// A catalog it cannot read is never written over: the daemon lets the lock go
    /// and serves its per-build socket alone.
    @Test func programWithACatalogItCannotReadServesItsOwnSocketAlone() async throws {
        let folder = try TemporaryFolder()
        let place = CatalogPlace(folder: folder.url.path)

        try Data("not a catalog".utf8).write(to: URL(fileURLWithPath: place.file))

        try await SessionSandbox.run { sandbox in
            let daemon = try await sandbox.startDaemon(catalog: place.folder)

            #expect(try await daemon.connection.hello().pid == daemon.pid)
            #expect(!FileManager.default.fileExists(atPath: AgentSocket.path(besideDaemon: daemon.socket)))
            #expect((try? CatalogLock.take(at: place.lock)) != nil)
        }

        #expect(try String(contentsOfFile: place.file, encoding: .utf8) == "not a catalog")
    }

    /// A restart finds the catalog as it was, and does not write it again: the one
    /// before it stays the file's last.
    @Test func catalogOutlivesTheDaemonWithItsIdAndRevision() async throws {
        let first = try ServedCatalog()
        let peer = try await first.peer()

        #expect(first.catalog.keeper.startedWithoutFile)

        _ = await peer.ask(.create(id: 1, Self.workspace))
        _ = await peer.ask(.rename(id: 2, workspace: Self.workspace.id, to: "Web"))

        let before = first.kept
        let old = try Data(contentsOf: URL(fileURLWithPath: first.place.file + ".old"))

        await first.end()

        let second = try ServedCatalog(in: first.folder)
        let again = try await second.peer()

        #expect(!second.catalog.keeper.startedWithoutFile)
        #expect(await again.ask(.list(id: 1)) == .list(id: 1, before))
        #expect(before.revision == 2)
        #expect(try Data(contentsOf: URL(fileURLWithPath: first.place.file + ".old")) == old)

        await second.end()
    }

    /// The per-build socket answers its three words beside the catalog, one line
    /// each way, `start` as the daemon's work says (`PerBuildStartTests` for the
    /// agent's refusal).
    @Test func perBuildSocketStillAnswersHelloSessionsAndStart() async throws {
        let daemon = try ServedCatalog()

        #expect(try await daemon.connection.hello().pid == 77)
        #expect(try await daemon.connection.sessions() == 0)
        #expect(try await daemon.connection.start(socket: "/t/hangar/one") == 4321)
        #expect(daemon.started == ["/t/hangar/one"])

        await daemon.end()
    }
}
