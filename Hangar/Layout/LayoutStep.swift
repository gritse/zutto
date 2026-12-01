//
//  LayoutStep.swift
//  Hangar
//

/// What the window is to do next for its layout. The layout's reducer knows where the
/// window is with reading and saving; the workspaces are the window's, so what is done
/// to them is handed back to the workspaces reducer.
nonisolated enum LayoutStep: Equatable, Sendable {
    /// Bring back what was saved. With nothing saved, `nil`, this is the first launch,
    /// and the window starts with its first workspace.
    case restore(SavedLayout?)

    /// Start with the first workspace: nothing is read, or what is saved could not be
    /// read or must be left alone.
    case startEmpty

    /// Record where every shell is, and save the layout as it is then.
    case save(directories: [WorkspaceTab.ID: String])
}
