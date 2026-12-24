//
//  CatalogKeeper+Renewing.swift
//  Zutto Agent
//

import ZuttoRelay

// The sessions from before an update, started again under the agent's own program when
// the Zutto on its Mac asks (`restart` with `outdated`): after an update the daemon of
// the copy before hands the catalog over and ends, but the holders it started run on,
// adopted, with that copy's program, until their tabs close or the Mac restarts. A
// session whose holder runs another copy's program is told `outdated` in its facts
// (`CatalogKeeper+Facts.swift`); these are the ones started again, and no other.
//
// The ask is answered at once, so that nothing asked after it on its connection waits,
// and the work is done on no connection, one session at a time, in the catalog's order,
// each counted as an answer under way. A hand-over closes the keeper, which stops the
// renewal: the session it is at stays ended as `renewing`, with Start Again, and the
// hand-over waits for the swap to unwind, its old holder's end among it, as for any
// answer under way:
//
// 1. the session is the one it is at (`SessionRenewals.current`): a `restart` of it
//    from a window is done with no event, so that Start Again cannot race the swap;
// 2. `session_ended` with `renewing` is committed, and when the file does not take it,
//    nothing is ended and nothing more is done;
// 3. in the same synchronous stretch the holder is told to end, so that no look finds
//    an ended session whose holder runs, which it would restart and adopt
//    (`CatalogReconciler+Verdict`): a holder being ended is left alone;
// 4. its end is waited for, killed after the limit an `end` has, also when the renewal
//    is stopped meanwhile: the wait is not cut short, which would kill every holder
//    being ended at once;
// 5. unless the keeper closed, every session is being ended, or the session was closed
//    meanwhile, it is started again as a lost one is at a start
//    (`CatalogKeeper+Restarting.swift`): the new holder in its directory, typed the line
//    that brings back what ran in it, Claude Code as the settings say or else its
//    listed program, and `session_restarted` once it listens. One whose holder does
//    not start stays ended, with Start Again;
// 6. the facts are looked at once, so that `outdated` goes at once, and the same pause
//    as between two lost sessions follows, longer after a line was typed.
//
// A second ask while it is under way changes nothing. "End All Sessions and Quit" and a
// hand-over stop what is left; a session ended as `renewing` by an agent that ended in
// the middle is started again with the lost ones at its next real start
// (`CatalogReconciler`), and one it had not reached is still from before the update.

extension CatalogKeeper {
    /// Starts the task that starts the sessions from before an update again, unless
    /// one is under way, and answers at once.
    func renewOutdated(asked request: CatalogRequest) -> CatalogReply {
        guard !isEndingAll else {
            return .notApplicable(id: request.id, "every session of this Mac is being ended")
        }

        let outdated = catalog.sessions.filter { $0.state == .running && holding.isOutdated(at: $0.socket) }.map(\.id)

        guard renewals.task == nil, !outdated.isEmpty else {
            return .done(id: request.id, revision: catalog.revision)
        }

        log.notice("\(outdated.count) sessions from before an update are started again")

        renewals.task = Task { [weak self] in
            var pause: Duration?

            for id in outdated {
                if let pause {
                    await self?.lostRestarts.pause(pause)
                }

                guard let self, !Task.isCancelled, !isClosed, !isEndingAll else {
                    return
                }

                guard let typed = await renew(id) else {
                    break
                }

                pause = typed ? LostRestarts.resumeSpacing : LostRestarts.spacing
            }

            // A task cancelled is no longer the one kept, which may be a new one.
            if !Task.isCancelled {
                self?.renewals.task = nil
            }
        }

        return .done(id: request.id, revision: catalog.revision)
    }

    /// Whether the sessions from before an update are being started again.
    var isRenewing: Bool {
        renewals.task != nil
    }

    /// Ends the old holder of one session and starts it again, when it still runs one.
    ///
    /// - Returns: Whether its new shell was typed a line, or `nil` when nothing more is
    ///   to be done: the end could not be written, or the renewal was stopped.
    private func renew(_ id: String) async -> Bool? {
        guard let session = catalog.session(id), session.state == .running, holding.isOutdated(at: session.socket) else {
            return false
        }

        return await underWay {
            renewals.current = id

            defer {
                renewals.current = nil
            }

            var changed = catalog

            guard let event = changed.end(session: id, because: .renewing), commit(changed, events: [event]) else {
                log.error("The session \(id) from before an update was not started again: its end could not be written")

                return nil
            }

            // In the same stretch as the commit: the holder is being ended before
            // any look.
            holding.end(socket: session.socket)

            // Waited for in a task of its own, which the renewal's cancellation does
            // not reach: a wait cut short would kill every holder being ended, those
            // "End All Sessions and Quit" just told to end among them.
            _ = await Task { [holding, socket = session.socket] in
                await holding.endAll([socket], within: Self.endLimit)
            }.value

            guard !Task.isCancelled, !isClosed, !isEndingAll else {
                return nil
            }

            let typed = await restartLost(id)

            if reports.factsWatcher.isWatching {
                lookAtSessions()
            }

            return typed
        }
    }
}
