//
//  Catalog+ApplyingFolders.swift
//  Zutto
//

// The requests that name a folder and no workspace or session (0.1.6,
// `Catalog+Applying.swift`): `create`, `rename`, `move` and `close`. Each returns the
// reply that refuses it, or `nil` when it was applied.
//
// A folder made again, one closed that is gone, a name it has and a place it is at
// are done with no event, so that asking again after a reconnection is safe.

nonisolated extension Catalog {
    mutating func applyToFolder(_ request: CatalogRequest, events: inout [CatalogEvent]) -> CatalogReply? {
        guard let id = request.folder, Self.isID(id) else {
            return .refused(id: request.id, "the folder's id is not a UUID")
        }

        if request.ask == CatalogRequest.createWord {
            return createFolder(id, request, events: &events)
        }

        if request.ask == CatalogRequest.closeWord {
            if let folder = closeFolder(id) {
                events.append(.folder(CatalogEvent.folderClosedWord, folder, revision: nextRevision()))
            }

            return nil
        }

        // What is no change to a folder is refused as such, whether the folder is
        // there or not.
        guard [CatalogRequest.renameWord, CatalogRequest.moveWord].contains(request.ask) else {
            return .refused(id: request.id, "\(request.ask) is no change to a folder")
        }

        guard let folder = folder(id) else {
            return .notApplicable(id: request.id, "no folder \(id)")
        }

        if request.ask == CatalogRequest.renameWord {
            return renameFolder(folder, request, events: &events)
        }

        return moveFolder(folder, request, events: &events)
    }

    private mutating func createFolder(_ id: String, _ request: CatalogRequest, events: inout [CatalogEvent]) -> CatalogReply? {
        guard let name = Self.kept(request.name) else {
            return .refused(id: request.id, "a new folder needs its name")
        }

        guard folder(id) == nil else {
            return nil
        }

        guard workspace(id) == nil else {
            return .notApplicable(id: request.id, "a workspace has the id \(id)")
        }

        if let unfit = unfit(parent: request.parent, id: request.id) {
            return unfit
        }

        guard folders.count < CatalogLimits.folders else {
            return .notApplicable(id: request.id, "a catalog has at most \(CatalogLimits.folders) folders")
        }

        let folder = CatalogFolder(id: id, name: name, folder: Self.kept(request.parent))
        let index = insert(.folder(folder), at: request.index)

        events.append(.folder(CatalogEvent.folderAddedWord, folder, at: index, revision: nextRevision()))

        return nil
    }

    private mutating func renameFolder(_ folder: CatalogFolder, _ request: CatalogRequest, events: inout [CatalogEvent]) -> CatalogReply? {
        guard let name = Self.kept(request.name) else {
            return .refused(id: request.id, "a folder needs a name")
        }

        guard folder.name != name else {
            return nil
        }

        var folder = folder

        folder.name = name
        replace(.folder(folder))
        events.append(.folder(CatalogEvent.folderChangedWord, folder, revision: nextRevision()))

        return nil
    }

    /// Moves a folder to a place among the workspaces and folders of the folder it is in,
    /// or of the one the request names as its `parent`, where an empty one is none. One
    /// cannot go into itself, or into a folder inside it: two Zuttos that move two folders
    /// into each other at once come to that, so it is not refused as a mistake (64).
    private mutating func moveFolder(_ folder: CatalogFolder, _ request: CatalogRequest, events: inout [CatalogEvent]) -> CatalogReply? {
        guard let target = request.index else {
            return .refused(id: request.id, "a move needs its index")
        }

        if let unfit = unfit(parent: request.parent, id: request.id) {
            return unfit
        }

        var folder = folder

        if let parent = request.parent {
            folder.folder = Self.kept(parent)
        }

        if let parent = folder.folder, isFolder(parent, within: folder.id) {
            return .notApplicable(id: request.id, "the folder \(parent) is in the folder \(folder.id)")
        }

        if let place = move(.folder(folder), to: target) {
            events.append(.folder(CatalogEvent.folderMovedWord, folder, at: place, revision: nextRevision()))
        }

        return nil
    }
}
