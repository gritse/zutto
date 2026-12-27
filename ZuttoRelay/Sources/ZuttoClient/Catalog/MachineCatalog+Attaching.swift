//
//  MachineCatalog+Attaching.swift
//  Zutto
//

import ZuttoProtocol

// What the rules of an open tab (`SessionAttachment`) ask of a machine's catalog, for
// an app that keeps no copy of the catalog in a state of its own to ask instead.

public nonisolated extension MachineCatalog {
    /// Whether a tab that is shown can attach to a session: it runs, as the catalog
    /// is shown, and its holder is not being started at this app's request, which
    /// attaches it once the agent answers. What `SessionAttachment.show` and the
    /// functions beside it take as `sessionRuns`.
    func canAttach(to session: String) -> Bool {
        !isStarting(session) && view?.session(session)?.state == .running
    }

    /// Whether another Zutto's window shows a session, as the agent said last: a tab that
    /// attaches to it, taking nobody's place, is about to be refused. The session alone
    /// decides that, a moment later, and may say otherwise.
    ///
    /// - Parameter zutto: What this app's own windows are called (`CatalogState.zutto`).
    func isShown(_ session: String, byAnotherThan zutto: String) -> Bool {
        windows[session].map { $0 != zutto } ?? false
    }

    /// The sessions that run now and had ended in the catalog as it was shown
    /// before: started again by the agent or by another Zutto, so that a tab which
    /// lost one of them is told `SessionAttachment.restarted`.
    ///
    /// - Parameter before: What `view` was before the action that changed it.
    func restartedSessions(since before: Catalog?) -> [String] {
        guard let before, let view else {
            return []
        }

        return view.sessions.filter { $0.state == .running && before.session($0.id)?.state == .ended }.map(\.id)
    }
}
