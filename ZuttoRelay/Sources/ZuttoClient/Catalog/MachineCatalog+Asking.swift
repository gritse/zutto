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

    /// The lowest number no workspace of the catalog has, as it is shown, which the
    /// next workspace takes: for an app that shows one machine's workspaces by
    /// themselves. The Mac's window numbers across all it shows, and has its own.
    public var freeWorkspaceNumber: Int {
        let taken = Set(view?.workspaces.map(\.number) ?? [])

        return (1...).first { !taken.contains($0) } ?? 1
    }

    /// Whether what the agent told is its catalog as it is now: it answered
    /// `subscribe`, and no snapshot is awaited, as after a change it refused or an
    /// event that did not follow. Until then what it told may be behind, and what
    /// was given up cannot be held against it (`isDone`).
    public var isCatalogKnown: Bool {
        phase == .ready && subscription == nil && !awaitsSnapshot && mirror != nil
    }

    /// Whether what was asked and given up without an answer was done after all:
    /// the requests of one change, in the order they were asked, applied to the
    /// catalog as the agent told it, are each taken and together leave it as it is.
    /// So it is asked once the agent told its catalog again (`isCatalogKnown`).
    ///
    /// Taken, as a request the agent would refuse changes nothing either
    /// (`Catalog.apply` hands back no events for it): a new tab whose workspace went
    /// meanwhile is not done. Together, as each `move` of several has its index once
    /// those before it moved, and alone would move what is in its place.
    public func isDone(_ requests: [CatalogRequest]) -> Bool {
        guard let mirror else {
            return false
        }

        var applied = mirror

        for request in requests {
            guard applied.apply(request, socketFolder: "").reply.status == SessionExitStatus.done else {
                return false
            }
        }

        return applied.items == mirror.items && applied.sessions == mirror.sessions && applied.splits == mirror.splits
    }

    /// A directory the agent takes, or `nil`, for the home folder, for one longer than
    /// it takes, which would have the whole request refused.
    static func fitting(_ directory: String?) -> String? {
        directory.flatMap { $0.utf8.count <= CatalogLimits.directoryBytes ? $0 : nil }
    }
}
