//
//  WorkspacesState.swift
//  Hangar
//

/// The workspaces of one window and which of them is selected.
nonisolated struct WorkspacesState: Equatable, Sendable {
    var workspaces: [Workspace] = []

    var selection: Workspace.ID?

    /// How many workspaces the window has created so far. New ids and titles are numbered from it.
    var createdCount = 0

    /// Where the selected workspace sits in `workspaces`.
    var selectedIndex: Int? {
        workspaces.firstIndex { $0.id == selection }
    }

    var selectedWorkspace: Workspace? {
        selectedIndex.map { workspaces[$0] }
    }
}
