//
//  WorkspacesState+CatalogFolders.swift
//  Zutto
//

import Foundation
import ZuttoRelay

// What the person asks of a catalog's folders (0.1.6): a new one, with a workspace to
// put into it or none, a folder renamed or deleted, and a workspace moved into another
// folder or out of its own by its menu (a drag is `askToMoveCatalogWorkspaces`'s, in
// `WorkspacesState+CatalogMoving`).
// Each is asked and shown as every change to a catalog is (`askForChanges`): laid over
// the catalog and mirrored at once, and not asked when it changes nothing.

nonisolated extension WorkspacesState {
    /// Asks for a folder at the end of a group's folders, named as the person typed
    /// it and cut as a name is (`CatalogEditing.name`), the default name when nothing
    /// is left of it, and for a workspace of the group to go into it. A collapsed
    /// group is expanded, so that the new folder is in sight.
    mutating func askForNewFolder(named typed: String, in section: SidebarSection.ID, moving workspace: Workspace.ID?) -> [WorkspacesEffect] {
        guard let machine = catalogMachine(ofSection: section), var known = catalog.machines[machine], known.phase == .ready else {
            return []
        }

        guard let id = known.makeID() else {
            return []
        }

        catalog.machines[machine] = known
        collapsedSections.remove(section)

        let folder = CatalogFolder(id: id, name: CatalogEditing.name(typed) ?? WorkspaceFolder.defaultName)
        var requests: [(Int) -> CatalogRequest] = [{ .create(id: $0, folder: folder) }]

        if let moved = workspace.flatMap({ workspaces[id: $0] }), let ref = moved.catalog, catalogMachine(of: moved) == machine {
            requests.append { .move(id: $0, workspace: ref.workspace, into: folder.id, to: 0) }
        }

        return askForChanges(requests, on: machine)
    }

    /// Asks for a folder to be named as the person typed it, cut as a name is
    /// (`CatalogEditing.name`); one of which nothing is left is not asked, as a folder
    /// has a name, nor one it has already.
    mutating func askToRenameFolder(_ id: WorkspaceFolder.ID, to typed: String) -> [WorkspacesEffect] {
        guard let name = CatalogEditing.name(typed) else {
            return []
        }

        return askForChanges([{ .rename(id: $0, folder: id.folder, to: name) }], on: id.machine)
    }

    /// Asks for a folder to be deleted: its workspaces stay, the last of the loose
    /// ones, in the order they had, and its collapsed id goes with it at the mirror.
    mutating func askToDeleteFolder(_ id: WorkspaceFolder.ID) -> [WorkspacesEffect] {
        askForChanges([{ .close(id: $0, folder: id.folder) }], on: id.machine)
    }

    /// Asks for a catalog's workspace to go to the end of another folder of its
    /// catalog, or with `nil` to the end of the loose ones.
    mutating func askToMoveCatalogWorkspace(_ id: Workspace.ID, toFolder folder: String?) -> [WorkspacesEffect] {
        guard let workspace = workspaces[id: id], let ref = workspace.catalog, let machine = catalogMachine(of: workspace) else {
            return []
        }

        guard let view = catalog.machines[machine]?.view, folder.map({ view.folder($0) != nil }) ?? true else {
            return []
        }

        let index = view.workspaces(in: folder).filter { $0.id != ref.workspace }.count

        return askForChanges([{ .move(id: $0, workspace: ref.workspace, into: folder, to: index) }], on: machine)
    }
}
