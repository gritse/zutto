//
//  CatalogKeeper+Restarting.swift
//  Hangar Agent
//

import HangarRelay

// The sessions that were lost, as when the Mac restarted or crashed, started again by
// the agent at its start, with nobody asking: the reconciler's first look ends each
// `running` session whose holder is gone as `lost`, and hands every session ended as
// `lost` here (`CatalogReconciler`), also one an agent before found lost (a Mac that
// shuts down may end a holder before its agent). A session ended on purpose, `exited`
// or `asked`, stays ended.
//
// One at a time, a pause between two, so that a Mac with many sessions does not start
// them all at once at login; on no connection, so that nothing anybody asks waits for
// them. Each new holder is started while its session is still `ended`, and the
// session is `session_restarted` only once the holder listens, so that a window never
// attaches to a socket nobody serves yet: a holder that runs for an ended session,
// should the agent end meanwhile, is adopted and its session restarted at the next
// agent's look (`CatalogReconciler+Verdict`). Its new shell starts in the session's
// directory and is typed the line that brings its Claude Code session back, unless
// the settings of the Hangar on this Mac say not to (`CatalogKeeper+Settings`).

extension CatalogKeeper {
    /// The pause between two sessions started again: a few a second.
    nonisolated static let restartSpacing = Duration.milliseconds(300)

    /// Starts the sessions of these ids again, one after the other, those still
    /// ended as `lost`; once, at the agent's start.
    func restartLost(_ ids: [String]) {
        let lost = ids.filter { isLost($0) }

        guard !lost.isEmpty, restarting == nil, !isClosed else {
            return
        }

        log.notice("\(lost.count) sessions were lost while no agent ran, and are started again")

        restarting = Task { [weak self] in
            for (index, id) in lost.enumerated() {
                if index > 0 {
                    await self?.pause(Self.restartSpacing)
                }

                guard let self, !Task.isCancelled, !isClosed else {
                    return
                }

                await restartLost(id)
            }

            self?.restarting = nil
        }
    }

    /// Whether no restart at the agent's start is on its way any more.
    var isDoneRestarting: Bool {
        restarting == nil
    }

    /// Starts one lost session's holder, and tells the session restarted once it
    /// listens. One that a Hangar restarted, or closed, meanwhile is left as it is.
    private func restartLost(_ id: String) async {
        guard let session = catalog.session(id), isLost(id) else {
            return
        }

        var shell = HolderShell(directory: session.directory)

        if settings.resumesClaude {
            shell.input = await reports.tracking.resumeLine(for: session)
        }

        let outcome = await holding.start(socket: session.socket, shell: shell)

        guard outcome.pid != nil else {
            log.error("The lost session \(id) could not be started again: status \(outcome.status), \(outcome.message)")

            return
        }

        var changed = catalog

        guard !isClosed, let event = changed.restart(session: id) else {
            return
        }

        if commit(changed, events: [event]) {
            log.notice("The lost session \(id) was started again")
        }
    }

    private func isLost(_ id: String) -> Bool {
        guard let session = catalog.session(id) else {
            return false
        }

        return session.state == .ended && session.endReason == .lost
    }
}
