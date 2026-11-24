//
//  WorkspacesReducer.swift
//  Hangar
//

import Foundation

/// Applies an action to a window's state and returns the side effects it calls for.
/// This is the only place the state changes.
@discardableResult
nonisolated func workspacesReduce(
    state: inout WorkspacesState,
    action: WorkspacesAction
) -> [WorkspacesEffect] {
    switch action {
    case .windowAppeared:
        guard state.workspaces.isEmpty else {
            return []
        }

        return workspacesReduce(state: &state, action: .addWorkspace)

    case .windowClosed:
        return endSessions(of: state.workspaces)

    case .appearanceChanged(let isDark):
        return [.loadConfig(isDark: isDark)]

    case .configLoaded(let config):
        state.config = config

        return [.applyConfig(config)]

    case .addWorkspace:
        state.createdCount += 1

        var workspace = Workspace(
            id: state.createdCount,
            title: String(localized: "Workspace \(state.createdCount)")
        )

        // A new workspace starts with one tab.
        let effects = tabsReduce(workspace: &workspace, action: .addTab)

        state.workspaces.append(workspace)
        state.selection = workspace.id

        return effects.map(WorkspacesEffect.tabs)

    case .closeWorkspace(let id):
        let closed = state.workspaces.filter { $0.id == id }

        state.selection = state.workspaces.remove(id: id, selection: state.selection)

        return endSessions(of: closed)

    case .selectWorkspace(let id):
        state.selection = id

        return []

    case .moveWorkspaces(let ids, let target):
        state.workspaces.move(ids: ids, before: target)

        return []

    case .tabs(let action, let id):
        guard let index = state.workspaces.firstIndex(where: { $0.id == id }) else {
            return []
        }

        return tabsReduce(workspace: &state.workspaces[index], action: action).map(WorkspacesEffect.tabs)

    case .newTab:
        guard let workspace = state.selectedWorkspace else {
            return workspacesReduce(state: &state, action: .addWorkspace)
        }

        return workspacesReduce(state: &state, action: .tabs(.addTab, in: workspace.id))

    case .closeTabOrWindow:
        guard let workspace = state.selectedWorkspace, let tab = workspace.selectedTab else {
            return [.closeWindow]
        }

        return workspacesReduce(state: &state, action: .tabs(.closeTab(tab), in: workspace.id))
    }
}

/// The effects that end the session of every tab in the given workspaces.
private nonisolated func endSessions(of workspaces: [Workspace]) -> [WorkspacesEffect] {
    workspaces.flatMap(\.tabs).map { .tabs(.endSession($0.id)) }
}
