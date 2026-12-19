//
//  WorkspacesState+SplitResize.swift
//  Zutto
//

import ZuttoRelay

// A divider dragged: kept in the window while the drag goes on, the panes following
// it, and asked once when it ends, as the catalog's own layout of the split with the
// new ratio. A drag whose split went, or whose panes changed meanwhile, is forgotten:
// its view may never say that it ended.

nonisolated extension WorkspacesState {
    /// Lays a divider's new place over the split on screen.
    mutating func resizeSplit(_ id: String, at path: [SplitBranch], to ratio: Double) {
        guard let split = splitOnScreen, split.id == id else {
            return
        }

        splitResize = SplitResize(split: id, path: path, ratio: CatalogSplitNode.keptRatio(ratio), sessions: split.sessions)
    }

    /// Asks for the split with the ratio the drag came to, once, built from the
    /// catalog's own layout of it; nothing when that is not the layout the drag was
    /// over, or the ratio is the one it has.
    mutating func endSplitResize() -> [WorkspacesEffect] {
        guard let resize = splitResize, let workspace = selectedWorkspace, let machine = catalogMachine(of: workspace) else {
            splitResize = nil

            return []
        }

        splitResize = nil

        guard let split = catalog.machines[machine]?.view?.split(resize.split), split.sessions == resize.sessions else {
            return []
        }

        let layout = split.layout.settingRatio(resize.ratio, at: resize.path)

        guard layout != split.layout else {
            return []
        }

        return askToArrange(split: split.id, layout: layout, in: workspace.id)
    }

    /// Forgets a drag whose split is not on screen any more, or has other panes now.
    mutating func forgetStaleSplitResize() {
        guard let resize = splitResize else {
            return
        }

        if splitOnScreen?.id != resize.split || splitOnScreen?.sessions != resize.sessions {
            splitResize = nil
        }
    }

    /// The split of the focused tab, the one the panes on screen are.
    private var splitOnScreen: CatalogSplit? {
        guard let workspace = selectedWorkspace else {
            return nil
        }

        return workspace.selectedTab.flatMap(workspace.split(of:))
    }
}
