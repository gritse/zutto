//
//  NewWorkspaceChoice.swift
//  Zutto
//

/// What the person does with the "+" in the toolbar: each makes a workspace, or asks where.
nonisolated enum NewWorkspaceChoice: Equatable, Sendable {
    /// One where the selected workspace is.
    case whereSelected

    /// One on the machine of this group.
    case on(SidebarSection.ID)

    /// One in a recent directory.
    case inRecent(RecentDirectory)

    /// One in a directory on this Mac that the person is to be asked for.
    case inOther
}
