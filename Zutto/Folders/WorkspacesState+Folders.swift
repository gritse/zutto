//
//  WorkspacesState+Folders.swift
//  Zutto
//

import ZuttoRelay

// The folders of workspaces in the window (0.1.6): a machine's are its catalog's,
// mirrored with its workspaces, and only a catalog has them, so This Mac in the old
// view has none. Which are collapsed is the window's own. A folder is never selected:
// the selection is a workspace's, and a collapsed folder the selected workspace
// lands in, or is moved into, expands (`expandFolderOfSelection`).

nonisolated extension WorkspacesState {
    /// Makes the machine's folders what its catalog has, in its order, where the
    /// machine's stood among the others' (at the end the first time), and forgets those
    /// collapsed that went. A machine's are always together, so that mirroring one
    /// machine leaves the others' where they are.
    mutating func mirrorFolders(of view: Catalog, on machine: CatalogMachine) {
        let mirrored = view.folders.map { WorkspaceFolder(id: WorkspaceFolder.ID(machine: machine, folder: $0.id), name: $0.name) }
        let ids = Set(mirrored.map(\.id))
        let first = folders.firstIndex { $0.id.machine == machine } ?? folders.endIndex
        let place = folders[..<first].filter { $0.id.machine != machine }.count
        var others = folders.filter { $0.id.machine != machine }

        others.insert(contentsOf: mirrored, at: place)

        folders = others
        collapsedFolders = collapsedFolders.filter { $0.machine != machine || ids.contains($0) }
    }

    /// Forgets a machine's folders, and which were collapsed, as the catalog leaves the
    /// window: how it was shown is kept in the layout first (`savedView(of:)`).
    mutating func forgetFolders(of machine: CatalogMachine) {
        folders.removeAll { $0.id.machine == machine }
        collapsedFolders = collapsedFolders.filter { $0.machine != machine }
    }

    /// The folders of a group of the sidebar, each with its workspaces among those
    /// shown, in its order, the first not moving up and the last not moving down.
    func sidebarFolders(of section: SidebarSection.ID, among shown: [Workspace]) -> [SidebarFolder] {
        guard let machine = catalogMachine(ofSection: section) else {
            return []
        }

        let canChange = catalogAnswers(on: machine)
        let takesNewWorkspaces = catalogTakesAWorkspace(on: machine)
        let mine = folders.filter { $0.id.machine == machine }

        return mine.enumerated().map { index, folder in
            SidebarFolder(
                id: folder.id,
                name: folder.name,
                workspaces: shown.filter { $0.folder == folder.id.folder },
                isExpanded: !collapsedFolders.contains(folder.id),
                canChange: canChange,
                takesNewWorkspaces: takesNewWorkspaces,
                canMoveUp: canChange && index > 0,
                canMoveDown: canChange && index < mine.count - 1
            )
        }
    }

    /// Whether a folder can be made in a group of the sidebar now: the group is a
    /// catalog's, whose agent answers, and which has fewer than the most folders
    /// (`CatalogLimits.folders`), so that New Folder… is greyed out, never a request
    /// the agent refuses.
    func takesNewFolders(in section: SidebarSection.ID) -> Bool {
        guard let machine = catalogMachine(ofSection: section), catalogAnswers(on: machine) else {
            return false
        }

        return (catalog.machines[machine]?.view?.folders.count ?? 0) < CatalogLimits.folders
    }

    /// Puts up the question for a new folder's name, in a group that takes a folder
    /// now, with the workspace to go into it or none. One is up at a time: a second
    /// would take the first one's place, and its workspace.
    mutating func askForNewFolderName(in section: SidebarSection.ID, moving workspace: Workspace.ID?) {
        guard newFolderPrompt == nil, takesNewFolders(in: section) else {
            return
        }

        newFolderPrompt = NewFolderPrompt(section: section, workspace: workspace)
    }

    /// What the sidebar's list is made anew for.
    var sidebarListID: SidebarListID {
        SidebarListID(isGrouped: isSidebarGrouped, folders: Set(folders.map(\.id)))
    }

    /// Whether the plain sidebar offers New Folder… on its empty space: there is no
    /// group header to offer it, and This Mac takes a folder.
    var offersNewFolderInEmptySpace: Bool {
        !isSidebarGrouped && takesNewFolders(in: .thisMac)
    }

    /// Whether a folder's rename popover has its anchor on screen: the folder is
    /// there, and its machine in sight.
    func isOnScreen(_ folder: WorkspaceFolder.ID) -> Bool {
        guard folders[id: folder] != nil else {
            return false
        }

        guard let name = folder.machine.remoteName else {
            return true
        }

        return remotes.machine(named: name)?.isEnabled == true
    }

    /// The group File ▸ New Folder… makes a folder in: the selected workspace's, as
    /// New Workspace's, or This Mac's with none selected.
    var newFolderSection: SidebarSection.ID {
        SidebarSection.ID(machine: selectedWorkspace?.machine)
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
            isEnabled: catalogAnswers(on: machine),
            takesNewFolder: takesNewFolders(in: SidebarSection.ID(machine: workspace.machine))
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

    /// Expands the collapsed folder the selected workspace is in when it got there in
    /// this action, so that the selection never is where the person cannot see it: a
    /// workspace selected inside a folder that was collapsed, as a group of the
    /// sidebar is, and the selected workspace moved into a collapsed folder, by this
    /// window or another Zutto. A folder the action itself collapsed stays collapsed:
    /// the one collapsed around the selected workspace, and those that come back
    /// collapsed from the last launch.
    ///
    /// - Parameters:
    ///   - selectedBefore: The workspace that was selected before the action.
    ///   - folderBefore: The folder that one was in before the action.
    ///   - collapsedBefore: The folders that were collapsed before the action.
    mutating func expandFolderOfSelection(
        selectedBefore: Workspace.ID?,
        folderBefore: WorkspaceFolder.ID?,
        collapsedBefore: Set<WorkspaceFolder.ID>
    ) {
        guard let selected = selectedWorkspace, let folder = folder(of: selected), collapsedFolders.contains(folder) else {
            return
        }

        let landed = selection != selectedBefore && collapsedBefore.contains(folder)
        let movedIn = selection == selectedBefore && folder != folderBefore

        guard landed || movedIn else {
            return
        }

        collapsedFolders.remove(folder)
    }
}
