//
//  Catalog+ApplyingSessions.swift
//  Hangar
//

// The requests that name a session (`Catalog+Applying.swift`). Each returns the
// reply that refuses it, or `nil` when it was applied.

nonisolated extension Catalog {
    mutating func applyToSession(_ request: CatalogRequest, socketFolder: String, events: inout [CatalogEvent]) -> CatalogReply? {
        guard let id = request.session, Self.isID(id) else {
            return .refused(id: request.id, "the session's id is not a UUID")
        }

        if request.ask == CatalogRequest.createWord {
            return createSession(id, request, socketFolder: socketFolder, events: &events)
        }

        if request.ask == CatalogRequest.closeWord {
            closeSession(id, events: &events)

            return nil
        }

        guard let index = sessions.firstIndex(where: { $0.id == id }) else {
            return .notApplicable(id: request.id, "no session \(id)")
        }

        switch request.ask {
        case CatalogRequest.renameWord:
            change(sessionAt: index, events: &events) { $0.name = Self.kept(request.name) }
        case CatalogRequest.setWord:
            change(sessionAt: index, events: &events) { $0.set(request) }
        case CatalogRequest.moveWord:
            return moveSession(at: index, request, events: &events)
        case CatalogRequest.restartWord:
            guard sessions[index].state == .ended else {
                return .notApplicable(id: request.id, "session \(id) has not ended")
            }

            change(sessionAt: index, events: &events) { $0.state = .running }
        default:
            return .refused(id: request.id, "\(request.ask) is no change to a session")
        }

        return nil
    }

    private mutating func createSession(_ id: String, _ request: CatalogRequest, socketFolder: String, events: inout [CatalogEvent]) -> CatalogReply? {
        guard let workspace = request.workspace else {
            return .refused(id: request.id, "a new session needs its workspace")
        }

        guard session(id) == nil else {
            return nil
        }

        guard self.workspace(workspace) != nil else {
            return .notApplicable(id: request.id, "no workspace \(workspace)")
        }

        let session = CatalogSession(
            id: id,
            socket: socketFolder + "/" + id,
            workspace: workspace,
            name: Self.kept(request.name),
            directory: Self.kept(request.directory)
        )

        let index = insert(session, at: request.index)

        events.append(.session(CatalogEvent.sessionAddedWord, session, at: index, revision: nextRevision()))

        return nil
    }

    private mutating func change(sessionAt index: Int, events: inout [CatalogEvent], _ changing: (inout CatalogSession) -> Void) {
        var session = sessions[index]

        changing(&session)

        guard session != sessions[index] else {
            return
        }

        sessions[index] = session
        events.append(.session(CatalogEvent.sessionChangedWord, session, revision: nextRevision()))
    }

    /// Moves a session to a place among the sessions of the workspace the request
    /// names, or of its own.
    private mutating func moveSession(at index: Int, _ request: CatalogRequest, events: inout [CatalogEvent]) -> CatalogReply? {
        guard let target = request.index else {
            return .refused(id: request.id, "a move needs its index")
        }

        var session = sessions[index]
        let destination = request.workspace ?? session.workspace

        guard let destination, workspace(destination) != nil else {
            return .notApplicable(id: request.id, "no workspace \(request.workspace ?? "for the session")")
        }

        let before = sessions
        let stays = session.workspace == destination

        sessions.remove(at: index)
        session.workspace = destination

        let place = insert(session, at: target)

        // A move to where it is changes no tab's place: the order of the sessions
        // of other workspaces around it does not count.
        if stays && sessions(in: destination) == before.filter({ $0.workspace == destination }) {
            sessions = before

            return nil
        }

        events.append(.session(CatalogEvent.sessionMovedWord, session, at: place, revision: nextRevision()))

        return nil
    }

    private mutating func closeSession(_ id: String, events: inout [CatalogEvent]) {
        guard let session = session(id) else {
            return
        }

        sessions.removeAll { $0.id == id }
        events.append(.session(CatalogEvent.sessionClosedWord, session, revision: nextRevision()))
    }
}

private nonisolated extension CatalogSession {
    /// What `set` changes of a session: what it clears, then what it carries.
    mutating func set(_ request: CatalogRequest) {
        if request.clear?.contains("claude") == true {
            claude = nil
        }

        claude = request.claude ?? claude
    }
}
