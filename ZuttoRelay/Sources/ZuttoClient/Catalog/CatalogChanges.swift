//
//  CatalogChanges.swift
//  Zutto
//

/// What `catalogReduce` hands back beside its effects: what the window does about
/// its workspaces in the same pass, which the catalog's part cannot do alone.
public nonisolated struct CatalogChanges: Equatable, Sendable {
    public var effects: [CatalogEffect] = []

    /// The machine the action was about, whose sessions `started` and `refused` are:
    /// two Macs may have sessions of the same ids.
    public var machine: CatalogMachine?

    /// The machine whose catalog, as the window shows it, changed: the window
    /// mirrors it into its workspaces.
    public var changed: CatalogMachine?

    /// The sessions whose holders were started at the window's request and listen:
    /// their tabs are attached.
    public var started: [String] = []

    /// The sessions whose start was refused, or given up: their tabs say so.
    public var refused: [String] = []

    /// The machine whose agent answered `subscribe` after it was not subscribed: the
    /// window asks for a first workspace, once, when it shows none.
    public var turnedReady: CatalogMachine?

    /// Whether an agent that was not reached is tried again: whatever keeps it from
    /// running is tried again too.
    public var retried = false

    /// The Mac that is not reached any more, as far as the connection to its agent
    /// says: its tabs' connections ride the same, and are taken for lost too.
    public var notReached: CatalogMachine?

    /// The Mac that is reached, its agent answering or saying why it does not: its
    /// tabs that wait for it attach again.
    public var reached: CatalogMachine?

    /// The machine nothing comes from, which may not be reached any more
    /// (`CatalogAction.suspected`): its tabs wait, and keep what they have.
    public var suspected: CatalogMachine?

    /// The machine that was reached all along, over the connection from before
    /// (`CatalogAction.reached`): its tabs that wait for it go on as they were, but for
    /// one whose own connection ended, which attaches again
    /// (`SessionAttachment.machineWasThere`).
    public var wasThere: CatalogMachine?

    /// What the agent answered the import's `claude_sessions`, or that it will not
    /// any more: the import takes it.
    public var claudeSessions: CatalogClaudeAnswer?

    /// The machine whose agent told what its sessions' programs reported, their
    /// titles or what runs in them, which the tabs take (`takeAgentReports`).
    public var reported: CatalogMachine?

    /// Whether it was told in a snapshot or before the subscription was answered:
    /// what happened while the window did not hear.
    public var reportedQuietly = false

    /// The sessions of `machine` that no window shows now, as their holders told in
    /// this event: a tab another Zutto had taken from this window is free again
    /// (`freeTakenTabs`).
    public var unshown: [String] = []

    /// The sessions of `machine` that another Zutto's window shows now, as their
    /// holders told in this event: a tab that waits for its machine leaves them to it
    /// (`yieldTabsShownElsewhere`).
    public var shownElsewhere: [String] = []
}
