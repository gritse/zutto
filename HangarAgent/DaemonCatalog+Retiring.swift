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
//                                  waits for the holders it ends (kills them after a while)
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
        guard !keeper.isClosed else {
            return .handingOver(id: request.id)
        }

        let own = AgentOrder(number: hello.agent, installed: hello.installed)

        // An agent whose own number cannot be read gives the catalog to any that
        // says one.
        guard let theirs = AgentOrder(number: request.agent, installed: request.installed), own.map({ theirs > $0 }) ?? true else {
            log.notice("An agent (\(request.agent.map(String.init) ?? "no number")) asked to take the catalog over, and does not come after this one (\(own?.description ?? "no number"))")

            return .notApplicable(id: request.id, "only a newer agent takes the catalog over: this one is \(own?.description ?? "of no number")")
        }

        log.notice("The catalog is handed over to the agent of order \(theirs)")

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

        await endEnding()

        keeper.tellEverySubscriber(.retiring)

        // What they were sent is waited for before the daemon ends
        // (`drainLeaving`).
        leaving = Array(connections.values)

        for (key, connection) in connections where key != asker {
            connection.close()
        }

        lock.release()

        return .done(id: request.id, revision: keeper.catalog.revision)
    }

    /// Waits a while for the holders told to end, of sessions that were closed or
    /// of none, and kills those still there: the next agent would not know them.
    private func endEnding() async {
        guard let holders = keeper.holding as? Holders, !holders.endingHolders.isEmpty else {
            return
        }

        let ended = await TimeLimit.result(within: limits.handover) {
            await holders.endingEnded()

            return true
        }

        if ended == nil {
            log.error("Holders told to end are still there at the hand-over, and are killed: \(holders.endingHolders.map(\.pid))")
            holders.killEnding()
        }
    }
}
