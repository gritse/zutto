//
//  WorkspacesReducer.swift
//  Hangar
//

import Foundation

/// Applies an action to a window's workspaces. This is the only place the state changes.
nonisolated func workspacesReduce(state: inout WorkspacesState, action: WorkspacesAction) {
    switch action {
    case .addWorkspace:
        state.createdCount += 1

        let workspace = Workspace(
            id: state.createdCount,
            title: String(localized: "Workspace \(state.createdCount)")
        )

        state.workspaces.append(workspace)
        state.selection = workspace.id

    case .closeWorkspace(let id):
        guard let index = state.workspaces.firstIndex(where: { $0.id == id }) else {
            return
        }

        state.workspaces.remove(at: index)

        guard state.selection == id else {
            return
        }

        // The selection moves to the workspace that took the closed one's place, or to the last one.
        let neighbor = min(index, state.workspaces.count - 1)

        state.selection = state.workspaces.indices.contains(neighbor) ? state.workspaces[neighbor].id : nil

    case .selectWorkspace(let id):
        state.selection = id

    case .moveWorkspaces(let ids, let target):
        let moving = Set(ids)
        let moved = state.workspaces.filter { moving.contains($0.id) }

        guard !moved.isEmpty else {
            return
        }

        state.workspaces.removeAll { moving.contains($0.id) }

        // Without a target, or when the target itself was moved, the workspaces go to the end.
        let index = state.workspaces.firstIndex { $0.id == target } ?? state.workspaces.endIndex

        state.workspaces.insert(contentsOf: moved, at: index)
    }
}
