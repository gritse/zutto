//
//  SidebarRowID.swift
//  Zutto
//

/// Which row of the sidebar one is: a group's header, a workspace or a folder. It says
/// of itself what it is, so that whoever has only the ids can tell a folder from a
/// workspace.
nonisolated enum SidebarRowID: Hashable, Sendable {
    /// The header of a group, in the sidebar that has groups.
    case section(SidebarSection.ID)

    case workspace(Workspace.ID)
    case folder(WorkspaceFolder.ID)
}
