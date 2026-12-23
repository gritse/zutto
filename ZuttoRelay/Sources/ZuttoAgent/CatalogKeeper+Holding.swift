//
//  CatalogKeeper+Holding.swift
//  Zutto Agent
//

import ZuttoRelay

// The holders of the catalog's sessions, as the keeper has them started: once a
// session is in the catalog, on the disk and told, never before, so that a holder
// is never without its session, whatever ends the daemon meanwhile. The start is
// awaited after the commit, and what it comes to is decided by the catalog as it is
// then: the holders ask for a look when one did not start, and the reconciler ends
// its session unless a holder serves it after all. A restarted session has the line
// that brings its program back typed into its new shell (`CatalogKeeper+Tracking`).

extension CatalogKeeper {
    /// Starts the holder of the session that committed events added or restarted,
    /// and answers once it listens, or with why it did not start when the look that
    /// followed ended the session; one a holder serves after all is answered as
    /// done.
    ///
    /// - Parameter input: The line a restarted or imported session's new shell is
    ///   typed, worked out before the change (`resumeLine(for:)`).
    func hold(_ events: [CatalogEvent], answering reply: CatalogReply, typing input: String? = nil) async -> CatalogReply {
        let starts = [CatalogEvent.sessionAddedWord, CatalogEvent.sessionRestartedWord]

        guard let event = events.first(where: { starts.contains($0.event) }), let session = event.session else {
            return reply
        }

        // A session of the catalog has its shell from the start, in its directory.
        var shell = HolderShell(directory: session.directory, integration: shellIntegrationFolder)

        // A new shell of a session brings back the program it ran, or the one it
        // imports.
        shell.input = input

        let outcome = await holding.start(socket: session.socket, shell: shell)

        guard outcome.pid == nil, catalog.session(session.id)?.state != .running else {
            return reply
        }

        return CatalogReply(id: reply.id, status: outcome.status, message: outcome.message)
    }
}
