//
//  WorkspaceFolderMenu.swift
//  Zutto
//

/// What a catalog's workspace's menu offers of folders: the folders of its group it
/// can be moved to, every one but its own, and whether it is in one, to be taken
/// out of. Greyed out while the catalog's agent does not answer.
nonisolated struct WorkspaceFolderMenu: Equatable, Sendable {
    /// The other folders of its group, those in another one too, in the order the
    /// sidebar lists them.
    let folders: [WorkspaceFolder]

    /// Whether the workspace is in a folder, which "Remove from Folder" takes it out of.
    let isInFolder: Bool

    /// Whether its catalog's agent answers.
    let isEnabled: Bool

    /// Whether New Folder… can make a folder in its group: not at the most folders
    /// (`takesNewFolders`), where it is greyed out as ⇧⌘N is, and the header offers
    /// none.
    var takesNewFolder = true

    /// Whether there is a folder to move it to, beside a new one.
    var hasOtherFolders: Bool {
        !folders.isEmpty
    }
}
