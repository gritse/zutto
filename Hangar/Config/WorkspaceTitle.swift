//
//  WorkspaceTitle.swift
//  Hangar
//

/// What a workspace the person has not named is called, in the words of the
/// `workspace-title` setting. Either way the name follows the workspace's first tab.
nonisolated enum WorkspaceTitle: String, CaseIterable, Sendable {
    /// What the first tab shows in the tab strip: its name, or else its terminal's
    /// title, or else the directory its shell is in. Never its position.
    case tab

    /// The name of the directory the first tab's shell is in, without the path to it.
    case directory
}
