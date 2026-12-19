//
//  WorkspacesState+CatalogSplitting.swift
//  Zutto
//

import ZuttoRelay

// What the person asks of a catalog's splits, asked and shown as every change to a
// catalog is (`WorkspacesState+CatalogEditing`): a new pane is a new session, right
// after the last session of the tab's entry, and the split it makes or grows
// (`askForCatalogSession`); a divider dragged is the split's layout with the ratio it
// came to. Split ids are made from the window's seed, as session ids are.

nonisolated extension WorkspacesState {
    /// Asks for a new pane beside a tab, focused once it is shown: a session in the
    /// tab's workspace, and the split. Nothing for a tab that cannot split
    /// (`canSplit`).
    mutating func askForPane(beside tab: WorkspaceTab.ID, direction: PaneDirection, directory: String?) -> [WorkspacesEffect] {
        guard canSplit(tab), let workspace = workspaces[id: tab.workspace], let ref = workspace.catalog else {
            return []
        }

        guard let machine = catalogMachine(of: workspace), let view = catalog.machines[machine]?.view, let pane = workspace.session(of: tab) else {
            return []
        }

        let existing = workspace.split(of: tab).flatMap { view.split($0.id) }

        // Right after the entry's last session, so that a pane taken out later lands
        // beside its tab.
        let order = view.sessions(in: ref.workspace).map(\.id)
        let last = (workspace.entry(of: tab)?.panes ?? [tab]).compactMap(workspace.session(of:)).compactMap { order.firstIndex(of: $0) }.max()

        return askForCatalogSession(in: workspace.id, directory: directory, at: last.map { $0 + 1 }) { session, known in
            guard let split = existing?.id ?? known.makeID() else {
                return []
            }

            let layout = existing?.layout.inserting(session, beside: pane, direction: direction) ?? .pair(pane, session, direction: direction)

            return [known.ask { .split(id: $0, split: split, layout: layout) }]
        }
    }

    /// Asks for split tabs to be arranged, worked out from the catalog's own layouts
    /// and order, as the agent will apply it; nothing when it changes nothing
    /// (`allows`). A pane moved to a new tab is focused once it is shown.
    mutating func askToArrange(_ arrangement: SplitArrangement) -> [WorkspacesEffect] {
        guard allows(arrangement), let workspace = workspaces[id: arrangement.tab.workspace], let ref = workspace.catalog else {
            return []
        }

        guard let machine = catalogMachine(of: workspace), let view = catalog.machines[machine]?.view else {
            return []
        }

        let order = view.sessions(in: ref.workspace).map(\.id)

        switch arrangement {
        case .movePane(let tab, let direction):
            guard let session = workspace.session(of: tab), let split = Self.split(holding: session, in: view) else {
                return []
            }

            return askToArrange(split: split.id, layout: split.layout.moving(session, toward: direction), in: workspace.id)

        case .movePaneToNewTab(let tab):
            guard let session = workspace.session(of: tab), let split = Self.split(holding: session, in: view) else {
                return []
            }

            // Right after the split's last other session.
            let rest = split.layout.removing(session)
            let others = Set(split.sessions).subtracting([session])
            let after = order.lastIndex(where: others.contains).map { order[($0 + 1)...] } ?? []
            let anchor = after.first { $0 != session }
            let moves = CatalogEditing.moves(of: [session], before: anchor, in: order)
            let requests = [Self.splitRequest(split.id, rest)] + moves.map { Self.moveRequest($0, in: ref.workspace) }
            let effects = askForChanges(requests, on: machine)

            if let index = workspaces.firstIndex(id: workspace.id), let moved = workspaces[index].tab(ofSession: session) {
                workspaces[index].selectedTab = moved
            }

            return effects

        case .unsplit(let tab):
            guard let session = workspace.session(of: tab), let split = Self.split(holding: session, in: view) else {
                return []
            }

            return askToArrange(split: split.id, layout: nil, in: workspace.id)

        case .merge(let tab, let other):
            return askToMerge(tab, with: other, in: workspace, order: order, view: view, on: machine)
        }
    }

    /// Asks for two tabs to be one: the first keeps its place and its split's id, on
    /// the left, the other's panes on its right and its sessions right after the
    /// first's. A split the other was is undone first, as a session is a pane of one
    /// split at most.
    private mutating func askToMerge(
        _ tab: WorkspaceTab.ID,
        with other: WorkspaceTab.ID,
        in workspace: Workspace,
        order: [String],
        view: Catalog,
        on machine: CatalogMachine
    ) -> [WorkspacesEffect] {
        guard let ref = workspace.catalog, let first = workspace.entry(of: tab), let second = workspace.entry(of: other) else {
            return []
        }

        let firstSessions = first.panes.compactMap(workspace.session(of:))
        let secondSessions = second.panes.compactMap(workspace.session(of:))

        guard let one = firstSessions.first, let two = secondSessions.first else {
            return []
        }

        let firstSplit = Self.split(holding: one, in: view)
        let secondSplit = Self.split(holding: two, in: view)

        guard let id = firstSplit?.id ?? secondSplit?.id ?? catalog.machines[machine]?.makeID() else {
            return []
        }

        let left = firstSplit?.layout ?? .pane(session: one)
        let right = secondSplit?.layout ?? .pane(session: two)
        let layout = CatalogSplitNode.joining(left, with: right, toward: .right)

        var requests: [(Int) -> CatalogRequest] = []

        if let secondSplit, secondSplit.id != id {
            requests.append(Self.splitRequest(secondSplit.id, nil))
        }

        requests.append(Self.splitRequest(id, layout))

        // The other's sessions right after the first's last one.
        let moving = Set(secondSessions)
        let last = order.lastIndex(where: Set(firstSessions).contains)
        let anchor = last.flatMap { order[($0 + 1)...].first { !moving.contains($0) } }

        requests += CatalogEditing.moves(of: order.filter(moving.contains), before: anchor, in: order).map { Self.moveRequest($0, in: ref.workspace) }

        return askForChanges(requests, on: machine)
    }

    /// The split of a catalog that shows a session.
    private static func split(holding session: String, in catalog: Catalog) -> CatalogSplit? {
        catalog.splits.first { $0.sessions.contains(session) }
    }

    /// A split asked to be a layout, or gone, as a layout of one pane is no split.
    private static func splitRequest(_ split: String, _ layout: CatalogSplitNode?) -> (Int) -> CatalogRequest {
        let layout = layout.flatMap { node -> CatalogSplitNode? in
            if case .split = node {
                return node
            }

            return nil
        }

        return { .split(id: $0, split: split, layout: layout) }
    }

    /// A session moved within its workspace.
    private static func moveRequest(_ move: (id: String, index: Int), in workspace: String) -> (Int) -> CatalogRequest {
        { .move(id: $0, workspace: workspace, session: move.id, to: move.index) }
    }

    /// Asks for a split to be this layout, or its panes tabs of their own.
    mutating func askToArrange(split: String, layout: CatalogSplitNode?, in id: Workspace.ID) -> [WorkspacesEffect] {
        guard let workspace = workspaces[id: id], workspace.catalog != nil, let machine = catalogMachine(of: workspace) else {
            return []
        }

        return askForChanges([{ .split(id: $0, split: split, layout: layout) }], on: machine)
    }
}
