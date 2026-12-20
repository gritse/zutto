//
//  Catalog+ApplyingFolders.swift
//  Zutto
//

// The requests that name a folder and no workspace or session (version 3, 0.1.6,
// `Catalog+Applying.swift`): `create`, `rename`, `move` among the folders and
// `close`. Each returns the reply that refuses it, or `nil` when it was applied.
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

        guard let index = folders.firstIndex(where: { $0.id == id }) else {
            return .notApplicable(id: request.id, "no folder \(id)")
        }

        if request.ask == CatalogRequest.renameWord {
            return renameFolder(at: index, request, events: &events)
        }

        return moveFolder(at: index, request, events: &events)
    }

    private mutating func createFolder(_ id: String, _ request: CatalogRequest, events: inout [CatalogEvent]) -> CatalogReply? {
        guard let name = Self.kept(request.name) else {
            return .refused(id: request.id, "a new folder needs its name")
        }

        guard folder(id) == nil else {
            return nil
        }

        guard folders.count < CatalogLimits.folders else {
            return .notApplicable(id: request.id, "a catalog has at most \(CatalogLimits.folders) folders")
        }

        let folder = CatalogFolder(id: id, name: name)
        let index = insert(folder, at: request.index)

        events.append(.folder(CatalogEvent.folderAddedWord, folder, at: index, revision: nextRevision()))

        return nil
    }

    private mutating func renameFolder(at index: Int, _ request: CatalogRequest, events: inout [CatalogEvent]) -> CatalogReply? {
        guard let name = Self.kept(request.name) else {
            return .refused(id: request.id, "a folder needs a name")
        }

        guard folders[index].name != name else {
            return nil
        }

        folders[index].name = name
        events.append(.folder(CatalogEvent.folderChangedWord, folders[index], revision: nextRevision()))

        return nil
    }

    private mutating func moveFolder(at index: Int, _ request: CatalogRequest, events: inout [CatalogEvent]) -> CatalogReply? {
        guard let target = request.index else {
            return .refused(id: request.id, "a move needs its index")
        }

        let folder = folders.remove(at: index)
        let place = insert(folder, at: target)

        if place != index {
            events.append(.folder(CatalogEvent.folderMovedWord, folder, at: place, revision: nextRevision()))
        }

        return nil
    }
}
