//
//  SidebarItem.swift
//  Zutto
//

/// What a group of the sidebar has, and a folder: workspaces and folders, in one order,
/// any of the two beside any other.
nonisolated enum SidebarItem: Identifiable, Equatable, Sendable {
    case workspace(Workspace)
    case folder(SidebarFolder)

    var id: SidebarRowID {
        switch self {
        case .workspace(let workspace): .workspace(workspace.id)
        case .folder(let folder): .folder(folder.id)
        }
    }

    /// The workspaces it stands for: itself, or all in the folder, at any depth, in the
    /// order they are listed.
    var everyWorkspace: [Workspace] {
        switch self {
        case .workspace(let workspace): [workspace]
        case .folder(let folder): folder.everyWorkspace
        }
    }
}
