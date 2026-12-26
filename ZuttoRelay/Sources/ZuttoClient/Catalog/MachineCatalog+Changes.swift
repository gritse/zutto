//
//  MachineCatalog+Changes.swift
//  Zutto
//

import Foundation
import ZuttoProtocol

// What an app asks of a machine's agent that changes something the catalog has, by
// the catalog's ids alone: a name, where tabs stand in their strip or in which
// workspace, and where workspaces and folders stand in the list. It is asked in two
// steps. A function says what the change is, as the requests it takes, in order, each
// still to be numbered; none when there is nothing to ask: a name of which nothing is
// left, a place that is gone, an order that stays as it is. `askForChanges` then asks
// them, but only those that change what the catalog shows, and none when together
// they leave it as it is, so that a change cannot undo another Zutto's.
//
// The two are apart because an app tells them apart: what is nothing to ask is
// nothing at all, while after what was asked and changed nothing an app may still
// put back what it shows. What makes, ends or starts something is asked in one step
// (`MachineCatalog+Asking`).

nonisolated extension MachineCatalog {
    /// A workspace named as the person typed it, cut as the agent takes a name
    /// (`CatalogEditing.name`), or, with `nil`, called after its first tab again.
    /// Nothing for a name of which nothing is left, which would take the name away.
    public static func renaming(workspace: String, to typed: String?) -> [(Int) -> CatalogRequest] {
        guard let typed else {
            return [{ .rename(id: $0, workspace: workspace, to: nil) }]
        }

        guard let name = CatalogEditing.name(typed) else {
            return []
        }

        return [{ .rename(id: $0, workspace: workspace, to: name) }]
    }

    /// A tab named as the person typed it, cut as the agent takes a name
    /// (`CatalogEditing.name`), or, with `nil`, called after what runs in it again.
    /// Nothing for a name of which nothing is left, which would take the name away.
    public static func renaming(session: String, in workspace: String, to typed: String?) -> [(Int) -> CatalogRequest] {
        guard let typed else {
            return [{ .rename(id: $0, workspace: workspace, session: session, to: nil) }]
        }

        guard let name = CatalogEditing.name(typed) else {
            return []
        }

        return [{ .rename(id: $0, workspace: workspace, session: session, to: name) }]
    }

    /// Tabs of a workspace moved before another of it, or to its end with `nil`,
    /// keeping the order they have: a `move` for each, with its index once those
    /// before it moved (`CatalogEditing.moves`). A session that is not in the
    /// workspace is left out, and nothing is asked when the order would stay.
    public func moving(sessions: [String], before anchor: String?, in workspace: String) -> [(Int) -> CatalogRequest] {
        guard let view else {
            return []
        }

        let moves = CatalogEditing.moves(of: sessions, before: anchor, in: view.sessions(in: workspace).map(\.id))

        return moves.map { move in
            { (id: Int) in CatalogRequest.move(id: id, workspace: workspace, session: move.id, to: move.index) }
        }
    }

    /// Tabs of the catalog's other workspaces moved to the end of one, from workspace
    /// to workspace in the order of the list, and in the order of the strip within
    /// each. A pane takes its whole split along, which arrives as the same split: one
    /// `move`, of the split's earliest session, which the agent takes the other panes
    /// along with, right after it. A session of the workspace itself stays where it
    /// is. A session whose id is no UUID is passed over, as it is no tab: no socket
    /// could be named by it.
    public func moving(sessions: [String], toEndOf workspace: String) -> [(Int) -> CatalogRequest] {
        guard let view else {
            return []
        }

        let picked = Set(sessions)
        var place = view.sessions(in: workspace).count
        var requests: [(Int) -> CatalogRequest] = []

        for source in view.listedWorkspaces where source.id != workspace {
            let order = view.sessions(in: source.id).map(\.id).filter { UUID(uuidString: $0) != nil }
            var placed: Set<String> = []

            for session in order where !placed.contains(session) {
                // The strip's entry: a tab alone, or the panes of its split that are here.
                let panes = view.split(of: session)?.sessions.filter(order.contains) ?? []
                let entry = panes.count > 1 ? panes : [session]

                placed.formUnion(entry)

                guard entry.contains(where: picked.contains) else {
                    continue
                }

                let index = place

                requests.append { CatalogRequest.move(id: $0, workspace: workspace, session: session, to: index) }
                place += entry.count
            }
        }

        return requests
    }

    /// Panes moved to a place of a workspace's strip, before another pane there or
    /// to its end with `nil`, from that workspace and from the catalog's others: for
    /// an app that lists every pane as a row of its own and is handed any of them,
    /// where a tab alone is a pane too. From workspace to workspace in the order of
    /// the list, and in the order of the strip within each.
    ///
    /// It differs from `moving(sessions:before:in:)` and `moving(sessions:toEndOf:)`,
    /// which the Mac's window calls with the whole entries of its strip, in this:
    ///
    /// - A pane takes its whole split along within the workspace too, where
    ///   `moving(sessions:before:in:)` moves the sessions it is handed and no other.
    /// - A place before a later pane of a split is the place before that split: no
    ///   tab is put between two panes, where a Zutto that lists a split as one entry,
    ///   at its earliest session, would show it elsewhere.
    /// - A place before a tab that moves itself is the place before the next tab that
    ///   stays, as for the list's items, and not the end.
    /// - Tabs come from other workspaces to any place, not to the end alone.
    /// - Nothing is asked for a place that is gone: a workspace the catalog does not
    ///   have, or a tab that is not in it.
    ///
    /// Within the workspace each pane has a `move` of its own, as the agent brings a
    /// split along only to another workspace; from another workspace it is one `move`,
    /// of the split's earliest session. Each index is the one the agent finds once
    /// the moves before it were made, which are made here on a copy of the catalog to
    /// find it. A session whose id is no UUID is passed over, as it is no tab. None
    /// when the sessions would stay as they are.
    public func moving(panes sessions: [String], before anchor: String?, into workspace: String) -> [(Int) -> CatalogRequest] {
        guard let view, view.workspace(workspace) != nil else {
            return []
        }

        let picked = Set(sessions)

        // A strip's entries: a tab alone, or the panes of its split that are in the
        // workspace, in the strip's order, where the first of them stands.
        func entries(of strip: String) -> [[String]] {
            let order = view.sessions(in: strip).map(\.id).filter { UUID(uuidString: $0) != nil }
            var placed: Set<String> = []
            var entries: [[String]] = []

            for session in order where !placed.contains(session) {
                let panes = Set(view.split(of: session)?.sessions ?? [])
                let entry = panes.isEmpty ? [session] : order.filter(panes.contains)

                placed.formUnion(entry)
                entries.append(entry)
            }

            return entries
        }

        func isPicked(_ entry: [String]) -> Bool {
            entry.contains(where: picked.contains)
        }

        // The session to stand before: the first of the entry the place names, or
        // of the next one that stays.
        var before: String?

        if let anchor {
            let there = entries(of: workspace)

            guard let index = there.firstIndex(where: { $0.contains(anchor) }) else {
                return []
            }

            before = there[index...].first { !isPicked($0) }?.first
        }

        var moved = view
        var requests: [(Int) -> CatalogRequest] = []

        for source in view.listedWorkspaces {
            for entry in entries(of: source.id) where isPicked(entry) {
                for session in source.id == workspace ? entry : Array(entry.prefix(1)) {
                    let others = moved.sessions(in: workspace).map(\.id).filter { $0 != session }
                    let index = before.flatMap { others.firstIndex(of: $0) } ?? others.count
                    let request = { (id: Int) in CatalogRequest.move(id: id, workspace: workspace, session: session, to: index) }

                    _ = moved.apply(request(0), socketFolder: "")
                    requests.append(request)
                }
            }
        }

        return moved.sessions == view.sessions ? [] : requests
    }

    /// Workspaces and folders moved to a place of the list: into a folder, or to the
    /// top level with `nil`, before another item there, or to its end with `nil`,
    /// keeping the order they are listed in: those that are in the place's folder
    /// first, then those that come from elsewhere (`CatalogEditing.placements`). Each
    /// `move`'s index counts the workspaces and folders where it lands, once those
    /// before it moved. An item that moves itself is no item to stand before: the
    /// next one that stays is. What the catalog does not have is left out, and
    /// nothing is asked for a place that is gone: its folder, or the item to stand
    /// before.
    ///
    /// Each `move` names the folder it goes to, empty for the top level, also when it
    /// is in it already: without one it would be about wherever the item is once the
    /// agent reads it, and the index for a place another Zutto took it away from
    /// meanwhile.
    public func moving(items: [String], before: String?, inFolder folder: String?) -> [(Int) -> CatalogRequest] {
        guard let view, folder.map({ view.folder($0) != nil }) ?? true else {
            return []
        }

        let picked = Set(items)
        let moving = view.listed.filter { picked.contains($0.id) }
        let siblings = view.siblings(in: folder).map(\.id)
        var anchor: String?

        if let before {
            guard let index = siblings.firstIndex(of: before) else {
                return []
            }

            anchor = siblings[index...].first { !picked.contains($0) }
        }

        let folders = Set(moving.compactMap(\.folder?.id))
        let placements = CatalogEditing.placements(of: moving.map(\.id), before: anchor, among: siblings)

        return placements.map { placement in
            { (id: Int) -> CatalogRequest in
                folders.contains(placement.id)
                    ? .move(id: id, folder: placement.id, into: folder, to: placement.index)
                    : .move(id: id, workspace: placement.id, into: folder, to: placement.index)
            }
        }
    }

    /// What the catalog, as it is shown, would refuse of these changes, made one
    /// after the other, in the words its agent would answer with, as both go by the
    /// same rules; `nil` when it takes them all. `askForChanges` leaves such a change
    /// out without a word, as one that changes nothing: an app that has to say why
    /// nothing happened asks here first.
    public func wordsRefusing(_ requests: [(Int) -> CatalogRequest]) -> String? {
        guard var shown = view else {
            return nil
        }

        for request in requests {
            let reply = shown.apply(request(0), socketFolder: "").reply

            if reply.status != SessionExitStatus.done {
                return Self.words(refusing: reply)
            }
        }

        return nil
    }

    /// What an agent refused a change with: its words, or its status where it gave
    /// none.
    static func words(refusing reply: CatalogReply) -> String {
        reply.message ?? words(refusingWith: reply.status)
    }

    /// What is said of a refusal that has no words: its status. For an app too
    /// that cleans an agent's words for a person and has none left then.
    public static func words(refusingWith status: Int32?) -> String {
        "status \(status ?? 0)"
    }

    /// Asks for changes, in order: each gets the next number and waits for its reply
    /// among the pending ones, so that it is laid over the catalog at once. A change
    /// that leaves the catalog as it shows it is not asked, nor are changes that
    /// together leave it so; nothing is asked before the first snapshot.
    ///
    /// A maker is called twice: once with 0, to see what its request would change,
    /// and once with its number when it is asked. So it only builds its request, and
    /// does nothing else.
    ///
    /// - Returns: What was asked, for whoever asked to send, in that order.
    public mutating func askForChanges(_ requests: [(Int) -> CatalogRequest]) -> [CatalogRequest] {
        guard let view else {
            return []
        }

        var changed = view
        var changing: [(Int) -> CatalogRequest] = []

        for request in requests where !changed.apply(request(0), socketFolder: "").events.isEmpty {
            changing.append(request)
        }

        guard changed.items != view.items || changed.sessions != view.sessions || changed.splits != view.splits else {
            return []
        }

        return changing.map { ask($0) }
    }
}
