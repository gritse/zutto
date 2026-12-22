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

    /// What stands right after the last workspace, or the last folder, among the items of
    /// a folder, or of the top level for `nil`, once those that move are taken out; `nil`
    /// when nothing does. The list shows workspaces before folders, however the catalog
    /// has them mixed, so an item that goes to the end of its kind goes before that one,
    /// and not past what it is shown above anyway. The first workspace there goes before
    /// everything, as it is shown.
    func idAfterLast(folder isFolder: Bool, in parent: String?, without moving: [String]) -> String? {
        let others = siblings(in: parent).filter { !moving.contains($0.id) }

        guard let last = others.lastIndex(where: { ($0.folder != nil) == isFolder }) else {
            return isFolder ? nil : others.first?.id
        }

        return others.dropFirst(last + 1).first?.id
    }

    /// The folder a workspace is shown in: its own, when the catalog has it.
    func shownFolder(of workspace: CatalogWorkspace) -> String? {
        workspace.folder.flatMap { folder($0)?.id }
    }
}
