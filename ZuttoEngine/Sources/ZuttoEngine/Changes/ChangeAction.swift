//
//  ChangeAction.swift
//  ZuttoEngine
//

/// What the person asks to change on a machine, as the store's functions say it.
/// Starting an ended session again is the open tab's action (`TabAction.startAgain`),
/// and is asked the same way.
nonisolated enum ChangeAction: Equatable, Sendable {
    /// A tab at the end of a workspace, under an id the store made.
    case newTab(WorkspaceTab.ID, in: Workspace.ID, directory: String?)

    /// A workspace with a first tab, under ids the store made, at the end of a folder
    /// or of the top level.
    case newWorkspace(Workspace.ID, tab: WorkspaceTab.ID, in: WorkspaceFolder.ID?, directory: String?)

    /// A folder with a name as it was typed, at the end of its machine's list.
    case newFolder(WorkspaceFolder.ID, named: String)

    /// A name as it was typed.
    case renameTab(WorkspaceTab.ID, to: String)
    case renameWorkspace(Workspace.ID, to: String)
    case renameFolder(WorkspaceFolder.ID, to: String)

    /// A workspace's icon, one of `Workspace.icons`, and its colour: `nil` gives back
    /// the one a workspace has by itself.
    case setIcon(Workspace.ID, to: String?)
    case setColor(Workspace.ID, to: WorkspaceColor?)

    /// Tabs to a place of a workspace: before another tab of it, or its end.
    case moveTabs([WorkspaceTab.ID], before: WorkspaceTab.ID?, in: Workspace.ID)

    /// Workspaces and folders to a place of a machine's list, before another item
    /// there, or to its end.
    case moveItems([ListItem.ID], before: ListItem.ID?, in: ListPlace)

    /// What the person was asked about is closed.
    case close(ClosingQuestion)

    /// A folder goes, and what is in it stays.
    case deleteFolder(WorkspaceFolder.ID)

    /// The notice of what failed was put away.
    case putAwayWhatFailed
}
