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

    /// The workspaces a dragged tab can be dropped on.
    var tabDropTargets: Set<Workspace.ID> {
        observed(\.tabDropTargets, as: \.tabDropTargets)
    }

    /// The settings for the current appearance.
    var config: Config {
        observed(\.config, as: \.config)
    }

    /// The tabs of the selected workspace as its tab strip shows them, or `nil` while
    /// the strip does not show.
    var tabStrip: [TabStripEntry]? {
        observed(\.tabStrip, as: \.tabStrip)
    }
}
