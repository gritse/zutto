//
//  TabsAction.swift
//  Hangar
//

/// Everything that can change the tabs of one workspace.
nonisolated enum TabsAction: Equatable, Sendable {
    case addTab

    /// The person asked to close the tab. A tab with a running process is confirmed first.
    case requestCloseTab(WorkspaceTab.ID)

    /// Closes the tab without asking.
    case closeTab(WorkspaceTab.ID)
    case selectTab(WorkspaceTab.ID)

    /// Moves tabs in front of another one, or to the end when `before` is `nil`.
    case moveTabs([WorkspaceTab.ID], before: WorkspaceTab.ID?)

    /// The tab's terminal reported a new title.
    case titleChanged(WorkspaceTab.ID, String)
}
