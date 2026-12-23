//
//  Catalog+Folders.swift
//  Zutto
//

// The folders of a catalog (`CatalogFolder`), and what closing one does to what is in it.
// That is worked out the same way by the agent, when it applies the `close`, and by a
// subscriber, when it follows `folder_closed`, so that no event is told for what was in
// it: that goes, in its order, to where the folder was among its siblings.

public nonisolated extension Catalog {
    /// The folder with this id.
    func folder(_ id: String) -> CatalogFolder? {
        items.lazy.compactMap(\.folder).first { $0.id == id }
    }

    /// The workspaces right in a folder, or at the top level for `nil`, in their order.
    func workspaces(in folder: String?) -> [CatalogWorkspace] {
        workspaces.filter { $0.folder == folder }
    }
}

nonisolated extension Catalog {
    /// Takes a folder away, and puts what was in it, the workspaces and the folders in
    /// their order, in its place in its own parent; says the folder as it was, or `nil`
    /// when the catalog has none of that id.
    mutating func closeFolder(_ id: String) -> CatalogFolder? {
        guard let folder = folder(id) else {
            return nil
        }

        var freed = siblings(in: id)

        for index in freed.indices {
            freed[index].parent = folder.folder
        }

        items.removeAll { $0.parent == id }

        if let position = position(of: .folder(folder)) {
            items.replaceSubrange(position...position, with: freed)
        }

        return folder
    }

    /// Whether a folder is another one, or somewhere inside it.
    func isFolder(_ id: String, within other: String) -> Bool {
        var seen: Set<String> = []
        var next: String? = id

        while let folder = next, folder != other, seen.insert(folder).inserted {
            next = self.folder(folder)?.folder
        }

        return next == other
    }

    /// Why a request cannot put something into the folder it names, or `nil` when it can,
    /// or names none: an empty one is none.
    func unfit(parent: String?, id: Int?) -> CatalogReply? {
        guard let parent = Self.kept(parent) else {
            return nil
        }

        guard Self.isID(parent) else {
            return .refused(id: id, "the folder's id is not a UUID")
        }

        guard folder(parent) != nil else {
            return .notApplicable(id: id, "no folder \(parent)")
        }

        return nil
    }
}
