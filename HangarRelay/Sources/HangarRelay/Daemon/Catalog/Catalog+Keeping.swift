//
//  Catalog+Keeping.swift
//  Hangar
//

// What the agent changes in the catalog by itself, not asked by a Hangar: the end of
// a holder, a restart, and what the agent learns of a session. Each counts as a
// change with the next revision and returns its event, or `nil` when nothing
// changed. And the sessions no workspace has, which an older agent made, taken away.

public nonisolated extension Catalog {
    /// Takes away the sessions that no workspace has, which an agent's per-build
    /// socket's `start` made before Hangar stopped asking it (0.6): no Hangar shows
    /// them, and nothing starts them again. Their holders are none of the catalog's
    /// then, and the reconciler ends them. One change with the next revision and no
    /// event, as whoever subscribes to a daemon that just opened the catalog gets a
    /// snapshot. Whether there were any.
    mutating func removeUnfiled() -> Bool {
        guard sessions.contains(where: { $0.workspace == nil }) else {
            return false
        }

        sessions.removeAll { $0.workspace == nil }
        _ = nextRevision()

        return true
    }

    /// The holder of a session ended: the session stays, as ended.
    mutating func end(session id: String) -> CatalogEvent? {
        change(session: id, CatalogEvent.sessionEndedWord) { $0.state = .ended }
    }

    /// A session that ended has a holder again.
    mutating func restart(session id: String) -> CatalogEvent? {
        change(session: id, CatalogEvent.sessionRestartedWord) { $0.state = .running }
    }

    /// The directory a session's shell was last seen in.
    mutating func set(directory: String?, session id: String) -> CatalogEvent? {
        change(session: id, CatalogEvent.sessionChangedWord) { $0.directory = Self.kept(directory) }
    }

    /// The Claude Code session that runs in a session, or `nil` for none.
    mutating func set(claude: CatalogClaude?, session id: String) -> CatalogEvent? {
        change(session: id, CatalogEvent.sessionChangedWord) { $0.claude = claude }
    }

    private mutating func change(session id: String, _ word: String, _ changing: (inout CatalogSession) -> Void) -> CatalogEvent? {
        guard let index = sessions.firstIndex(where: { $0.id == id }) else {
            return nil
        }

        var session = sessions[index]

        changing(&session)

        guard session != sessions[index] else {
            return nil
        }

        sessions[index] = session

        return .session(word, session, revision: nextRevision())
    }
}
