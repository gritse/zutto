//
//  CatalogSessions.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The sessions of a real daemon's catalog, as a test asks for them on the daemon's
/// agent socket, and their holders, as the system lists them.
@MainActor
enum CatalogSessions {
    /// The workspace the sessions are in.
    static let workspace = "0C1D2E3F-0000-4000-8000-000000000001"

    /// The holders that run in a folder.
    static func holders(in folder: TemporaryFolder) -> [HolderProcess] {
        ProgramProcesses.holders(inside: folder.url.path) ?? []
    }

    /// A Zutto that said `hello` to a daemon's agent socket and subscribed.
    static func subscriber(of daemon: SessionSandbox.StartedDaemon) async throws -> CatalogPeer {
        let peer = try CatalogPeer(socket: AgentSocket.path(besideDaemon: daemon.socket))

        _ = await peer.hello()
        _ = await peer.ask(.subscribe(id: 1, since: 0))

        return peer
    }

    /// A new session in a new workspace, whose holder listens once it is answered.
    static func newSession(_ peer: CatalogPeer, in folder: TemporaryFolder, _ sandbox: SessionSandbox) async throws -> (id: String, socket: String) {
        let id = UUID().uuidString
        let socket = folder.url.path + "/" + id

        sandbox.sockets.append(socket)

        if peer.events.allSatisfy({ $0.event != CatalogEvent.workspaceAddedWord }) {
            _ = await peer.ask(.create(id: 2, CatalogWorkspace(id: workspace, number: 1)))
        }

        #expect(await peer.ask(.create(id: 3, session: id, in: workspace))?.status == SessionExitStatus.done)

        return (id, socket)
    }
}
