//
//  CatalogKeeper+Restarting.swift
//  Zutto Agent
//

import Foundation
import ZuttoRelay

// The sessions that were lost, as when the Mac restarted or crashed, started again by
// the agent at a start, with nobody asking: after its first look the reconciler hands
// every session ended as `lost` whose socket no holder serves here, unless the catalog
// was taken over from an agent that ran (`CatalogReconciler`). One ended as `renewing`
// counts as lost: an agent that ended in the middle of starting the sessions from
// before an update again left it so. A session ended on purpose, `exited` or `asked`,
// stays ended, and so does one lost under a running agent, until the person asks.
// Starting one session again is shared with those from before an update
// (`CatalogKeeper+Renewing.swift`), which end the old holder first.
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
// directory, when that is there, and is typed the line that brings back what ran in
// it (`lineThatBringsBack`): its Claude Code session, unless the settings say not to
// (`CatalogKeeper+Settings`), or else the listed program it ran
// (`CatalogKeeper+Programs.swift`); in a directory that is gone, it starts in the
// home folder and is typed nothing.

extension CatalogKeeper {
    /// Starts the sessions of these ids again, one after the other, those still
    /// ended as `lost` or `renewing`; once, at the agent's start.
    func restartLost(_ ids: [String]) {
        let lost = ids.filter { waitsToStartAgain($0) }

        guard !lost.isEmpty, lostRestarts.task == nil, !isClosed else {
            return
        }

        log.notice("\(lost.count) lost sessions are started again")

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
    /// listens. One that a Zutto restarted, or closed, meanwhile is left as it is.
    /// The sessions from before an update are started again with it too, once their
    /// old holder ended.
    ///
    /// - Returns: Whether its new shell was typed a line.
    func restartLost(_ id: String) async -> Bool {
        guard let session = catalog.session(id), waitsToStartAgain(id) else {
            return false
        }

        var shell = HolderShell(integration: shellIntegrationFolder)

        if let directory = session.directory, Self.isFolder(directory) {
            shell.directory = directory
            shell.input = await lineThatBringsBack(session)
        }

        // Asked again after the wait for the line: a session closed meanwhile, or
        // every one being ended, gets no holder.
        guard !isClosed, !isEndingAll, waitsToStartAgain(id) else {
            return false
        }

        let outcome = await underWay {
            await holding.start(socket: session.socket, shell: shell)
        }

        guard outcome.pid != nil else {
            log.error("The session \(id) could not be started again: status \(outcome.status), \(outcome.message)")

            return false
        }

        var changed = catalog

        if !isClosed, let event = changed.restart(session: id), commit(changed, events: [event]) {
            log.notice("The session \(id) was started again")
        }

        return shell.input != nil
    }

    private func waitsToStartAgain(_ id: String) -> Bool {
        catalog.session(id).map(Self.isStartedAgainAtAStart) ?? false
    }

    /// Whether a session is one an agent starts again by itself at its start: ended
    /// as `lost`, or as `renewing`, which an agent that ended meanwhile left.
    nonisolated static func isStartedAgainAtAStart(_ session: CatalogSession) -> Bool {
        session.state == .ended && (session.endReason == .lost || session.endReason == .renewing)
    }

    static func isFolder(_ path: String) -> Bool {
        var isFolder: ObjCBool = false

        return FileManager.default.fileExists(atPath: path, isDirectory: &isFolder) && isFolder.boolValue
    }
}
