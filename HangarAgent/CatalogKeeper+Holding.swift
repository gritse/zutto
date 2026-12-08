//
//  CatalogKeeper+Holding.swift
//  Hangar Agent
//

import HangarRelay

// The holders of the catalog's sessions, as the keeper has them started: once a
// session is in the catalog, on the disk and told, never before, so that a holder
// is never without its session, whatever ends the daemon meanwhile. The start is
// awaited after the commit, and what it comes to is decided by the catalog as it is
// then: the holders ask for a look when one did not start, and the reconciler ends
// its session unless a holder serves it after all. A restarted session that ran
// Claude Code has the command that resumes it typed into its new shell.

extension CatalogKeeper {
    /// Starts the holder of the session that committed events added or restarted,
    /// and answers once it listens, or with why it did not start when the look that
    /// followed ended the session; one a holder serves after all is answered as
    /// done.
    func hold(_ events: [CatalogEvent], answering reply: CatalogReply) async -> CatalogReply {
        let starts = [CatalogEvent.sessionAddedWord, CatalogEvent.sessionRestartedWord]

        guard let event = events.first(where: { starts.contains($0.event) }), let session = event.session else {
            return reply
        }

        // A session of the catalog has its shell from the start, in its directory.
        var shell = HolderShell(directory: session.directory)

        // A new shell of a session that ran Claude Code resumes its session.
        if event.event == CatalogEvent.sessionRestartedWord, let claude = session.claude {
            shell.input = await Self.resuming(claude)
        }

        let outcome = await holding.start(socket: session.socket, shell: shell)

        guard outcome.pid == nil, catalog.session(session.id)?.state != .running else {
            return reply
        }

        return CatalogReply(id: reply.id, status: outcome.status, message: outcome.message)
    }
}
