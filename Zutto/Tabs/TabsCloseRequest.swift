//
//  TabsCloseRequest.swift
//  Zutto
//

/// Tabs the person asked to close. The tabs reducer closes nothing on a request: it
/// hands this to the window, which asks first when something still runs in them, and
/// has one such question open at a time.
nonisolated enum TabsCloseRequest: Equatable, Sendable {
    case tab(WorkspaceTab.ID)

    /// Several tabs of the workspace at once. Never none.
    ///
    /// - Parameter keeping: The tab the person chose the command on, which stays, and
    ///   is selected afterwards when the selected tab is among those that close; `nil`
    ///   when the tabs are a split's panes that all close.
    case tabs([WorkspaceTab.ID], keeping: WorkspaceTab.ID?)

    /// The tabs to close.
    var tabs: [WorkspaceTab.ID] {
        switch self {
        case .tab(let tab): [tab]
        case .tabs(let tabs, _): tabs
        }
    }
}
