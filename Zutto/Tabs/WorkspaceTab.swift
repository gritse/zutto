//
//  WorkspaceTab.swift
//  Zutto
//

/// One tab in a workspace's tab strip.
nonisolated struct WorkspaceTab: Identifiable, Equatable, Sendable {
    /// Unique across the window: the owning workspace plus a number that workspace never reuses.
    /// A tab that moves to another workspace gets a new id there, so the workspace in its
    /// id is always the one it is in.
    nonisolated struct ID: Hashable, Codable, Sendable {
        let workspace: Workspace.ID
        let number: Int
    }

    private(set) var id: ID

    /// The name the person gave it, if they renamed it.
    var name: String?

    /// The title its terminal reported. Nil until it reports one, and again once it
    /// clears it with an empty title.
    var title: String?

    /// The directory its shell was in when the app last asked. A tab that comes back
    /// on the next launch starts its shell there.
    var directory: String?

    /// What the program in the tab's terminal last reported about itself. Nil while no
    /// program reports a status.
    var status: ProgramStatus?

    /// Whether the person has had the tab in front of them since its program finished
    /// or failed. That news is told then, and the tab stops asking for attention. It
    /// starts over each time the program takes up something else.
    var outcomeWasSeen = false

    /// The Claude Code session that runs in the tab. It is kept between launches, so
    /// that the session can be brought back. Nil while Claude Code does not run in the
    /// tab, and until its session has been found.
    var claudeSession: ClaudeSession?

    /// The search that is open in the tab, with its find bar. Nil while the tab has none.
    /// It is not kept between launches.
    var search: TabSearch?

    /// What the tab has because its shell runs behind the relay, in a session. Nil for
    /// a tab whose terminal view runs the shell itself. Of it, the session is kept
    /// between launches.
    var relay: TabRelay?

    /// What the person allowed the tab of the clipboard, and its program's questions
    /// that wait for them. It is not kept between launches.
    var clipboard = TabClipboard()

    /// Which way the tab's shell runs: behind the relay when the tab has what a tab on
    /// the relay has, and in its terminal view otherwise.
    var shellKind: TabShellKind {
        relay == nil ? .direct : .relayed
    }

    /// Whether Claude Code is running in the tab's terminal, going by what the program
    /// there reports about itself.
    var isRunningClaudeCode: Bool {
        status?.reportsAsClaudeCode ?? false
    }

    /// Why the tab asks for attention, going by what its program last reported. A
    /// program that finished or failed asks until the person has the tab in front of
    /// them, and one that needs input for as long as it waits, as one whose question
    /// about the clipboard waits for the person. Nil while the tab asks for nothing.
    var attention: Attention? {
        if clipboard.asksForAttention {
            return .needsInput
        }

        guard let status, let attention = Attention(status.activity) else {
            return nil
        }

        if attention.endsWhenSeen, outcomeWasSeen {
            return nil
        }

        return attention
    }

    /// What the tab's dot says: that a question about the clipboard waits for the
    /// person, which comes first, or else what its program's status gives
    /// (`TabSignal.init(_:outcomeWasSeen:)`): why it asks for attention, or whether it
    /// is at work. A program that finished or failed is idle again once the person has
    /// seen the tab. Nil while no program reports a status.
    var signal: TabSignal? {
        clipboard.asksForAttention ? .needsInput : TabSignal(status, outcomeWasSeen: outcomeWasSeen)
    }

    /// The outcome of the tab's program that the person has seen, which is kept
    /// between launches with the tab's session: what the program finished at or
    /// failed with, once the person had the tab in front of them. A tab that is
    /// still finding its session again has what it was saved with, and one that was
    /// saved with nothing, as a catalog's tab that kept its status, what it has.
    var seenOutcome: ProgramActivity? {
        if relay?.phase == .rejoining, let seen = relay?.outcomeSeenBefore {
            return seen
        }

        guard outcomeWasSeen, let activity = status?.activity, activity.savedOutcome != nil else {
            return nil
        }

        return activity
    }

    /// What the tab is called on screen: the person's name, or else its terminal's title.
    /// A tab with neither shows its position in the strip.
    var label: String? {
        name ?? title
    }

    /// The same tab under another id: everything it has comes along, as it is when it
    /// moves to another workspace.
    func moved(to id: ID) -> WorkspaceTab {
        var tab = self

        tab.id = id

        return tab
    }
}
