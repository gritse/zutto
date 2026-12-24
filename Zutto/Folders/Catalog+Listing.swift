//
//  Catalog+Listing.swift
//  Zutto
//

import ZuttoProtocol

nonisolated extension Catalog {
    /// The workspaces in the order the sidebar lists them: from the top down, a folder's
    /// where the folder is, and so on in the folders in it.
    public var listedWorkspaces: [CatalogWorkspace] {
        listed.compactMap(\.workspace)
    }

    /// The folders in the order the sidebar lists them, one right before what is in it.
    public var listedFolders: [CatalogFolder] {
        listed.compactMap(\.folder)
    }

    /// Every workspace and folder in the order the sidebar lists them.
    public var listed: [CatalogItem] {
        let siblings = Dictionary(grouping: items, by: \.parent)

        func listed(in parent: String?) -> [CatalogItem] {
            (siblings[parent] ?? []).flatMap { item in
                [item] + (item.folder.map { listed(in: $0.id) } ?? [])
            }
        }

        return listed(in: nil)
    }
}
