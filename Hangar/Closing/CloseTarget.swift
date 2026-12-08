//
//  CloseTarget.swift
//  Hangar
//

/// Something a person can ask to close, together with whatever is running in it.
nonisolated enum CloseTarget: Equatable, Sendable {
    case tab(WorkspaceTab.ID)

    /// Several tabs of one workspace at once.
    ///
    /// - Parameter keeping: The tab the person chose the command on, which stays, and
    ///   is selected afterwards when the selected tab is among those that close.
    case tabs([WorkspaceTab.ID], keeping: WorkspaceTab.ID)

    case workspace(Workspace.ID)

    /// The app itself: quitting it, or closing its window, which quits it.
    case app

    /// Every session and workspace of this Mac, and Hangar with them: "End All
    /// Sessions and Quit". The question names the machines in the list, whose
    /// sessions are left running, and says how many sessions older Hangars left on
    /// this Mac, which the person may end too.
    case everything(otherMachines: [String], leftovers: Int)

    /// Whether it is every session of this Mac.
    var isEverything: Bool {
        if case .everything = self {
            return true
        }

        return false
    }

    /// The tabs the person asked to close, as what the question is about.
    init(_ request: TabsCloseRequest) {
        switch request {
        case .tab(let tab): self = .tab(tab)
        case .tabs(let tabs, let kept): self = .tabs(tabs, keeping: kept)
        }
    }
}
