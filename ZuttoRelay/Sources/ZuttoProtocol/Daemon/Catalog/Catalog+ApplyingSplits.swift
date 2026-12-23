//
//  Catalog+ApplyingSplits.swift
//  Zutto
//

// The `split` ask (version 2, `Catalog+Applying.swift`): a split is made, changed or
// taken away whole, as one layout, which covers whatever a Zutto does to it, a pane
// split or moved, two tabs merged, a pane taken out, a divider dragged. Returns the
// reply that refuses it, or `nil` when it was applied.
//
// The layout the split has already, once its ratios are kept, and a split taken
// away that is gone, are done with no event, so that asking again after a
// reconnection is safe.

nonisolated extension Catalog {
    mutating func applyToSplit(_ request: CatalogRequest, events: inout [CatalogEvent]) -> CatalogReply? {
        guard let id = request.split, Self.isID(id) else {
            return .refused(id: request.id, "the split's id is not a UUID")
        }

        guard let asked = request.layout else {
            removeSplit(id, events: &events)

            return nil
        }

        let split = CatalogSplit(id: id, layout: asked.kept)

        if let unfit = unfit(split) {
            return .notApplicable(id: request.id, unfit)
        }

        guard let index = splits.firstIndex(where: { $0.id == id }) else {
            splits.append(split)
            events.append(.split(CatalogEvent.splitChangedWord, split, revision: nextRevision()))

            return nil
        }

        guard splits[index] != split else {
            return nil
        }

        splits[index] = split
        events.append(.split(CatalogEvent.splitChangedWord, split, revision: nextRevision()))

        return nil
    }

    /// Why a split does not fit the catalog, in words, or `nil` when it does.
    private func unfit(_ split: CatalogSplit) -> String? {
        let panes = split.sessions

        guard (2...CatalogLimits.splitPanes).contains(panes.count) else {
            return "a split has 2 to \(CatalogLimits.splitPanes) panes"
        }

        guard Set(panes).count == panes.count else {
            return "a split names a session twice"
        }

        var workspaces: [String?] = []

        for pane in panes {
            guard let session = session(pane) else {
                return "no session \(pane)"
            }

            if let other = splits.first(where: { $0.id != split.id && $0.sessions.contains(pane) }) {
                return "session \(pane) is a pane of split \(other.id)"
            }

            workspaces.append(session.workspace)
        }

        // A session no workspace has is no tab, and no pane either.
        guard let first = workspaces.first, let workspace = first, workspaces.allSatisfy({ $0 == workspace }) else {
            return "a split's sessions are in one workspace"
        }

        return nil
    }

    private mutating func removeSplit(_ id: String, events: inout [CatalogEvent]) {
        guard let index = splits.firstIndex(where: { $0.id == id }) else {
            return
        }

        let split = splits.remove(at: index)

        events.append(.split(CatalogEvent.splitRemovedWord, split, revision: nextRevision()))
    }
}
