//
//  WorkspacesReducer.swift
//  Hangar
//

import Foundation

/// Applies an action to a window's workspaces and returns the side effects it calls for.
/// This is the only place the state changes.
@discardableResult
nonisolated func workspacesReduce(
    state: inout WorkspacesState,
    action: WorkspacesAction
) -> [WorkspacesEffect] {
    switch action {
    case .addWorkspace:
        state.createdCount += 1

        var workspace = Workspace(
            id: state.createdCount,
            title: String(localized: "Workspace \(state.createdCount)")
        )

        // A new workspace starts with one tab.
        tabsReduce(workspace: &workspace, action: .addTab)

        state.workspaces.append(workspace)
        state.selection = workspace.id

    case .closeWorkspace(let id):
        state.selection = state.workspaces.remove(id: id, selection: state.selection)

    case .selectWorkspace(let id):
        state.selection = id

    case .moveWorkspaces(let ids, let target):
        state.workspaces.move(ids: ids, before: target)

    case .tabs(let action, let id):
        guard let index = state.workspaces.firstIndex(where: { $0.id == id }) else {
            return []
        }

        tabsReduce(workspace: &state.workspaces[index], action: action)

    case .newTab:
        guard let index = state.selectedIndex else {
            return workspacesReduce(state: &state, action: .addWorkspace)
        }

        tabsReduce(workspace: &state.workspaces[index], action: .addTab)

    case .closeTabOrWindow:
        guard let index = state.selectedIndex, let tab = state.workspaces[index].selectedTab else {
            return [.closeWindow]
        }

        tabsReduce(workspace: &state.workspaces[index], action: .closeTab(tab))
    }

    return []
}
