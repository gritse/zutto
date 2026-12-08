//
//  Catalog+Keeping.swift
//  Hangar
//

// What the agent changes in the catalog by itself, not asked by a Hangar: a
// session that the per-build socket's `start` made, the end of a holder, a restart,
// an unfiled session whose holder is gone, and what the agent learns of a session. Each counts as a change with the next
// revision and returns its event, or `nil` when nothing changed.

public nonisolated extension Catalog {
    /// A session that no workspace has, last among those, as the per-build socket's
    /// `start` makes one. One that is there, whose id is no UUID, or one more than
    /// the catalog has room for (`CatalogLimits.sessions`), adds nothing.
    mutating func addUnfiled(session id: String, socketFolder: String) -> CatalogEvent? {
        guard Self.isID(id), session(id) == nil, sessions.count < CatalogLimits.sessions else {
            return nil
        }

        let session = CatalogSession(id: id, socket: SessionFolder.socket(named: id, in: socketFolder), workspace: nil)
        let index = insert(session, at: nil)

        return .session(CatalogEvent.sessionAddedWord, session, at: index, revision: nextRevision())
    }

    /// The holder of a session ended: the session stays, as ended.
    mutating func end(session id: String) -> CatalogEvent? {
        change(session: id, CatalogEvent.sessionEndedWord) { $0.state = .ended }
    }

    /// A session that no workspace has, and that nothing can start again, goes once
    /// its holder is gone: the app that asked for it starts a new one in its place.
    mutating func remove(session id: String) -> CatalogEvent? {
        guard let session = session(id) else {
            return nil
        }

        sessions.removeAll { $0.id == id }

        return .session(CatalogEvent.sessionClosedWord, session, revision: nextRevision())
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
