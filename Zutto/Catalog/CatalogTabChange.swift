//
//  CatalogTabChange.swift
//  Zutto
//

import ZuttoRelay

/// What the person asked of the tabs of a catalog's workspace, which the tabs of a
/// workspace cannot do alone: the catalog's sessions are the agent's, so the window
/// asks it, under ids it makes for what is new, and shows what the catalog will
/// (`WorkspacesState+CatalogAsking.swift`, `WorkspacesState+CatalogEditing.swift`).
nonisolated enum CatalogTabChange: Equatable, Sendable {
    /// A new tab, its shell in a directory, or in the home folder with `nil`.
    case newTab(directory: String?)

    /// A tab named, or, with `nil`, called after what runs in it again.
    case rename(WorkspaceTab.ID, to: String?)

    /// Tabs moved before another of the strip, or to its end with `nil`, keeping the
    /// order they had.
    case move([WorkspaceTab.ID], before: WorkspaceTab.ID?)

    /// A new pane beside a tab, its shell in a directory, or in the home folder with
    /// `nil`.
    case newPane(beside: WorkspaceTab.ID, direction: PaneDirection, directory: String?)

    /// A split made this layout, or, with `nil`, its panes made tabs of their own.
    case arrange(split: String, layout: CatalogSplitNode?)
}
