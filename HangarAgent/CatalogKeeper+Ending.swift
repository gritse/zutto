//
//  CatalogKeeper+Ending.swift
//  Hangar Agent
//

import HangarRelay

// What the keeper does when it is asked to `end` a session, or every one ("End All
// Sessions and Quit"): each is kept as ended because it was asked (`asked`), so that
// no start of an agent brings back its program, and its tab stays where it is; then
// its holder is ended, one being started once it listens, and the answer waits until
// every holder is gone, a while at most, after which those left are killed. With
// every session, the lost ones that wait to be started again are no longer started.

extension CatalogKeeper {
    /// How long the holders that `end` ends have before the answer, more than the
    /// end time a holder has before it is killed.
    nonisolated static let endLimit = HolderProcess.endTime + .seconds(5)

    /// Ends the session a request names, or every session with `all`, and answers
    /// once their holders are gone.
    func end(_ request: CatalogRequest) async -> CatalogReply {
        let sessions: [CatalogSession]

        lostRestarts.ends += 1

        if request.all == true {
            lostRestarts.cancel()
            sessions = catalog.sessions
        } else if let id = request.session, let session = catalog.session(id) {
            sessions = [session]
        } else {
            return .notApplicable(id: request.id, "there is no session \(request.session ?? "named")")
        }

        var changed = catalog
        let events = sessions.compactMap { session -> CatalogEvent? in
            guard session.state != .ended || session.endReason != .asked else {
                return nil
            }

            return changed.end(session: session.id, because: .asked)
        }

        guard events.isEmpty || commit(changed, events: events) else {
            return .cannotWrite(id: request.id)
        }

        log.notice("\(events.count) sessions were ended as asked: their holders are ended")

        await holding.endAll(sessions.map(\.socket), within: Self.endLimit)

        return .done(id: request.id, revision: catalog.revision)
    }
}
