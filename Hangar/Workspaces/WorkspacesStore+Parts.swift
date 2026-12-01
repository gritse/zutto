//
//  WorkspacesStore+Parts.swift
//  Hangar
//

// The parts of the state the views show, each as a property that is observed on its
// own: a view that reads `selectedWorkspace` draws again when that workspace changes,
// and not when a tab in another workspace reports a new title.

extension WorkspacesStore {
    /// The window's workspaces, as the sidebar lists them.
    var workspaces: [Workspace] {
        observed(\.workspaces, as: \.workspaces)
    }

    /// The workspace the window shows beside the sidebar.
    var selectedWorkspace: Workspace? {
        observed(\.selectedWorkspace, as: \.selectedWorkspace)
    }

    /// The settings for the current appearance.
    var config: Config {
        observed(\.config, as: \.config)
    }

    /// Whether the selected workspace shows its tab strip.
    var showsTabStrip: Bool {
        observed(\.showsTabStrip, as: \.showsTabStrip)
    }
}
