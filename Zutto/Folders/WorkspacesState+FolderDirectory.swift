//
//  WorkspacesState+FolderDirectory.swift
//  Zutto
//

nonisolated extension WorkspacesState {
    /// Where the shell of a new workspace made on a folder starts: in the directory most
    /// of the folder's workspaces are in, with `folder-inherit-working-directory`, and
    /// otherwise, as in an empty folder, where one made on the header of the folder's
    /// machine does. `nil` for the home folder there.
    func directoryForNewWorkspace(in folder: WorkspaceFolder.ID) -> String? {
        if config.newWorkspacesTakeFoldersDirectory, let common = commonDirectory(of: folder) {
            return common
        }

        guard config.newWorkspacesInheritDirectory else {
            return nil
        }

        return recentTab(onMachineOf: SidebarSection.ID(machine: folder.machine.remoteName))?.tab.directory
    }

    /// The directory most of a folder's workspaces are in, those of a folder in it too:
    /// each counts once, by its selected tab, so that one the person went elsewhere in
    /// does not decide for the others. Between directories as many are in, the workspace
    /// selected most recently decides, and the first in the sidebar when none of them was
    /// selected yet, as after a launch, which keeps no history. `nil` when no directory
    /// is known there.
    func commonDirectory(of folder: WorkspaceFolder.ID) -> String? {
        let inside = shownWorkspaces.filter { foldersAbove($0).contains(folder) }
        let recent = recentWorkspaces.ids.compactMap { inside[id: $0] }
        let others = inside.filter { !recentWorkspaces.ids.contains($0.id) }

        // The most recent first, so that the first directory with the most is the one.
        let directories = (recent + others).compactMap { workspace in
            workspace.selectedTab.flatMap { workspace.tabs[id: $0]?.directory }
        }

        let counts = Dictionary(directories.map { ($0, 1) }, uniquingKeysWith: +)
        let most = counts.values.max()

        return directories.first { counts[$0] == most }
    }
}
