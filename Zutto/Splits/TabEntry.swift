//
//  TabEntry.swift
//  Zutto
//

/// One entry of a workspace's tab strip: a tab of its own, or the panes of a split,
/// which the strip shows as one tab and the window as one pane area.
nonisolated struct TabEntry: Identifiable, Equatable, Sendable {
    /// The earliest of its tabs in the workspace's order, where the entry stands in
    /// the strip. It stays while the focus moves between the panes.
    let id: WorkspaceTab.ID

    /// Its tabs: the one tab, or the panes in the layout's order.
    let panes: [WorkspaceTab.ID]

    /// Whether it is a split, of two panes or more.
    var isSplit: Bool {
        panes.count > 1
    }
}
