//
//  Catalog+Applying.swift
//  Hangar
//

import Foundation

// How the agent applies a request that changes the catalog: all of it or nothing,
// with one event for each change, each with the next revision. Applying is a value's
// work alone: the agent writes the catalog, and starts or ends holders, after it.
//
// A request that is made again, because its asker lost the connection before the
// reply, changes nothing the second time: a `create` of what is there and a `close`
// of what is gone are done with no event. So is a change to what something already is.

public nonisolated extension Catalog {
    /// Applies a request: changes the catalog, and says what to answer and what to
    /// tell every subscriber. A request that is refused leaves the catalog as it was.
    ///
    /// - Parameters:
    ///   - request: A `create`, `rename`, `set`, `move`, `close` or `restart`. Any
    ///     other is refused: the agent answers those itself.
    ///   - socketFolder: The folder a new session's socket goes in, without its last
    ///     slash.
    mutating func apply(_ request: CatalogRequest, socketFolder: String) -> (reply: CatalogReply, events: [CatalogEvent]) {
        var changed = self
        var events: [CatalogEvent] = []
        let refusal: CatalogReply?

        if request.session != nil {
            refusal = changed.applyToSession(request, socketFolder: socketFolder, events: &events)
        } else if request.workspace != nil {
            refusal = changed.applyToWorkspace(request, events: &events)
        } else {
            refusal = .refused(id: request.id, "\(request.ask) names no workspace and no session")
        }

        if let refusal {
            return (refusal, [])
        }

        self = changed

        return (.done(id: request.id, revision: revision), events)
    }

    /// The holder of a session ended: the session stays, as ended. A session that is
    /// not there, or ended already, changes nothing.
    mutating func end(session id: String) -> CatalogEvent? {
        guard let index = sessions.firstIndex(where: { $0.id == id }), sessions[index].state != .ended else {
            return nil
        }

        sessions[index].state = .ended

        return .session(CatalogEvent.sessionEndedWord, sessions[index], revision: nextRevision())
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
