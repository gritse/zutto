//
//  WorkspacesState+Arranging.swift
//  Zutto
//

import ZuttoRelay

// Whether split tabs can be arranged, the one place that decides it for the pane menu,
// the strip's menu and their commands: only in a catalog's workspace whose agent
// answers and may be asked, and only what changes the layout there. This Mac's
// workspaces in the old view have no catalog, and nothing of it is offered there.

nonisolated extension WorkspacesState {
    /// Whether a workspace's split tabs can be arranged now.
    func canArrange(in workspace: Workspace) -> Bool {
        guard workspace.catalog != nil, canAskCatalog(of: workspace), let machine = catalogMachine(of: workspace) else {
            return false
        }

        return mayAskForSessions(on: machine)
    }

    /// Whether asking for an arrangement would change something now.
    func allows(_ arrangement: SplitArrangement) -> Bool {
        guard let workspace = workspaces[id: arrangement.tab.workspace], canArrange(in: workspace) else {
            return false
        }

        return workspace.changes(by: arrangement)
    }

    /// What a pane's context menu can do for it.
    func paneMenu(for tab: WorkspaceTab.ID) -> PaneMenu {
        guard let workspace = workspaces[id: tab.workspace] else {
            return .none
        }

        let isInASplit = workspace.split(of: tab) != nil

        guard canArrange(in: workspace) else {
            return PaneMenu(isInASplit: isInASplit)
        }

        let moves = PaneDirection.allCases.filter { workspace.changes(by: .movePane(tab, $0)) }

        return PaneMenu(splits: canSplit(tab), moves: Set(moves), movesToNewTab: workspace.changes(by: .movePaneToNewTab(tab)), isInASplit: isInASplit)
    }

    /// The strip's entries with what their menus can do to split tabs: the entries
    /// each can be merged with, and whether it is a split to undo. None in a workspace
    /// whose split tabs cannot be arranged now.
    func arranging(_ entries: [TabStripEntry], in workspace: Workspace) -> [TabStripEntry] {
        guard canArrange(in: workspace) else {
            return entries
        }

        // The panes of each entry, worked out once for the whole strip.
        let panes = Dictionary(uniqueKeysWithValues: workspace.entries.map { ($0.id, $0.panes.count) })

        return entries.map { entry in
            var entry = entry
            let count = panes[entry.id] ?? 1

            entry.offersArranging = true
            entry.canUnsplit = count > 1
            entry.mergeTargets = entries.filter { other in
                other.id != entry.id && count + (panes[other.id] ?? 1) <= CatalogLimits.splitPanes
            }
            .map { TabStripMergeTarget(id: $0.id, label: $0.menuLabel) }

            return entry
        }
    }
}

nonisolated extension SplitArrangement {
    /// The tab it is asked on.
    var tab: WorkspaceTab.ID {
        switch self {
        case .movePane(let tab, _), .movePaneToNewTab(let tab), .unsplit(let tab), .merge(let tab, _): tab
        }
    }
}

nonisolated extension Workspace {
    /// Whether an arrangement changes the workspace's split tabs as the window shows
    /// them: a move that leaves the layout as it is, a pane that is in no split, two
    /// tabs that would have more panes than a split takes, do not.
    func changes(by arrangement: SplitArrangement) -> Bool {
        switch arrangement {
        case .movePane(let tab, let direction):
            guard let session = session(of: tab), let split = split(of: tab) else {
                return false
            }

            return split.layout.moving(session, toward: direction) != split.layout

        case .movePaneToNewTab(let tab), .unsplit(let tab):
            return split(of: tab) != nil

        case .merge(let tab, let other):
            guard let one = entry(of: tab), let two = entry(of: other), one != two else {
                return false
            }

            return one.panes.count + two.panes.count <= CatalogLimits.splitPanes
        }
    }
}

nonisolated extension TabStripEntry {
    /// What a menu calls the entry: its label, of two panes both, as the strip shows
    /// them.
    var menuLabel: String {
        guard case .pair(let first, let second) = content else {
            return label
        }

        return first.label + " | " + second.label
    }
}
