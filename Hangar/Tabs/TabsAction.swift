//
//  TabsAction.swift
//  Hangar
//

/// Everything that can change the tabs of one workspace.
nonisolated enum TabsAction: Equatable, Sendable {
    case addTab
    case closeTab(WorkspaceTab.ID)
    case selectTab(WorkspaceTab.ID)

    /// Moves tabs in front of another one, or to the end when `before` is `nil`.
    case moveTabs([WorkspaceTab.ID], before: WorkspaceTab.ID?)

    /// The tab's terminal reported a new title.
    case titleChanged(WorkspaceTab.ID, String)
}
