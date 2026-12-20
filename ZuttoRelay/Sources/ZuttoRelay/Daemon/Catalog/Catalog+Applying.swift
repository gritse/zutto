//
//  Catalog+Applying.swift
//  Zutto
//

import Foundation

// How the agent applies a request that changes the catalog: all of it or nothing,
// with one event for each change, each with the next revision. Applying is a value's
// work alone: the agent writes the catalog, and starts or ends holders, after it.
//
// A request that is made again, because its asker lost the connection before the
// reply, changes nothing the second time: a `create` of what is there, a `close` of
// what is gone and a `restart` of what runs are done with no event. So is a change
// to what something already is.
//
// What a change to the sessions does to their splits, and what closing a folder
// does to its workspaces, is worked out by the same code here and where a
// subscriber follows its event (`Catalog+Splits.swift`, `Catalog+Folders.swift`),
// and is told by no event of its own.
//
// What the agent changes by itself, not asked, is in `Catalog+Keeping.swift`.

public nonisolated extension Catalog {
    /// Applies a request: changes the catalog, and says what to answer and what to
    /// tell every subscriber. A request that is refused leaves the catalog as it was.
    ///
    /// - Parameters:
    ///   - request: A `create`, `rename`, `set`, `move`, `close`, `restart` or
    ///     `split`. Any other is refused: the agent answers those itself. One that
    ///     names a session is about the session, else one that names a workspace
    ///     about the workspace, its `folder` where the workspace goes, else one that
    ///     names a folder about the folder.
    ///   - socketFolder: The folder a new session's socket goes in, without its last
    ///     slash.
    mutating func apply(_ request: CatalogRequest, socketFolder: String) -> (reply: CatalogReply, events: [CatalogEvent]) {
        var changed = self
        var events: [CatalogEvent] = []
        let refusal: CatalogReply?

        if let overLong = CatalogLimits.overLong(request) {
            refusal = .notApplicable(id: request.id, overLong)
        } else if request.ask == CatalogRequest.splitWord {
            refusal = changed.applyToSplit(request, events: &events)
        } else if request.session != nil {
            refusal = changed.applyToSession(request, socketFolder: socketFolder, events: &events)
        } else if request.workspace != nil {
            refusal = changed.applyToWorkspace(request, events: &events)
        } else if request.folder != nil {
            refusal = changed.applyToFolder(request, events: &events)
        } else {
            refusal = .refused(id: request.id, "\(request.ask) names no workspace, session or folder")
        }

        if let refusal {
            return (refusal, [])
        }

        self = changed

        return (.done(id: request.id, revision: revision), events)
    }

    /// Counts a change, and says its revision.
    internal mutating func nextRevision() -> Int {
        revision += 1

        return revision
    }

    /// Whether an id is a UUID as text, as every id in the catalog is: a session's
    /// is the name of its socket, so nothing else may be one.
    internal static func isID(_ id: String) -> Bool {
        UUID(uuidString: id)?.uuidString == id
    }

    /// A name, symbol or colour as kept: an empty one is none.
    internal static func kept(_ text: String?) -> String? {
        text?.isEmpty == false ? text : nil
    }
}
