//
//  Workspace+PaneFocus.swift
//  Zutto
//

import ZuttoRelay

// Which pane Select Pane goes to: the one before or after the focused one in the
// layout's order, going round at its ends, or the one that borders it on a side
// (`CatalogSplitNode.neighbour(of:toward:)`), as Ghostty's `goto_split`.

nonisolated extension Workspace {
    /// The pane a `goto_split` focuses, or `nil` when it focuses none: no split, or no
    /// pane on that side.
    func pane(selectedBy focus: PaneFocus) -> WorkspaceTab.ID? {
        let panes = shownTabs

        guard panes.count > 1, let focused = selectedTab, let index = panes.firstIndex(of: focused) else {
            return nil
        }

        switch focus {
        case .previous:
            return panes[(index - 1 + panes.count) % panes.count]

        case .next:
            return panes[(index + 1) % panes.count]

        case .left, .right, .up, .down:
            guard let direction = focus.direction, let session = session(of: focused), let split = split(of: focused) else {
                return nil
            }

            return split.layout.neighbour(of: session, toward: direction).flatMap(tab(ofSession:))
        }
    }
}
