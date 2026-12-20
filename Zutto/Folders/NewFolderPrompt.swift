//
//  NewFolderPrompt.swift
//  Zutto
//

/// The question that asks for a new folder's name: in which group the folder is
/// made, and the workspace that goes into it, when it was asked for from a
/// workspace's Move to Folder ▸ New Folder….
nonisolated struct NewFolderPrompt: Equatable, Sendable {
    let section: SidebarSection.ID

    /// The workspace to put into the new folder, or `nil`.
    var workspace: Workspace.ID?
}
