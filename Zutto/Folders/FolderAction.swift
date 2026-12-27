//
//  FolderAction.swift
//  Zutto
//

/// What the person does to one folder, on its row in the sidebar or in its menu.
nonisolated enum FolderAction: Equatable, Sendable {
    /// The person collapsed the folder to its row, or expanded it again, with a click
    /// anywhere on the row. The keyboard goes back to the terminal in front.
    case setExpanded(Bool)

    /// The person named the folder in its rename popover. A name of which nothing is
    /// left once trimmed is not asked: a folder has a name.
    case rename(String)

    /// The rename popover came up: it has the keyboard until it goes away.
    case renameBegan

    /// The rename popover went away, however the renaming ended. The keyboard goes back
    /// to the terminal of the tab in front.
    case renameEnded

    /// The person asked for a workspace in the folder, with New Workspace in Folder: it
    /// is the folder's last, and selected. Its shell starts where most of the folder's
    /// workspaces are (`WorkspacesState.directoryForNewWorkspace(in:)`).
    case newWorkspace

    /// The person deleted the folder, from its menu or as VoiceOver's action. Nothing
    /// ends, so nothing is asked first: what is in it stays, where it was. The keyboard
    /// goes back to the terminal in front, either way: VoiceOver's cursor, whose folder is
    /// gone, follows it there.
    case delete

    /// The person chose Move Up in the folder's menu or as VoiceOver's action: it goes
    /// above the workspace or the folder above it. From its menu, the keyboard goes back to
    /// the terminal in front; from VoiceOver, it stays, so that VoiceOver stays on the
    /// folder.
    case moveUp(FolderActionOrigin)

    /// The person chose Move Down in the folder's menu or as VoiceOver's action: it
    /// goes below the workspace or the folder below it. The keyboard goes as with Move Up.
    case moveDown(FolderActionOrigin)
}
