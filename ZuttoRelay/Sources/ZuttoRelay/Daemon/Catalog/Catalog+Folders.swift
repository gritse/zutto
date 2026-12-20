//
//  Catalog+Folders.swift
//  Zutto
//

// The folders of a catalog (`CatalogFolder`), and what closing one does to its
// workspaces. That is worked out the same way by the agent, when it applies the
// `close`, and by a subscriber, when it follows `folder_closed`, so that no event is
// told for the workspaces: they lose their folder and go to the end of the loose
// ones, in the order they had.

public nonisolated extension Catalog {
    /// The folder with this id.
    func folder(_ id: String) -> CatalogFolder? {
        folders.first { $0.id == id }
    }

    /// The workspaces of a folder, or the loose ones for `nil`, in their order.
    func workspaces(in folder: String?) -> [CatalogWorkspace] {
        workspaces.filter { $0.folder == folder }
    }
}

nonisolated extension Catalog {
    /// Takes a folder away, and its workspaces out of it, to the end of the loose
    /// ones in the order they had; says the folder as it was, or `nil` when the
    /// catalog has none of that id.
    mutating func closeFolder(_ id: String) -> CatalogFolder? {
        guard let index = folders.firstIndex(where: { $0.id == id }) else {
            return nil
        }

        let folder = folders.remove(at: index)
        var loosened = workspaces(in: id)

        for member in loosened.indices {
            loosened[member].folder = nil
        }

        workspaces.removeAll { $0.folder == id }
        workspaces += loosened

        return folder
    }

    /// Puts a folder at a place among the folders, the end for `nil`, and says which
    /// place it got.
    mutating func insert(_ folder: CatalogFolder, at index: Int?) -> Int {
        let place = Self.clamped(index, count: folders.count)

        folders.insert(folder, at: place)

        return place
    }
}
