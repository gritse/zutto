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
// then: the holders ask for a look when one did not start, and the reconciler ends
// its session unless a holder serves it after all.
//
// The per-build socket's `start`, which today's relay tabs ask, makes a session that
// no workspace has, so that the reconciler never takes its holder for one the
// catalog does not have.

extension CatalogKeeper {
    /// Starts the holder of the session that committed events added or restarted,
    /// and answers once it listens, or with why it did not start when the look that
    /// followed ended the session; one a holder serves after all is answered as
    /// done.
    func hold(_ events: [CatalogEvent], answering reply: CatalogReply) async -> CatalogReply {
        let starts = [CatalogEvent.sessionAddedWord, CatalogEvent.sessionRestartedWord]

        guard let session = events.first(where: { starts.contains($0.event) })?.session else {
            return reply
        }

        // A session of the catalog has its shell from the start, in its directory.
        let outcome = await holding.start(socket: session.socket, shell: HolderShell(directory: session.directory))

        guard outcome.pid == nil, catalog.session(session.id)?.state != .running else {
            return reply
        }

        return CatalogReply(id: reply.id, status: outcome.status, message: outcome.message)
    }

    /// Starts a session for the per-build socket's `start`: it is in the catalog
    /// first, without a workspace, or restarted when it is there and ended. One
    /// whose socket is not a session's of the catalog, a UUID in the sessions'
    /// folder, one the catalog has no room for (65), or whose session the file did
    /// not take (74), is not started: no holder runs without its session.
    func startUnfiled(socket: String) async -> SessionStarter.Outcome {
        guard !isClosed else {
            return .failed(CatalogReply.handingOverStatus, "the agent hands the catalog over to a newer one")
        }

        return await underWay {
            await fileAndStart(socket: socket)
        }
    }

    private func fileAndStart(socket: String) async -> SessionStarter.Outcome {
        let name = socket.split(separator: "/").last.map(String.init) ?? ""

        guard UUID(uuidString: name)?.uuidString == name, socket == SessionFolder.socket(named: name, in: socketFolder) else {
            return .failed(CatalogReply.notApplicableStatus, "a session's socket is named by a UUID in \(socketFolder)")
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

        // Its window starts its shell, as before the catalog.
        return await holding.start(socket: socket, shell: nil)
    }
}
