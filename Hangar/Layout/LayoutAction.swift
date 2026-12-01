//
//  LayoutAction.swift
//  Hangar
//

/// Everything that can happen to the layout that is kept between launches: the answers
/// to reading and saving it.
nonisolated enum LayoutAction: Equatable, Sendable {
    /// The saved layout was read. Its workspaces and tabs come back, each tab with a
    /// fresh shell. With nothing saved, the window gets its first workspace.
    case loaded(SavedLayout?)

    /// The saved layout could not be read. The window starts with its first workspace.
    case loadFailed(message: String)

    /// There is a saved layout that this launch must leave alone. The window starts with
    /// its first workspace and saves nothing, so the layout is still there the next time.
    case leftAlone(message: String)

    /// The wait after the last change to the layout is over: it is time to save. The
    /// save starts with the question where every shell is.
    case saveDue

    /// The answer to "where is every shell?", asked before each save: the directory of
    /// each tab whose shell could tell. The layout is saved with them.
    case directoriesChecked([WorkspaceTab.ID: String])

    /// The layout was saved. A failure before it is over.
    case saved

    /// A change to the layout could not be saved.
    case saveFailed(message: String)
}
