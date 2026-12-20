//
//  WorkspacesState+Folders.swift
//  Zutto
//

import ZuttoRelay

// The folders of workspaces in the window (0.1.6): a machine's are its catalog's,
// mirrored with its workspaces, and only a catalog has them, so This Mac in the old
// view has none. Which are collapsed is the window's own. A folder is never selected:
// the selection is a workspace's, and a workspace selected inside a collapsed folder
// expands it (`expandFolderOfNewSelection`).

nonisolated extension WorkspacesState {
    /// Makes the machine's folders what its catalog has, in its order, and forgets
    /// those collapsed that went.
    mutating func mirrorFolders(of view: Catalog, on machine: CatalogMachine) {
        let mirrored = view.folders.map { WorkspaceFolder(id: WorkspaceFolder.ID(machine: machine, folder: $0.id), name: $0.name) }
        let ids = Set(mirrored.map(\.id))

        folders = folders.filter { $0.id.machine != machine } + mirrored
        collapsedFolders = collapsedFolders.filter { $0.machine != machine || ids.contains($0) }
    }

    /// Forgets a machine's folders, and which were collapsed, as the catalog leaves the
    /// window: how it was shown is kept in the layout first (`savedView(of:)`).
    mutating func forgetFolders(of machine: CatalogMachine) {
        folders.removeAll { $0.id.machine == machine }
        collapsedFolders = collapsedFolders.filter { $0.machine != machine }
    }

    /// The folders of a group of the sidebar, each with its workspaces among those
    /// shown, in its order.
    func sidebarFolders(of section: SidebarSection.ID, among shown: [Workspace]) -> [SidebarFolder] {
        guard let machine = catalogMachine(ofSection: section) else {
            return []
        }

        return folders.filter { $0.id.machine == machine }.map { folder in
            SidebarFolder(
                id: folder.id,
                name: folder.name,
                workspaces: shown.filter { $0.folder == folder.id.folder },
                isExpanded: !collapsedFolders.contains(folder.id)
            )
        }
    }

    /// Whether a folder can be made in a group of the sidebar now: the group is a
    /// catalog's, whose agent answers.
    func takesNewFolders(in section: SidebarSection.ID) -> Bool {
        guard let machine = catalogMachine(ofSection: section) else {
            return false
        }

        return catalog.machines[machine]?.phase == .ready
    }

    /// The group File ▸ New Folder… makes a folder in: the selected workspace's, as
    /// New Workspace's, or This Mac's with none selected.
    var newFolderSection: SidebarSection.ID {
        SidebarSection.ID(machine: selectedWorkspace?.machine)
    }

    /// Whether the question for a new folder's name is up.
    var isAskingForFolderName: Bool {
        newFolderPrompt != nil
    }

    /// What each catalog's workspace in sight offers of folders in its menu, by its id.
    var folderMenus: [Workspace.ID: WorkspaceFolderMenu] {
        var menus: [Workspace.ID: WorkspaceFolderMenu] = [:]

        for workspace in shownWorkspaces {
            menus[workspace.id] = folderMenu(for: workspace)
        }

        return menus
    }

    /// What a workspace's menu offers of folders, or `nil` for a workspace of no
    /// catalog, which is in no folder.
    func folderMenu(for workspace: Workspace) -> WorkspaceFolderMenu? {
        guard let machine = catalogMachine(of: workspace) else {
            return nil
        }

        let others = folders.filter { $0.id.machine == machine && $0.id.folder != workspace.folder }

        return WorkspaceFolderMenu(
            folders: others,
            isInFolder: workspace.folder != nil,
            isEnabled: catalog.machines[machine]?.phase == .ready
        )
    }

    /// The folder a workspace is shown in, by the window's id.
    func folder(of workspace: Workspace) -> WorkspaceFolder.ID? {
        guard let folder = workspace.folder, let machine = catalogMachine(of: workspace) else {
            return nil
        }

        return WorkspaceFolder.ID(machine: machine, folder: folder)
    }

    /// Collapses a folder or expands it.
    mutating func setFolder(_ id: WorkspaceFolder.ID, expanded isExpanded: Bool) {
        if isExpanded {
            collapsedFolders.remove(id)
        } else {
            collapsedFolders.insert(id)
        }
    }

    /// Expands the folder a workspace is in that got selected while the folder was
    /// collapsed, as a group of the sidebar is: the selection never moves to where the
    /// person cannot see it. A folder the action itself collapsed stays collapsed: the
    /// one collapsed around the selected workspace, and those that come back collapsed
    /// from the last launch.
    ///
    /// - Parameters:
    ///   - selectedBefore: The workspace that was selected before the action.
    ///   - collapsedBefore: The folders that were collapsed before the action.
    mutating func expandFolderOfNewSelection(selectedBefore: Workspace.ID?, collapsedBefore: Set<WorkspaceFolder.ID>) {
        guard selection != selectedBefore, let selected = selectedWorkspace, let folder = folder(of: selected) else {
            return
        }

        guard collapsedBefore.contains(folder) else {
            return
        }

        collapsedFolders.remove(folder)
    }
}
