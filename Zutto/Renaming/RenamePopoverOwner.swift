//
//  RenamePopoverOwner.swift
//  Zutto
//

/// What a rename popover that is up renames: a tab or a workspace. The window keeps
/// every one that is up, each until it says it went, so that two that overlap for a
/// moment, the second coming before the first went, leave none forgotten.
nonisolated enum RenamePopoverOwner: Hashable, Sendable {
    case tab(WorkspaceTab.ID)
    case workspace(Workspace.ID)
}
