//
//  Catalog+ApplyingWorkspaces.swift
//  Zutto
//

// The requests that name a workspace and no session (`Catalog+Applying.swift`).
// Each returns the reply that refuses it, or `nil` when it was applied.

nonisolated extension Catalog {
    mutating func applyToWorkspace(_ request: CatalogRequest, events: inout [CatalogEvent]) -> CatalogReply? {
        guard let id = request.workspace, Self.isID(id) else {
            return .refused(id: request.id, "the workspace's id is not a UUID")
        }

        if request.ask == CatalogRequest.createWord {
            return createWorkspace(id, request, events: &events)
        }

        if request.ask == CatalogRequest.closeWord {
            // A workspace another Zutto put a session into keeps it.
            if request.onlyIfEmpty == true, !sessions(in: id).isEmpty {
                return nil
            }

            closeWorkspace(id, events: &events)

            return nil
        }

        guard let index = workspaces.firstIndex(where: { $0.id == id }) else {
            return .notApplicable(id: request.id, "no workspace \(id)")
        }

        switch request.ask {
        case CatalogRequest.renameWord:
            change(workspaceAt: index, events: &events) { $0.name = Self.kept(request.name) }
        case CatalogRequest.setWord:
            change(workspaceAt: index, events: &events) { $0.set(request) }
        case CatalogRequest.moveWord:
            return moveWorkspace(at: index, request, events: &events)
        default:
            return .refused(id: request.id, "\(request.ask) is no change to a workspace")
        }

        return nil
    }

    private mutating func createWorkspace(_ id: String, _ request: CatalogRequest, events: inout [CatalogEvent]) -> CatalogReply? {
        guard let number = request.number else {
            return .refused(id: request.id, "a new workspace needs its number")
        }

        guard workspace(id) == nil else {
            return nil
        }

        guard workspaces.count < CatalogLimits.workspaces else {
            return .notApplicable(id: request.id, "a catalog has at most \(CatalogLimits.workspaces) workspaces")
        }

        if let unfit = unfitFolder(request) {
            return unfit
        }

        let workspace = CatalogWorkspace(
            id: id,
            number: number,
            name: Self.kept(request.name),
            icon: Self.kept(request.icon),
            color: Self.kept(request.color),
            folder: Self.kept(request.folder)
        )

        let index = insert(workspace, at: request.index)

        events.append(.workspace(CatalogEvent.workspaceAddedWord, workspace, at: index, revision: nextRevision()))

        return nil
    }

    private mutating func change(workspaceAt index: Int, events: inout [CatalogEvent], _ changing: (inout CatalogWorkspace) -> Void) {
        var workspace = workspaces[index]

        changing(&workspace)

        guard workspace != workspaces[index] else {
            return
        }

        workspaces[index] = workspace
        events.append(.workspace(CatalogEvent.workspaceChangedWord, workspace, revision: nextRevision()))
    }

    /// Moves a workspace to a place among the workspaces of its folder, or of the
    /// folder the request names, where an empty one is none. A workspace that is
    /// where it is asked to be stays where it is among all of them, too.
    private mutating func moveWorkspace(at index: Int, _ request: CatalogRequest, events: inout [CatalogEvent]) -> CatalogReply? {
        guard let target = request.index else {
            return .refused(id: request.id, "a move needs its index")
        }

        if let unfit = unfitFolder(request) {
            return unfit
        }

        var moved = self
        var workspace = moved.workspaces.remove(at: index)
        let before = (folder: workspace.folder, place: workspaces[..<index].filter { $0.folder == workspace.folder }.count)

        if let folder = request.folder {
            workspace.folder = Self.kept(folder)
        }

        let place = moved.insert(workspace, at: target)

        guard place != before.place || workspace.folder != before.folder else {
            return nil
        }

        self = moved
        events.append(.workspace(CatalogEvent.workspaceMovedWord, workspace, at: place, revision: nextRevision()))

        return nil
    }

    /// Why a request cannot put a workspace into the folder it names, or `nil` when
    /// it can, or names none: an empty folder is none.
    private func unfitFolder(_ request: CatalogRequest) -> CatalogReply? {
        guard let folder = Self.kept(request.folder) else {
            return nil
        }

        guard Self.isID(folder) else {
            return .refused(id: request.id, "the folder's id is not a UUID")
        }

        guard self.folder(folder) != nil else {
            return .notApplicable(id: request.id, "no folder \(folder)")
        }

        return nil
    }

    /// Closes a workspace's sessions, one event each, and then the workspace.
    private mutating func closeWorkspace(_ id: String, events: inout [CatalogEvent]) {
        guard let workspace = workspace(id) else {
            return
        }

        for session in sessions(in: id) {
            sessions.removeAll { $0.id == session.id }
            takeClosedSessionsOutOfSplits()
            events.append(.session(CatalogEvent.sessionClosedWord, session, revision: nextRevision()))
        }

        workspaces.removeAll { $0.id == id }
        events.append(.workspace(CatalogEvent.workspaceClosedWord, workspace, revision: nextRevision()))
    }
}

private nonisolated extension CatalogWorkspace {
    /// What `set` changes of a workspace: what it clears, then what it carries,
    /// where an empty symbol or colour is none, as an empty name is.
    mutating func set(_ request: CatalogRequest) {
        let clear = request.clear ?? []

        if clear.contains(CatalogRequest.iconField) {
            icon = nil
        }

        if clear.contains(CatalogRequest.colorField) {
            color = nil
        }

        if let symbol = request.icon {
            icon = Catalog.kept(symbol)
        }

        if let color = request.color {
            self.color = Catalog.kept(color)
        }
    }
}
