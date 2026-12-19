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

    /// Asks for a split to be this layout, or its panes tabs of their own.
    mutating func askToArrange(split: String, layout: CatalogSplitNode?, in id: Workspace.ID) -> [WorkspacesEffect] {
        guard let workspace = workspaces[id: id], workspace.catalog != nil, let machine = catalogMachine(of: workspace) else {
            return []
        }

        return askForChanges([{ .split(id: $0, split: split, layout: layout) }], on: machine)
    }
}
