//
//  MachineCatalog+Asking.swift
//  Zutto
//

import ZuttoProtocol

// What an app asks of a machine's agent that makes, ends or starts something, by the
// catalog's ids alone: a workspace with its first tab, a tab, tabs and a workspace
// closed, a session started again. What is made or closed is asked whatever the
// catalog shows, and a session is started again only when the catalog shows that it
// ended. What is asked gets the next number and waits for its reply among the pending
// ones (`ask`), so that it is laid over the catalog at once (`view`), and whoever
// asked sends what it is handed back, in that order. What changes something that is
// there, a name or a place, is in `MachineCatalog+Changes`.
//
// Nothing here looks at whether the agent answers: when to ask is each app's to
// decide. What is asked of an agent that does not answer waits among the pending
// ones, and is asked at the next connection unless it is given up before.

nonisolated extension MachineCatalog {
    /// Asks for a workspace with a first tab, under ids its asker made (`makeID`, or
    /// `firstIDs` for the first workspace of an empty catalog): the workspace's
    /// `create`, then its tab's.
    ///
    /// - Parameters:
    ///   - number: The N it is called by, "Workspace N", while it has no tab and no
    ///     name.
    ///   - folder: The folder of the catalog it is made in, its last, or `nil` for the
    ///     top level.
    ///   - session: The id of its tab's session.
    ///   - directory: Where the tab's shell starts, a path on that machine, or `nil`
    ///     for its home folder.
    ///   - claude: The Claude Code session the tab brings over, which the agent
    ///     resumes in it, or `nil`.
    public mutating func askForWorkspace(
        _ workspace: String,
        number: Int,
        inFolder folder: String? = nil,
        withTab session: String,
        directory: String? = nil,
        resuming claude: CatalogClaude? = nil
    ) -> [CatalogRequest] {
        let entry = CatalogWorkspace(id: workspace, number: number, folder: folder)
        let first = ask { .create(id: $0, entry) }
        let second = ask { .create(id: $0, session: session, in: workspace, directory: Self.fitting(directory), claude: claude) }

        return [first, second]
    }

    /// Asks for a tab in a workspace, under an id its asker made (`makeID`), at a place
    /// among the workspace's sessions or at their end with `nil`, its shell in a
    /// directory, or in the home folder with `nil`.
    public mutating func askForTab(_ session: String, in workspace: String, directory: String? = nil, at index: Int? = nil) -> CatalogRequest {
        ask { .create(id: $0, session: session, in: workspace, directory: Self.fitting(directory), at: index) }
    }

    /// Asks for sessions of a workspace to be closed, each by itself, in the order
    /// given. The agent ends their holders, and a pane that goes leaves its split to
    /// the others.
    public mutating func askToClose(sessions: [String], in workspace: String) -> [CatalogRequest] {
        sessions.map { session in
            ask { .close(id: $0, workspace: workspace, session: session) }
        }
    }

    /// Asks for a workspace to be closed, with its sessions, whose holders the agent
    /// ends.
    ///
    /// - Parameter onlyIfEmpty: Whether it is closed only if the agent finds it empty
    ///   when it comes to it, so that a session another Zutto put into it meanwhile is
    ///   never ended.
    public mutating func askToClose(workspace: String, onlyIfEmpty: Bool = false) -> CatalogRequest {
        ask { .close(id: $0, workspace: workspace, onlyIfEmpty: onlyIfEmpty ? true : nil) }
    }

    /// Asks for a session that ended to be started again, or nothing, `nil`, for one
    /// the catalog does not show as ended, and for one whose start is asked and not
    /// answered yet.
    public mutating func askToRestart(_ session: String) -> CatalogRequest? {
        guard let view, !isStarting(session), view.session(session)?.state == .ended else {
            return nil
        }

        return ask { .restart(id: $0, session: session) }
    }

    /// A directory the agent takes, or `nil`, for the home folder, for one longer than
    /// it takes, which would have the whole request refused.
    static func fitting(_ directory: String?) -> String? {
        directory.flatMap { $0.utf8.count <= CatalogLimits.directoryBytes ? $0 : nil }
    }
}
