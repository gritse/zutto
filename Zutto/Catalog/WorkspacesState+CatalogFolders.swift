//
//  WorkspacesState+CatalogFolders.swift
//  Zutto
//

import Foundation
import ZuttoRelay

// What the person asks of a catalog's folders (0.1.6): a new one, with a workspace to
// put into it or none, a folder renamed, deleted or moved among the others, by a drag
// or by its menu, and a workspace moved into another folder or out of its own by its
// menu (a drag is `askToMoveCatalogWorkspaces`'s, in `WorkspacesState+CatalogMoving`).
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

    /// Asks for a folder to be deleted: its workspaces stay, loose, in the order they had
    /// and where the folder was, and its collapsed id goes with it at the mirror.
    mutating func askToDeleteFolder(_ id: WorkspaceFolder.ID) -> [WorkspacesEffect] {
        askForChanges([{ .close(id: $0, folder: id.folder) }], on: id.machine)
    }

    /// Asks for a catalog's workspace to go to the end of another folder of its
    /// catalog, or with `nil` after the last of the loose ones.
    mutating func askToMoveCatalogWorkspace(_ id: Workspace.ID, toFolder folder: String?) -> [WorkspacesEffect] {
        guard let workspace = workspaces[id: id], let ref = workspace.catalog, let machine = catalogMachine(of: workspace) else {
            return []
        }

        guard let view = catalog.machines[machine]?.view, folder.map({ view.folder($0) != nil }) ?? true else {
            return []
        }

        let others = view.siblings(in: folder).map(\.id).filter { $0 != ref.workspace }
        let next = view.idAfterLast(folder: false, in: folder, without: [ref.workspace])
        let index = next.flatMap(others.firstIndex) ?? others.count

        return askForMoves([{ .move(id: $0, workspace: ref.workspace, into: folder, to: index) }], on: machine)
    }

    /// Asks for a folder to stand before another folder of its catalog, or with `nil`
    /// after the last, as it was dropped among its group's folders. Nothing is asked
    /// before a folder the catalog lacks, another machine's or itself.
    mutating func askToMoveFolder(_ id: WorkspaceFolder.ID, before target: WorkspaceFolder.ID?) -> [WorkspacesEffect] {
        guard (target?.machine ?? id.machine) == id.machine, let view = catalog.machines[id.machine]?.view, let folder = view.folder(id.folder) else {
            return []
        }

        let others = view.siblings(in: folder.folder).map(\.id).filter { $0 != folder.id }

        guard let target else {
            let next = view.idAfterLast(folder: true, in: folder.folder, without: [folder.id])

            return askToMoveFolder(id, to: next.flatMap(others.firstIndex) ?? others.count)
        }

        guard view.folder(target.folder) != nil, let index = others.firstIndex(of: target.folder) else {
            return []
        }

        return askToMoveFolder(id, to: index)
    }

    /// Asks for a folder to take the place of the folder above it (`-1`) or below it
    /// (`1`), as Move Up and Move Down do; nothing at the ends.
    mutating func askToMoveFolder(_ id: WorkspaceFolder.ID, by step: Int) -> [WorkspacesEffect] {
        guard let view = catalog.machines[id.machine]?.view, let folder = view.folder(id.folder) else {
            return []
        }

        let siblings = view.siblings(in: folder.folder)
        let folders = siblings.compactMap(\.folder?.id)

        // Once the folder is taken out, the one below it has its place, and going down is
        // going right after that one.
        guard
            let place = folders.firstIndex(of: folder.id),
            folders.indices.contains(place + step),
            let index = siblings.firstIndex(where: { $0.id == folders[place + step] })
        else {
            return []
        }

        return askToMoveFolder(id, to: index)
    }

    /// Asks for one `move` of a folder to a place among the other workspaces and folders
    /// where it is, both counted, as the agent takes it out first and then puts it there,
    /// while its agent answers. A place it stands in already is not asked
    /// (`askForMoves`).
    private mutating func askToMoveFolder(_ id: WorkspaceFolder.ID, to index: Int) -> [WorkspacesEffect] {
        guard catalogAnswers(on: id.machine) else {
            return []
        }

        return askForMoves([{ .move(id: $0, folder: id.folder, to: index) }], on: id.machine)
    }
}
