//
//  Catalog+Splits.swift
//  Zutto
//

// The splits of a catalog (`CatalogSplit`), and what a change to its sessions does
// to them. That is worked out the same way by the agent, when it applies a request
// or changes the catalog by itself, and by a subscriber, when it follows the event,
// so that no event is told for it: a session that closes, alone or with its
// workspace, is taken out of its split, and a session moved to another workspace
// takes the rest of its split along.

public nonisolated extension Catalog {
    /// The split with this id.
    func split(_ id: String) -> CatalogSplit? {
        splits.first { $0.id == id }
    }

    /// The split a session is a pane of, or `nil` when it is a tab of its own.
    func split(of session: String) -> CatalogSplit? {
        splits.first { $0.sessions.contains(session) }
    }
}

nonisolated extension Catalog {
    /// Takes the sessions the catalog does not have any more out of its splits: the
    /// node a pane was in is replaced by the other one, and a split left with one
    /// pane is gone.
    mutating func takeClosedSessionsOutOfSplits() {
        let kept = Set(sessions.map(\.id))

        splits = splits.compactMap { split in
            guard let layout = split.layout.keeping({ kept.contains($0) }), case .split = layout else {
                return nil
            }

            return CatalogSplit(id: split.id, layout: layout)
        }
    }

    /// Brings the other panes of a session's split to the session's workspace, after
    /// the session moved there: right after it, in the order they had among the
    /// sessions. A move within the workspace brings nothing, as they are there.
    mutating func bringSplit(of id: String) {
        guard let split = split(of: id), let moved = session(id) else {
            return
        }

        let panes = Set(split.sessions)
        let others = sessions.filter { $0.id != id && panes.contains($0.id) && $0.workspace != moved.workspace }

        guard !others.isEmpty else {
            return
        }

        sessions.removeAll { others.map(\.id).contains($0.id) }

        guard var place = sessions.firstIndex(where: { $0.id == id }) else {
            return
        }

        for var other in others {
            other.workspace = moved.workspace
            place += 1
            sessions.insert(other, at: place)
        }
    }
}
