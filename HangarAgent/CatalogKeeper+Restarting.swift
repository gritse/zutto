//
//  CatalogKeeper+Restarting.swift
//  Hangar Agent
//

import Foundation
import HangarRelay

// The sessions that were lost, as when the Mac restarted or crashed, started again by
// the agent at a start, with nobody asking: after its first look the reconciler hands
// every session ended as `lost` or `asked` whose socket no holder serves here, unless
// the catalog was taken over from an agent that ran (`CatalogReconciler`). One ended
// as `asked` ("End All Sessions and Quit", which also takes the login job away, so
// that no agent starts before Hangar does) comes back as a plain shell in its
// directory: the person ended its program on purpose. One that `exited` stays ended,
// and so does one lost under a running agent, until the person asks.
//
// One at a time, a pause between two, longer after one that was typed the line that
// brings its program back (`LostRestarts`), so that a Mac with many sessions does not
// start them all at once at login; on no connection, so that nothing anybody asks
// waits for them, but each start counted as under way, so that a hand-over answers it
// first. Each new holder is started while its session is still `ended`, and the
// session is `session_restarted` only once the holder listens, so that a window never
// attaches to a socket nobody serves yet: a holder that runs for an ended session,
// should the agent end meanwhile, is adopted and its session restarted at the next
// agent's look (`CatalogReconciler+Verdict`). Its shell starts in the session's
// directory, when that is there, and is typed the line that brings its Claude Code
// session back unless the settings say not to (`CatalogKeeper+Settings`); in a
// directory that is gone, it starts in the home folder and is typed nothing.

extension CatalogKeeper {
    /// Starts the sessions of these ids again, one after the other, those still
    /// ended as `lost` or `asked`; once, at the agent's start.
    func restartLost(_ ids: [String]) {
        let lost = ids.filter { isLost($0) }

        guard !lost.isEmpty, lostRestarts.task == nil, !isClosed else {
            return
        }

        log.notice("\(lost.count) sessions lost, or ended as asked, are started again")

        lostRestarts.task = Task { [weak self] in
            var pause: Duration?

            for id in lost {
                if let pause {
                    await self?.lostRestarts.pause(pause)
                }

                guard let self, !Task.isCancelled, !isClosed else {
                    return
                }

                pause = await restartLost(id) ? LostRestarts.resumeSpacing : LostRestarts.spacing
            }

            self?.lostRestarts.task = nil
        }
    }

    /// Whether no restart at the agent's start is on its way any more.
    var isDoneRestarting: Bool {
        lostRestarts.task == nil
    }

    /// Starts one lost session's holder, and tells the session restarted once it
    /// listens. One that a Hangar restarted, or closed, meanwhile is left as it is.
    ///
    /// - Returns: Whether its new shell was typed a line.
    private func restartLost(_ id: String) async -> Bool {
        guard let session = catalog.session(id), isLost(id) else {
            return false
        }

        var shell = HolderShell()

        if let directory = session.directory, Self.isFolder(directory) {
            shell.directory = directory

            if settings.resumesClaude, session.endReason == .lost {
                shell.input = await reports.tracking.resumeLine(for: session)
            }
        }

        let ends = lostRestarts.ends
        let outcome = await underWay {
            await holding.start(socket: session.socket, shell: shell)
        }

        guard outcome.pid != nil else {
            log.error("The session \(id) could not be started again: status \(outcome.status), \(outcome.message)")

            return false
        }

        // Ended as asked meanwhile ("End All Sessions and Quit"), which ends the
        // holder once it listens: it stays ended.
        guard ends == lostRestarts.ends, isLost(id) else {
            return false
        }

        var changed = catalog

        if !isClosed, let event = changed.restart(session: id), commit(changed, events: [event]) {
            log.notice("The session \(id) was started again")
        }

        return shell.input != nil
    }

    /// Whether a session is one to start again: ended as `lost`, or as `asked`.
    private func isLost(_ id: String) -> Bool {
        catalog.session(id).map { $0.state == .ended && Self.restartsAtStart($0.endReason) } ?? false
    }

    /// Whether a session that ended for this reason is started again at the agent's
    /// start.
    nonisolated static func restartsAtStart(_ reason: CatalogEndReason?) -> Bool {
        reason == .lost || reason == .asked
    }

    private static func isFolder(_ path: String) -> Bool {
        var isFolder: ObjCBool = false

        return FileManager.default.fileExists(atPath: path, isDirectory: &isFolder) && isFolder.boolValue
    }
}
