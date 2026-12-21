//
//  MachineHeaderAction.swift
//  Zutto
//

/// What the person does to one machine, on its header in the sidebar.
nonisolated enum MachineHeaderAction: Equatable, Sendable {
    /// The person asked for a workspace on the machine, on its header or in New
    /// Workspace On. With `workspace-inherit-working-directory` its shell starts in
    /// the directory of the selected tab when that is on the machine, and otherwise
    /// of the tab there selected most recently, or of its first workspace with a tab
    /// when none was selected yet; at home without one.
    case newWorkspace

    /// The person asked to try the machine's agent again, and every tab on the
    /// machine.
    case reconnect

    /// The person asked to log in to the machine in a terminal, where `ssh` can ask
    /// them for a password, a passphrase or about the machine's key.
    case logIn

    /// The person collapsed the machine's group in the sidebar, which leaves its
    /// header alone in sight, or expanded it again. The keyboard goes back to the
    /// terminal in front.
    case setExpanded(Bool)

    /// The person asked for a folder in the machine's group (0.1.6), on its header or
    /// with File ▸ New Folder…: its name is asked first (`NewFolderPrompt`).
    case newFolderRequested

    /// The person dropped workspaces dragged in the sidebar on the group's header:
    /// they become the last of its loose ones, also from a folder, which is the way
    /// out of one when the group has no loose workspace to drop them between. A
    /// workspace of another machine moves nothing.
    case workspacesDropped([Workspace.ID])
}
