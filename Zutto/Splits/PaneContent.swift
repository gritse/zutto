//
//  PaneContent.swift
//  Zutto
//

/// What a pane shows: its terminal, or a note in its place or over it.
nonisolated enum PaneContent: Equatable, Sendable {
    /// The tab's terminal.
    case terminal

    /// A note in place of the terminal: the tab connects, or its machine's agent is
    /// waited for.
    case note(WorkspaceNote)

    /// A note over the dimmed last screen of a tab that waits for its machine, with
    /// Reconnect when the note offers it.
    case reconnecting(WorkspaceNote)

    /// The tab is detached: it has no terminal view.
    case detached

    /// A catalog's tab whose session ended, with Start Again.
    case ended(EndedTab)

    /// A catalog's tab another Zutto took, with Take Back.
    case taken
}
