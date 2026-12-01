//
//  CloseTarget.swift
//  Hangar
//

/// Something a person can ask to close, together with whatever is running in it.
nonisolated enum CloseTarget: Equatable, Sendable {
    case tab(WorkspaceTab.ID)

    /// Several tabs of one workspace at once.
    ///
    /// - Parameter keeping: The tab the person chose the command on, which stays and is
    ///   selected afterwards.
    case tabs([WorkspaceTab.ID], keeping: WorkspaceTab.ID)

    case workspace(Workspace.ID)

    /// The app itself: quitting it, or closing its window, which quits it.
    case app

    /// The tabs the person asked to close, as what the question is about.
    init(_ request: TabsCloseRequest) {
        switch request {
        case .tab(let tab): self = .tab(tab)
        case .tabs(let tabs, let kept): self = .tabs(tabs, keeping: kept)
        }
    }
}
