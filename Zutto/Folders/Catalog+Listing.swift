//
//  Catalog+Listing.swift
//  Zutto
//

import ZuttoRelay

nonisolated extension Catalog {
    /// The workspaces in the order the sidebar lists them: the loose ones first, then
    /// each folder's, in the folders' order, each in its order among its siblings. A
    /// workspace whose folder the catalog does not have counts as loose, so that none
    /// is out of sight.
    var listedWorkspaces: [CatalogWorkspace] {
        let known = Set(folders.map(\.id))
        let loose = workspaces.filter { $0.folder.map { !known.contains($0) } ?? true }

        return loose + folders.flatMap { workspaces(in: $0.id) }
    }

    /// The folder a workspace is shown in: its own, when the catalog has it.
    func shownFolder(of workspace: CatalogWorkspace) -> String? {
        workspace.folder.flatMap { folder($0)?.id }
    }
}
