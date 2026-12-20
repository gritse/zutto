//
//  NewFolderPrompt.swift
//  Zutto
//

/// The question that asks for a new folder's name, which the window's sheet is
/// presented from: in which group the folder is made, and the workspace that goes into
/// it, when it was asked for from a workspace's Move to Folder ▸ New Folder…. One is
/// up at a time; Create answers the one there is, once.
nonisolated struct NewFolderPrompt: Identifiable, Hashable, Sendable {
    let section: SidebarSection.ID

    /// The workspace to put into the new folder, or `nil`.
    var workspace: Workspace.ID?

    /// The sheet's: another question is another sheet.
    var id: Self { self }
}
