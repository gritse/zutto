//
//  HolderLegacyStartTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// The per-build socket's `start` on a daemon that keeps the catalog, as today's
/// relay tabs ask it: its session is in the catalog without a workspace first, and
/// a socket that is not a session's of the catalog gets no holder.
@Suite(.serialized)
@MainActor
struct HolderLegacyStartTests {
    /// Today's relay tabs ask the per-build socket: their session is in the
    /// catalog without a workspace, a look leaves it, and it goes when its holder
    /// does, as nothing starts it again.
    @Test func legacyStartIsUnfiledAndNotReconciledAway() async throws {
        let folder = try TemporaryFolder.short()
        let catalog = try TemporaryFolder()

        try await SessionSandbox.run { sandbox in
            let daemon = try await sandbox.startDaemon(catalog: catalog.url.path, socket: folder.url.path + "/d")
            let peer = try await HolderTests.subscriber(of: daemon)
            let id = UUID().uuidString
            let socket = folder.url.path + "/" + id

            sandbox.sockets.append(socket)

            let pid = try await daemon.connection.start(socket: socket)

            #expect(await peer.ask(.list(id: 2))?.sessions == [CatalogSession(id: id, socket: socket, workspace: nil)])

            // A look, which is seen to have happened when it removed a socket
            // left long ago: the holder stays.
            let left = folder.url.path + "/" + UUID().uuidString

            try SocketByHand.leaveStaleSocket(at: left)
            try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -3600)], ofItemAtPath: left)
            SystemByHand.kill(daemon.pid, SIGUSR1)

            await waitUntil(timeout: .seconds(30)) { !FileManager.default.fileExists(atPath: left) }

            #expect(!FileManager.default.fileExists(atPath: left))

            #expect(sandbox.isAlive(pid))
            #expect(await peer.ask(.list(id: 3))?.sessions?.map(\.id) == [id])

            SystemByHand.kill(pid, SIGKILL)

            await waitUntil(timeout: .seconds(30)) { HolderTests.told(peer, CatalogEvent.sessionClosedWord, id) }

            #expect(HolderTests.told(peer, CatalogEvent.sessionClosedWord, id))
        }
    }

    /// No holder runs without its session: a socket outside the sessions' folder,
    /// or not named by a UUID, is refused with 65.
    @Test func startOfASocketThatIsNoSessionOfTheCatalogIsRefused() async throws {
        let folder = try TemporaryFolder.short()
        let catalog = try TemporaryFolder()

        try await SessionSandbox.run { sandbox in
            let daemon = try await sandbox.startDaemon(catalog: catalog.url.path, socket: folder.url.path + "/d")

            for socket in [sandbox.newSocket(), folder.url.path + "/tab"] {
                do {
                    _ = try await daemon.connection.start(socket: socket)
                    Issue.record("a holder was started on \(socket)")
                } catch {
                    #expect(error as? DaemonAskError == .refused(status: CatalogReply.notApplicableStatus, message: "a session's socket is named by a UUID in \(folder.url.path)"))
                }
            }

            #expect(HolderTests.holders(in: folder).isEmpty)
        }
    }
}
