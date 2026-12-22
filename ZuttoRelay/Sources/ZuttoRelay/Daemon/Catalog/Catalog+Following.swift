//
//  Catalog+Following.swift
//  Zutto
//

// How a subscriber keeps its copy of the catalog: it follows each event the agent
// tells, in order, and so has what the agent has. An event that changes the
// catalog must have the next revision, and a change must be to something the copy
// has; anything else means the copy is not the agent's, and the subscriber
// subscribes again, which brings a snapshot. What a session that closes or moves to
// another workspace does to its split, and what a folder that closes does to what is in
// it, is worked out here as the agent worked it out (`Catalog+Splits.swift`,
// `Catalog+Folders.swift`), with no event of its own.

public nonisolated extension Catalog {
    /// Follows an event. Returns `false`, and changes nothing, when the event has a
    /// revision that does not follow this catalog's, changes a workspace, a session
    /// or a folder this catalog does not have, or puts something into a folder it does
    /// not have, or a folder into itself.
    ///
    /// A `snapshot` replaces the catalog whatever its revision. An event without a
    /// revision changes nothing in it, and one that is not known only counts its
    /// revision.
    mutating func follow(_ event: CatalogEvent) -> Bool {
        if event.event == CatalogEvent.snapshotWord {
            self = Catalog(
                id: event.catalogID ?? "",
                revision: event.revision ?? 0,
                workspaces: event.workspaces ?? [],
                sessions: event.sessions ?? [],
                splits: event.splits ?? [],
                folders: event.folders ?? [],
                order: event.order
            )

            return true
        }

        guard let next = event.revision else {
            return true
        }

        guard next == revision + 1, isKnown(event) else {
            return false
        }

        revision = next

        if let workspace = event.workspace {
            follow(event.event, workspace, at: event.index)
        } else if let session = event.session {
            follow(event.event, session, at: event.index)
        } else if let split = event.split {
            follow(event.event, split)
        } else if let folder = event.folder {
            follow(event.event, folder, at: event.index)
        }

        return true
    }

    /// Whether what a change replaces is here, and the folder something is in, which is
    /// not inside the folder the event is about.
    private func isKnown(_ event: CatalogEvent) -> Bool {
        if let parent = event.workspace?.folder ?? event.folder?.folder, folder(parent) == nil {
            return false
        }

        if let folder = event.folder, let parent = folder.folder, isFolder(parent, within: folder.id) {
            return false
        }

        return switch event.event {
        case CatalogEvent.workspaceChangedWord:
            event.workspace.map { workspace($0.id) != nil } ?? true
        case CatalogEvent.sessionChangedWord, CatalogEvent.sessionEndedWord, CatalogEvent.sessionRestartedWord:
            event.session.map { session($0.id) != nil } ?? true
        case CatalogEvent.folderChangedWord:
            event.folder.map { folder($0.id) != nil } ?? true
        default:
            true
        }
    }

    private mutating func follow(_ word: String, _ workspace: CatalogWorkspace, at index: Int?) {
        switch word {
        case CatalogEvent.workspaceAddedWord, CatalogEvent.workspaceMovedWord:
            remove(.workspace(workspace))
            _ = insert(.workspace(workspace), at: index)
        case CatalogEvent.workspaceChangedWord:
            replace(.workspace(workspace))
        case CatalogEvent.workspaceClosedWord:
            remove(.workspace(workspace))
            sessions.removeAll { $0.workspace == workspace.id }
            takeClosedSessionsOutOfSplits()
        default:
            break
        }
    }

    private mutating func follow(_ word: String, _ session: CatalogSession, at index: Int?) {
        switch word {
        case CatalogEvent.sessionAddedWord:
            sessions.removeAll { $0.id == session.id }
            _ = insert(session, at: index)
        case CatalogEvent.sessionMovedWord:
            sessions.removeAll { $0.id == session.id }
            _ = insert(session, at: index)
            bringSplit(of: session.id)
        case CatalogEvent.sessionChangedWord, CatalogEvent.sessionEndedWord, CatalogEvent.sessionRestartedWord:
            sessions = sessions.map { $0.id == session.id ? session : $0 }
        case CatalogEvent.sessionClosedWord:
            sessions.removeAll { $0.id == session.id }
            takeClosedSessionsOutOfSplits()
        default:
            break
        }
    }

    private mutating func follow(_ word: String, _ split: CatalogSplit) {
        switch word {
        case CatalogEvent.splitChangedWord:
            if let index = splits.firstIndex(where: { $0.id == split.id }) {
                splits[index] = split
            } else {
                splits.append(split)
            }
        case CatalogEvent.splitRemovedWord:
            splits.removeAll { $0.id == split.id }
        default:
            break
        }
    }

    private mutating func follow(_ word: String, _ folder: CatalogFolder, at index: Int?) {
        switch word {
        case CatalogEvent.folderAddedWord, CatalogEvent.folderMovedWord:
            remove(.folder(folder))
            _ = insert(.folder(folder), at: index)
        case CatalogEvent.folderChangedWord:
            replace(.folder(folder))
        case CatalogEvent.folderClosedWord:
            _ = closeFolder(folder.id)
        default:
            break
        }
    }
}
