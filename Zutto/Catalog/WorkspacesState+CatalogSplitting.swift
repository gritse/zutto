//
//  WorkspacesState+CatalogSplitting.swift
//  Zutto
//

import ZuttoRelay

// What the person asks of a catalog's splits, asked and shown as every change to a
// catalog is (`WorkspacesState+CatalogEditing`): a new pane is a new session, right
// after the last session of the tab's entry, and the split it makes or grows; a
// divider dragged is the split's layout with the ratio it came to. Split ids are made
// from the window's seed, as session ids are.

nonisolated extension WorkspacesState {
    /// Asks for a new pane beside a tab, focused once it is shown: a session in the
    /// tab's workspace, and the split.
    mutating func askForPane(beside tab: WorkspaceTab.ID, direction: PaneDirection, directory: String?) -> [WorkspacesEffect] {
        guard let workspace = workspaces[id: tab.workspace], let ref = workspace.catalog, let machine = catalogMachine(of: workspace) else {
            return []
        }

        guard let pane = workspace.session(of: tab), let entry = workspace.entry(of: tab) else {
            return []
        }

        guard var known = catalog.machines[machine], known.phase == .ready, mayAskForSessions(on: machine), let view = known.view else {
            return []
        }

        guard let session = known.makeID() else {
            return []
        }

        let existing = workspace.split(of: tab).flatMap { view.split($0.id) }

        guard let split = existing?.id ?? known.makeID() else {
            return []
        }

        let layout = existing?.layout.inserting(session, beside: pane, direction: direction) ?? .pair(pane, session, direction: direction)

        // Right after the entry's last session, so that a pane taken out later lands
        // beside its tab.
        let order = view.sessions(in: ref.workspace).map(\.id)
        let last = entry.panes.compactMap { workspace.session(of: $0) }.compactMap { order.firstIndex(of: $0) }.max()
        let index = last.map { $0 + 1 }

        let create = known.ask { .create(id: $0, session: session, in: ref.workspace, directory: Self.fitting(directory), at: index) }
        let splitting = known.ask { .split(id: $0, split: split, layout: layout) }
        let requests = [create, splitting]

        catalog.machines[machine] = known

        let effects = mirrorCatalog(of: machine)

        if let index = workspaces.firstIndex(id: tab.workspace), let added = workspaces[index].tab(ofSession: session) {
            workspaces[index].selectedTab = added
        }

        return requests.map { .catalog(.send(machine, $0)) } + effects
    }

    /// Asks for a split to be this layout, or its panes tabs of their own.
    mutating func askToArrange(split: String, layout: CatalogSplitNode?, in id: Workspace.ID) -> [WorkspacesEffect] {
        guard let workspace = workspaces[id: id], workspace.catalog != nil, let machine = catalogMachine(of: workspace) else {
            return []
        }

        return askForChanges([{ .split(id: $0, split: split, layout: layout) }], on: machine)
    }
}
