//
//  Catalog+Following.swift
//  Hangar
//

// How a subscriber keeps its copy of the catalog: it follows each event the agent
// tells, in order, and so has what the agent has. An event that changes the
// catalog must have the next revision; one that does not is a gap, after which the
// subscriber subscribes again.

public nonisolated extension Catalog {
    /// Follows an event. Returns `false`, and changes nothing, when the event has a
    /// revision that does not follow this catalog's.
    ///
    /// A `snapshot` replaces the catalog whatever its revision. An event without a
    /// revision changes nothing in it, and one that is not known only counts its
    /// revision.
    mutating func follow(_ event: CatalogEvent) -> Bool {
        if event.event == CatalogEvent.snapshotWord {
            self = Catalog(revision: event.revision ?? 0, workspaces: event.workspaces ?? [], sessions: event.sessions ?? [])

            return true
        }

        guard let next = event.revision, event.event != CatalogEvent.retiringWord else {
            return true
        }

        guard next == revision + 1 else {
            return false
        }

        revision = next

        if let workspace = event.workspace {
            follow(event.event, workspace, at: event.index)
        } else if let session = event.session {
            follow(event.event, session, at: event.index)
        }

        return true
    }

    private mutating func follow(_ word: String, _ workspace: CatalogWorkspace, at index: Int?) {
        let existing = workspaces.firstIndex { $0.id == workspace.id }

        switch word {
        case CatalogEvent.workspaceAddedWord, CatalogEvent.workspaceMovedWord:
            workspaces.removeAll { $0.id == workspace.id }
            _ = insert(workspace, at: index)
        case CatalogEvent.workspaceChangedWord:
            if let existing {
                workspaces[existing] = workspace
            }
        case CatalogEvent.workspaceClosedWord:
            workspaces.removeAll { $0.id == workspace.id }
            sessions.removeAll { $0.workspace == workspace.id }
        default:
            break
        }
    }

    private mutating func follow(_ word: String, _ session: CatalogSession, at index: Int?) {
        let existing = sessions.firstIndex { $0.id == session.id }

        switch word {
        case CatalogEvent.sessionAddedWord, CatalogEvent.sessionMovedWord:
            sessions.removeAll { $0.id == session.id }
            _ = insert(session, at: index)
        case CatalogEvent.sessionChangedWord, CatalogEvent.sessionEndedWord:
            if let existing {
                sessions[existing] = session
            }
        case CatalogEvent.sessionClosedWord:
            sessions.removeAll { $0.id == session.id }
        default:
            break
        }
    }
}
