//
//  TabFacts.swift
//  ZuttoEngine
//

/// What the rules of an open tab need of the rest of the state, for one tab: its
/// machine, its machine's catalog and connection, and whether the app is there.
/// `mobileReduce` makes it (`MobileState.facts(of:)`), so that the tab's reducer
/// knows no catalog and no connection.
nonisolated struct TabFacts: Equatable, Sendable {
    /// Whether the app is in front.
    var isThere = false

    /// Whether the tab's machine is in the list of machines.
    var isMachineListed = false

    /// Whether the machine's list of tabs is known in this run.
    var isListKnown = false

    /// Whether the tab is in that list.
    var isListed = false

    /// Why the tab's session ended, when it did and is not being started again.
    var ending: WorkspaceTab.Ending?

    /// Whether the tab's session runs, as its machine's catalog has it, and its
    /// holder is not being started at this app's request: what the shared rules
    /// take as `sessionRuns`.
    var sessionRuns = false

    /// Whether the tab is gone: its machine is no longer listed, or its machine's
    /// list is known and the tab is not in it.
    var isGone: Bool {
        !isMachineListed || isListKnown && !isListed
    }

    /// Whether a tab that is shown attaches now: its session runs, its machine is
    /// reached, and the app is in front.
    var canAttach: Bool {
        sessionRuns && isMachineReached && isThere
    }

    /// Whether the machine is reached, as its agent's follower knows, with a list
    /// that is known.
    var isMachineReached = false

    /// Whether the machine's agent answers, so that a session can be asked to start.
    var canBeAsked = false

    /// Whether the machine's link is there and not in doubt.
    var isLinkSure = false

    /// Why the machine is not connected, while it is in trouble.
    var trouble: Trouble?

    /// Whether another Zutto shows the tab, as its machine's agent said last.
    var isShownElsewhere = false

    /// Whether the machine is connected: its agent followed over a link that is there.
    var isConnected = false

    /// The session's socket on its machine, as the agent told it.
    var socket: String?

    /// What the machine is.
    var system = MachineSystem.linux

    /// What this run of the app is called to the sessions.
    var zutto = ""
}
