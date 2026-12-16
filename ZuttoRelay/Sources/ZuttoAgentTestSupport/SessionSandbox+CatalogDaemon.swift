//
//  SessionSandbox+CatalogDaemon.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

// A daemon in the sandbox that keeps a catalog of its own, and a session it starts for
// the catalog, as a Zutto asks for one.

extension SessionSandbox {
    /// A daemon that keeps a catalog of its own, its sockets in a folder with a
    /// short path, where its sessions' sockets go too.
    struct CatalogDaemon {
        let daemon: StartedDaemon
        let folder: TemporaryFolder
        let catalog: TemporaryFolder
    }

    func startCatalogDaemon(program: String? = nil, folder: TemporaryFolder? = nil, catalog: TemporaryFolder? = nil, socket: String = "d") async throws -> CatalogDaemon {
        let folder = try folder ?? TemporaryFolder.short()
        let catalog = try catalog ?? TemporaryFolder()
        let daemon = try await startDaemon(program: program, catalog: catalog.url.path, socket: folder.url.path + "/" + socket)

        return CatalogDaemon(daemon: daemon, folder: folder, catalog: catalog)
    }

    /// Has a daemon start a session, asked of its catalog as a Zutto asks (its
    /// per-build socket's `start` starts none), and keeps it to be ended.
    func startSession(with started: CatalogDaemon) async throws -> Started {
        let peer = try await CatalogSessions.subscriber(of: started.daemon)
        let socket = try await CatalogSessions.newSession(peer, in: started.folder, self).socket

        // A holder of the catalog's runs its shell and stays: whatever serves its socket
        // is killed afterwards, when it is still the agent's program (the sandbox's own
        // clean-up knows the tool's and the app's names only). It is asked for by its
        // socket then, so that a holder this test did not see in time is ended too.
        let program = URL(fileURLWithPath: Self.agentProgram).lastPathComponent

        afterwards.append {
            for holder in CatalogSessions.holders(in: started.folder) where holder.socket == socket {
                if SessionSandbox.isRunning(holder.pid, oneOf: [program]) {
                    SystemByHand.kill(holder.pid, SIGKILL)
                }
            }
        }

        // The list of processes may not have it at once on a busy Mac.
        await waitUntil { CatalogSessions.holders(in: started.folder).contains { $0.socket == socket } }

        let pid = try #require(CatalogSessions.holders(in: started.folder).first { $0.socket == socket }?.pid)

        return Started(pid: pid, socket: socket)
    }
}
