//
//  Catalog+Keeping.swift
//  Zutto
//

// What the agent changes in the catalog by itself, not asked by a Zutto: the end of
// a holder, a restart, and what the agent learns of a session. Each counts as a
// change with the next revision and returns its event, or `nil` when nothing
// changed. And the sessions no workspace has, which an older agent made, taken away.

public nonisolated extension Catalog {
    /// Takes away the sessions that no workspace has, which an agent's per-build
    /// socket's `start` made before Zutto stopped asking it (0.6): no Zutto shows
    /// them, and nothing starts them again. Their holders are none of the catalog's
    /// then, and the reconciler ends them. One change with the next revision and no
    /// event, as whoever subscribes to a daemon that just opened the catalog gets a
    /// snapshot. Whether there were any.
    mutating func removeUnfiled() -> Bool {
        guard sessions.contains(where: { $0.workspace == nil }) else {
            return false
        }

        sessions.removeAll { $0.workspace == nil }
        takeClosedSessionsOutOfSplits()
        _ = nextRevision()

        return true
    }

    /// The holder of a session ended: the session stays, as ended, with why.
    mutating func end(session id: String, because reason: CatalogEndReason = .lost) -> CatalogEvent? {
        change(session: id, CatalogEvent.sessionEndedWord) {
            $0.state = .ended
            $0.endReason = reason
        }
    }

    /// A session that ended has a holder again.
    mutating func restart(session id: String) -> CatalogEvent? {
        change(session: id, CatalogEvent.sessionRestartedWord) {
            $0.state = .running
            $0.endReason = nil
        }
    }

    /// The directory a session's shell was last seen in.
    mutating func set(directory: String?, session id: String) -> CatalogEvent? {
        change(session: id, CatalogEvent.sessionChangedWord) { $0.directory = Self.kept(directory) }
    }

    /// The directory a session's shell is in now, kept without a revision and
    /// without an event: a Zutto has it from the `facts` events, and the file only
    /// for where a new shell of the session starts. Whether it changed.
    mutating func keep(directory: String, session id: String) -> Bool {
        guard let index = sessions.firstIndex(where: { $0.id == id }), let kept = Self.kept(directory), sessions[index].directory != kept else {
            return false
        }

        sessions[index].directory = kept

        return true
    }

    /// Closes a session whose shell ended by itself with no window to see it, as a
    /// window closes its tab then.
    mutating func close(session id: String) -> CatalogEvent? {
        var events: [CatalogEvent] = []

        closeSession(id, events: &events)

        return events.first
    }

    /// The Claude Code session that runs in a session, or `nil` for none. A name
    /// longer than a name may be is cut short, at a character.
    mutating func set(claude: CatalogClaude?, session id: String) -> CatalogEvent? {
        var claude = claude

        if let name = claude?.name {
            claude?.name = CatalogLimits.kept(name, bytes: CatalogLimits.textBytes)
        }

        return change(session: id, CatalogEvent.sessionChangedWord) { [claude] in $0.claude = claude }
    }

    /// What a tracker of the program in a session found of it (`claude`), taken from
    /// the session as the tracker hands it back; nothing else of it.
    mutating func set(trackedIn tracked: CatalogSession) -> CatalogEvent? {
        set(claude: tracked.claude, session: tracked.id)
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
