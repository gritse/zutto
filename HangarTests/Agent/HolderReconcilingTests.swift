//
//  HolderReconcilingTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// What the reconciler does to what the catalog does not have: a holder of the
/// agent's program started by hand in the sessions' folder, and a socket that a
/// session left. The catalog is served in the test's own process with real holders
/// and no grace, so that the look at its start decides; the holder is started by
/// Hangar Agent's program, as a session that no daemon asked for.
@Suite(.serialized)
@MainActor
struct HolderReconcilingTests {
    /// Holders with no grace, which a look at once takes for settled.
    private static func holders(_ folder: String) -> any SessionHolding {
        Holders(program: .agentInThisApp, folder: folder, grace: .zero, log: .none)
    }

    /// A catalog that has its file already, as one does after its first start.
    private static func catalogWithAFile() async throws -> TemporaryFolder {
        let folder = try TemporaryFolder.short()

        try await ServedCatalog(in: folder).end()

        return folder
    }

    /// A session that no daemon asked for, in the folder.
    private static func plant(in folder: TemporaryFolder, _ sandbox: SessionSandbox) async throws -> SessionSandbox.Started {
        let socket = folder.url.path + "/" + UUID().uuidString

        sandbox.sockets.append(socket)

        let run = try await sandbox.runAgent([DaemonProgram.sessionWord, "start", socket])
        let pid = try #require(pid_t(String(decoding: run.output, as: UTF8.self).trimmingCharacters(in: .newlines)))

        sandbox.note(session: pid)

        return SessionSandbox.Started(pid: pid, socket: socket)
    }

    @Test func holderThatTheCatalogDoesNotHaveIsEndedAndItsSocketRemoved() async throws {
        let folder = try await Self.catalogWithAFile()

        try await SessionSandbox.run { sandbox in
            let orphan = try await Self.plant(in: folder, sandbox)
            let daemon = try ServedCatalog(in: folder, holding: Self.holders)

            #expect(!daemon.catalog.keeper.startedWithoutFile)

            await waitUntil(timeout: .seconds(30)) {
                !sandbox.isAlive(orphan.pid) && !FileManager.default.fileExists(atPath: orphan.socket)
            }

            #expect(!sandbox.isAlive(orphan.pid))
            #expect(!FileManager.default.fileExists(atPath: orphan.socket))

            await daemon.end()
        }
    }

    /// A catalog that started without a file may have lost what it had: it ends
    /// no holder it does not have.
    @Test func holderThatTheCatalogDoesNotHaveIsSparedWhenItStartedWithoutAFile() async throws {
        let folder = try TemporaryFolder.short()

        try await SessionSandbox.run { sandbox in
            let orphan = try await Self.plant(in: folder, sandbox)
            let daemon = try ServedCatalog(in: folder, holding: Self.holders)

            #expect(daemon.catalog.keeper.startedWithoutFile)

            // Nothing is on its way: the look at the start was made.
            daemon.holding.look()
            try await Task.sleep(for: .seconds(1))

            #expect(sandbox.isAlive(orphan.pid))
            #expect(SocketByHand.isSocket(at: orphan.socket))

            await daemon.end()
        }
    }

    /// A socket named as a session's that nothing serves is removed; one named
    /// otherwise is not the agent's to remove.
    @Test func staleSocketIsRemoved() async throws {
        let folder = try await Self.catalogWithAFile()
        let stale = folder.url.path + "/" + UUID().uuidString
        let other = folder.url.path + "/other"

        try SocketByHand.leaveStaleSocket(at: stale)
        try SocketByHand.leaveStaleSocket(at: other)

        let daemon = try ServedCatalog(in: folder, holding: Self.holders)

        await waitUntil(timeout: .seconds(30)) { !FileManager.default.fileExists(atPath: stale) }

        #expect(!FileManager.default.fileExists(atPath: stale))
        #expect(SocketByHand.isSocket(at: other))

        await daemon.end()
    }
}
