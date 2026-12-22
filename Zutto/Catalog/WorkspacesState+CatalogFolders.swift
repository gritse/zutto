//
//  WorkspacesState+CatalogFolders.swift
//  Zutto
//

import Foundation
import ZuttoRelay

// What the person asks of a catalog's folders (0.1.6): a new one, with a workspace to
// put into it or none, a folder renamed, deleted or moved one place by its menu, and a
// workspace moved into another folder or out of its own by its menu (a drag of either is
// `askToMove`'s, in `WorkspacesState+CatalogMoving`).
// Each is asked and shown as every change to a catalog is (`askForChanges`): laid over
// the catalog and mirrored at once, and not asked when it changes nothing.

nonisolated extension WorkspacesState {
    /// Asks for a folder at the end of a group, named as the person typed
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

    /// Asks for a folder to be deleted: what is in it stays, in the order it had, where
    /// the folder was, and its collapsed id goes with it at the mirror.
    mutating func askToDeleteFolder(_ id: WorkspaceFolder.ID) -> [WorkspacesEffect] {
        askForChanges([{ .close(id: $0, folder: id.folder) }], on: id.machine)
    }

    /// Asks for a catalog's workspace to go to the end of a folder of its catalog.
    mutating func askToMoveCatalogWorkspace(_ id: Workspace.ID, toFolder folder: String) -> [WorkspacesEffect] {
        guard let workspace = workspaces[id: id], let machine = catalogMachine(of: workspace) else {
            return []
        }

        return askToMove([.workspace(id)], to: SidebarPlace(in: WorkspaceFolder.ID(machine: machine, folder: folder)), on: machine)
    }

    /// Asks for a catalog's workspace to leave its folder, for the one that is in or the
    /// top level: right below the folder.
    mutating func askToTakeOutOfFolder(_ id: Workspace.ID) -> [WorkspacesEffect] {
        guard let workspace = workspaces[id: id], let ref = workspace.catalog, let machine = catalogMachine(of: workspace) else {
            return []
        }

        guard let view = catalog.machines[machine]?.view, let folder = workspace.folder.flatMap(view.folder) else {
            return []
        }

        guard let place = view.siblings(in: folder.folder).firstIndex(where: { $0.id == folder.id }) else {
            return []
        }

        return askForChanges([{ .move(id: $0, workspace: ref.workspace, into: folder.folder, to: place + 1) }], on: machine)
    }

    /// Asks for a folder to go one place up (`-1`) or down (`1`) among the workspaces and
    /// folders where it is, as Move Up and Move Down do; nothing at the ends. The `move`
    /// names the folder it is in, as a drag's does (`askToMove`).
    mutating func askToMoveFolder(_ id: WorkspaceFolder.ID, by step: Int) -> [WorkspacesEffect] {
        guard let view = catalog.machines[id.machine]?.view, let folder = view.folder(id.folder) else {
            return []
        }

        let siblings = view.siblings(in: folder.folder)

        guard let place = siblings.firstIndex(where: { $0.id == folder.id }), siblings.indices.contains(place + step) else {
            return []
        }

        return askForChanges([{ .move(id: $0, folder: folder.id, into: folder.folder, to: place + step) }], on: id.machine)
    }
}
