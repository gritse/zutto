//
//  DaemonCatalog+Retiring.swift
//  Hangar Agent
//

import HangarRelay

// Handing the catalog over to a newer agent, which asks with `retire` on the agent's
// socket (`CatalogHandover` is the asking side). An update installs a new copy of the
// agent beside this one; its daemon finds the lock held, and the higher build number
// (`CFBundleVersion`) takes the catalog over, never the lower or an equal one.
//
// ```
// new daemon ── hello, retire ──► this daemon
//                                  stops accepting, changes nothing more
//                                  answers what was asked before (a while at most)
//                                  tells every subscriber `retiring`
//                                  stops looking at its holders
//                                  removes the socket, lets the lock go
//            ◄── done ────────────  and exits with 0: launchd leaves it
// new daemon takes the lock and the socket, adopts every holder, and looks
// ```
//
// The holders run on: they are nobody's children, each answers for itself to the
// system's privacy, and the new daemon finds them by their sockets.

extension DaemonCatalog {
    /// Hands the catalog over to the agent that asked, when it is newer, and says
    /// what to answer it. The daemon ends once the answer was sent (`handedOver`).
    ///
    /// - Parameter asker: The connection that asked, which is answered last.
    func retire(_ request: CatalogRequest, asker: ObjectIdentifier) async -> CatalogReply {
        let own = hello.agent ?? 0

        guard let theirs = request.agent, theirs > own else {
            log.notice("An agent of build number \(request.agent ?? 0) asked to take the catalog over, and is not newer than this one, \(own)")

            return .notApplicable(id: request.id, "only a newer agent takes the catalog over: this one is \(own)")
        }

        guard !keeper.isClosed else {
            return .handingOver(id: request.id)
        }

        log.notice("The catalog is handed over to the agent of build number \(theirs)")

        // Nothing new is taken, nothing more is changed, and nothing is looked at:
        // what was asked before is answered first.
        keeper.close()
        listener.close()
        reconciler?.holders.whenChanged = nil
        reconciler = nil

        let answered = await TimeLimit.result(within: limits.handover) { [keeper] in
            await keeper.answersEnded()

            return true
        }

        if answered == nil {
            log.error("Changes asked before the hand-over were not answered in time: their sessions are in the catalog, and the next agent adopts their holders")
        }

        keeper.tellEverySubscriber(.retiring)

        for (key, connection) in connections where key != asker {
            connection.close()
        }

        lock.release()

        return .done(id: request.id, revision: keeper.catalog.revision)
    }
}
