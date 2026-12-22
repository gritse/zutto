//
//  SidebarSection+List.swift
//  Zutto
//

// What the sidebar's `List` draws of a group. It cannot have workspaces and folders mixed
// and still let both be dragged, so it lists the workspaces first and then the folders,
// each in their order.

nonisolated extension SidebarSection {
    /// The workspaces in no folder.
    var workspaces: [Workspace] {
        items.workspaces
    }

    /// The folders, those in another one too, right after it: the list has them all
    /// beside each other, so that none is out of sight.
    var folders: [SidebarFolder] {
        items.everyFolder
    }

    /// Whether workspaces dragged in the sidebar can be dropped on the header: only while
    /// the group has no loose workspace and one in a folder, when the list has no place
    /// between rows to drop that one out of its folder, and its agent answers. Otherwise,
    /// an empty group too, the list takes the place over the header for the end of the
    /// group above.
    var takesDroppedWorkspaces: Bool {
        workspaces.isEmpty && folders.contains { $0.canChange && !$0.workspaces.isEmpty }
    }
}

nonisolated extension SidebarFolder {
    /// The workspaces right in the folder.
    var workspaces: [Workspace] {
        items.workspaces
    }
}

private nonisolated extension [SidebarItem] {
    var workspaces: [Workspace] {
        compactMap { if case .workspace(let workspace) = $0 { workspace } else { nil } }
    }

    var everyFolder: [SidebarFolder] {
        flatMap { item -> [SidebarFolder] in
            guard case .folder(let folder) = item else {
                return []
            }

            return [folder] + folder.items.everyFolder
        }
    }
}
