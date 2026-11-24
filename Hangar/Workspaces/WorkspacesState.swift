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

    var selectedWorkspace: Workspace? {
        workspaces.first { $0.id == selection }
    }
}
