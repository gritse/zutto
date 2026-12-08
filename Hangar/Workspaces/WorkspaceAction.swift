//
//  WorkspaceAction.swift
//  Hangar
//

/// What the person does to one workspace, in its row of the sidebar.
nonisolated enum WorkspaceAction: Equatable, Sendable {
    /// The person named the workspace. An empty name turns it back into an unnamed
    /// workspace, which is called after its first tab.
    case rename(String)

    /// The rename popover went away, however the renaming ended. The keyboard goes back
    /// to the terminal of the tab in front.
    case renameEnded

    /// The person chose an icon for the workspace.
    case iconPicked(WorkspaceIconChoice)

    /// The person chose a colour for the workspace's icon, or with `nil` the sidebar's own.
    case colorPicked(WorkspaceColor?)

    /// The person gave the workspace back its default icon: the terminal, in the
    /// sidebar's own colour.
    case iconReset

    /// The person asked to close the workspace. If one of its tabs is running a process,
    /// that is confirmed first.
    case closeRequested

    /// The person dropped tabs of another workspace on the row. They move to the end of
    /// this workspace's strip, with their shells running. This workspace keeps its
    /// selected tab, and the window keeps the workspace it shows. The ids may come in
    /// any order: the tabs keep the order they had.
    case tabsDropped([WorkspaceTab.ID])

    /// Whether it changes what the workspace is called or how it looks.
    var changesTheWorkspace: Bool {
        switch self {
        case .rename, .iconPicked, .colorPicked, .iconReset: true
        case .renameEnded, .closeRequested, .tabsDropped: false
        }
    }
}
