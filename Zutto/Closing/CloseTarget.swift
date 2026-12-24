//
//  CloseTarget.swift
//  Zutto
//

/// Something a person can ask to close, together with whatever is running in it.
nonisolated enum CloseTarget: Equatable, Sendable {
    case tab(WorkspaceTab.ID)

    /// Several tabs of one workspace at once.
    ///
    /// - Parameter keeping: The tab the person chose the command on, which stays, and
    ///   is selected afterwards when the selected tab is among those that close; `nil`
    ///   for every pane of a split.
    case tabs([WorkspaceTab.ID], keeping: WorkspaceTab.ID?)

    case workspace(Workspace.ID)

    /// The app itself: quitting it, or closing its window, which quits it.
    case app

    /// Every session and workspace of this Mac, and Zutto with them: "End All
    /// Sessions and Quit". The question names the machines in the list, whose
    /// sessions are left running, and says how many sessions older Zuttos left on
    /// this Mac, which the person may end too.
    case everything(otherMachines: [String], leftovers: Int)

    /// This Mac's sessions from before an update, started again under the Zutto Agent
    /// that runs now: "Restart Sessions From Before the Update…". The question says
    /// how many tabs, whether this Mac has others, which are left, whether Claude
    /// Code is brought back, as the setting says, and which programs are started
    /// again.
    ///
    /// - Parameters:
    ///   - tabs: The tabs asked about, whose sessions alone a yes is for.
    ///   - programs: The programs that come back with their tabs, as the config lists
    ///     them: the window does not know which tab ran one.
    case renewal(tabs: [WorkspaceTab.ID], others: Bool, resumesClaude: Bool, programs: [String])

    /// Whether it is every session of this Mac.
    var isEverything: Bool {
        if case .everything = self {
            return true
        }

        return false
    }

    /// Whether it is this Mac's sessions from before an update.
    var isRenewal: Bool {
        if case .renewal = self {
            return true
        }

        return false
    }

    /// Whether the person is asked whatever runs in it: what is on the screens is lost
    /// in any case.
    var isAskedWhateverRuns: Bool {
        isEverything || isRenewal
    }

    /// The tabs the person asked to close, as what the question is about.
    init(_ request: TabsCloseRequest) {
        switch request {
        case .tab(let tab): self = .tab(tab)
        case .tabs(let tabs, let kept): self = .tabs(tabs, keeping: kept)
        }
    }
}
