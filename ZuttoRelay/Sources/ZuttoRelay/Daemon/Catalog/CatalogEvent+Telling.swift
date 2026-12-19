//
//  CatalogEvent+Telling.swift
//  Zutto
//

// The words an event is told with, and an event of each kind. These words keep
// their meaning for good: they are only ever added to.

public nonisolated extension CatalogEvent {
    static let snapshotWord = "snapshot"
    static let workspaceAddedWord = "workspace_added"
    static let workspaceChangedWord = "workspace_changed"
    static let workspaceMovedWord = "workspace_moved"
    static let workspaceClosedWord = "workspace_closed"
    static let sessionAddedWord = "session_added"
    static let sessionChangedWord = "session_changed"
    static let sessionMovedWord = "session_moved"
    static let sessionEndedWord = "session_ended"
    static let sessionRestartedWord = "session_restarted"
    static let sessionClosedWord = "session_closed"
    static let splitChangedWord = "split_changed"
    static let splitRemovedWord = "split_removed"
    static let retiringWord = "retiring"
    static let factsWord = "facts"
    static let statusWord = "status"

    /// The whole catalog, which replaces what a subscriber had, with what programs
    /// in its sessions last reported.
    static func snapshot(
        _ catalog: Catalog,
        statuses: [String: [CatalogProgramStatus]] = [:],
        titles: [String: String] = [:],
        windows: [String: String] = [:]
    ) -> CatalogEvent {
        var event = CatalogEvent(event: snapshotWord, revision: catalog.revision)

        event.catalogID = catalog.id
        event.workspaces = catalog.workspaces
        event.sessions = catalog.sessions
        event.splits = catalog.splits.isEmpty ? nil : catalog.splits
        event.statuses = statuses
        event.titles = titles.isEmpty ? nil : titles
        event.windows = windows.isEmpty ? nil : windows

        return event
    }

    /// An event about a workspace: added and moved say where it is now.
    static func workspace(_ word: String, _ workspace: CatalogWorkspace, at index: Int? = nil, revision: Int) -> CatalogEvent {
        var event = CatalogEvent(event: word, revision: revision)

        event.workspace = workspace
        event.index = index

        return event
    }

    /// An event about a session: added and moved say where it is now among the
    /// sessions of its workspace.
    static func session(_ word: String, _ session: CatalogSession, at index: Int? = nil, revision: Int) -> CatalogEvent {
        var event = CatalogEvent(event: word, revision: revision)

        event.session = session
        event.index = index

        return event
    }

    /// An event about a split: `split_changed` with the split as it is now, made or
    /// changed, which a subscriber puts in place of the one with its id or adds;
    /// `split_removed` with the split as it was.
    static func split(_ word: String, _ split: CatalogSplit, revision: Int) -> CatalogEvent {
        var event = CatalogEvent(event: word, revision: revision)

        event.split = split

        return event
    }

    /// The agent hands the catalog over to a newer one and closes the connection:
    /// subscribe again to the one that answers next. It changes nothing, so it has
    /// no revision.
    static let retiring = CatalogEvent(event: retiringWord)

    /// What runs in sessions now, for those where it changed.
    static func facts(_ facts: [String: CatalogFacts]) -> CatalogEvent {
        var event = CatalogEvent(event: factsWord)

        event.facts = facts

        return event
    }

    /// What programs in sessions reported, for those where it changed: an empty list
    /// for one that reported nothing any more. The titles and whether a window shows
    /// a session, likewise for those where they changed.
    static func status(
        _ statuses: [String: [CatalogProgramStatus]],
        titles: [String: String] = [:],
        windows: [String: String] = [:]
    ) -> CatalogEvent {
        var event = CatalogEvent(event: statusWord)

        event.statuses = statuses
        event.titles = titles.isEmpty ? nil : titles
        event.windows = windows.isEmpty ? nil : windows

        return event
    }
}
