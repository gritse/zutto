//
//  CatalogKeeper+Holding.swift
//  Hangar Agent
//

import Foundation
import HangarRelay

// The holders of the catalog's sessions, as the keeper has them started: once a
// session is in the catalog, on the disk and told, never before, so that a holder
// is never without its session, whatever ends the daemon meanwhile. The start is
// awaited after the commit, and what it comes to is decided by the catalog as it is
// then: a holder that did not start is left to the reconciler, which ends its
// session unless a holder serves it after all.
//
// The per-build socket's `start`, which today's relay tabs ask, makes a session that
// no workspace has, so that the reconciler never takes its holder for one the
// catalog does not have.

extension CatalogKeeper {
    /// Starts the holder of the session that committed events added or restarted,
    /// and answers once it listens, or with why it did not start.
    func hold(_ events: [CatalogEvent], answering reply: CatalogReply) async -> CatalogReply {
        let starts = [CatalogEvent.sessionAddedWord, CatalogEvent.sessionRestartedWord]

        guard let session = events.first(where: { starts.contains($0.event) })?.session else {
            return reply
        }

        let outcome = await holding.start(socket: session.socket)

        guard outcome.pid == nil else {
            return reply
        }

        holding.look()

        return CatalogReply(id: reply.id, status: outcome.status, message: outcome.message)
    }

    /// Starts a session for the per-build socket's `start`: one on a socket in the
    /// sessions' folder, named by a UUID, is in the catalog first, without a
    /// workspace, or restarted when it is there and ended. One the catalog has no
    /// room for, or whose session the file did not take, is not started.
    func startUnfiled(socket: String) async -> SessionStarter.Outcome {
        let name = socket.split(separator: "/").last.map(String.init) ?? ""

        guard SessionSocket.folder(of: socket) == socketFolder, UUID(uuidString: name)?.uuidString == name else {
            return await holding.start(socket: socket)
        }

        var changed = catalog
        let event: CatalogEvent?

        if changed.session(name) != nil {
            event = changed.restart(session: name)
        } else if let added = changed.addUnfiled(session: name, socketFolder: socketFolder) {
            event = added
        } else {
            return .failed(CatalogReply.notApplicableStatus, "the catalog has no room for another session")
        }

        if let event, !commit(changed, events: [event]) {
            return .failed(CatalogReply.cannotWriteStatus, "the catalog's file could not be written")
        }

        let outcome = await holding.start(socket: socket)

        if outcome.pid == nil {
            holding.look()
        }

        return outcome
    }
}
