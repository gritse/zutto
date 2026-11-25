//
//  WorkspacesReducer.swift
//  Hangar
//

import Foundation

/// Applies an action to a window's state and returns the side effects it calls for.
/// This is the only place the state changes.
///
/// Whatever the action changed in the layout is saved along with it, once the layout of
/// the last launch has been brought back and until the app quits.
@discardableResult
nonisolated func workspacesReduce(
    state: inout WorkspacesState,
    action: WorkspacesAction
) -> [WorkspacesEffect] {
    let wasSaving = state.layoutPhase.isSaving
    let layout = state.layout

    var effects = reduce(state: &state, action: action)

    if wasSaving, state.layoutPhase.isSaving, state.layout != layout {
        effects.append(.saveLayout(state.layout))
    }

    return effects
}

private nonisolated func reduce(state: inout WorkspacesState, action: WorkspacesAction) -> [WorkspacesEffect] {
    switch action {
    case .windowAppeared:
        guard state.layoutPhase == .idle else {
            return []
        }

        return [.loadLayout]

    case .appWillQuit:
        state.layoutPhase = .closed

        return []

    case .layoutLoaded(let layout):
        guard state.layoutPhase == .idle else {
            return []
        }

        state.layoutPhase = .loaded

        return restore(layout, in: &state)

    case .layoutLoadFailed(let message):
        guard state.layoutPhase == .idle else {
            return []
        }

        state.layoutPhase = .failed(message: message)

        return reduce(state: &state, action: .addWorkspace)

    case .layoutSaveFailed(let message):
        guard state.layoutPhase.isSaving else {
            return []
        }

        state.layoutPhase = .failed(message: message)

        return []

    case .appearanceChanged(let isDark):
        return [.loadConfig(isDark: isDark)]

    case .configLoaded(let config):
        state.config = config

        return [.applyConfig(config)]

    case .addWorkspace:
        state.createdCount += 1

        var workspace = Workspace(id: state.createdCount, title: Workspace.defaultTitle(for: state.createdCount))

        // A new workspace starts with one tab.
        let effects = tabsReduce(workspace: &workspace, action: .addTab)

        state.workspaces.append(workspace)
        state.selection = workspace.id

        return effects.map(WorkspacesEffect.tabs)

    case .closeWorkspace(let id):
        let closed = state.workspaces.filter { $0.id == id }

        state.selection = state.workspaces.remove(id: id, selection: state.selection)
        withdrawQuestion(in: &state, aboutWorkspace: id)

        return endSessions(of: closed)

    case .selectWorkspace(let id):
        state.selection = id

        return []

    case .moveWorkspaces(let ids, let target):
        state.workspaces.move(ids: ids, before: target)

        return []

    case .renameWorkspace(let id, let name):
        guard let index = state.workspaces.firstIndex(where: { $0.id == id }) else {
            return []
        }

        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let isDefault = name.isEmpty || name == state.workspaces[index].title

        state.workspaces[index].name = isDefault ? nil : name

        return []

    case .tabs(let action, let id):
        guard let index = state.workspaces.firstIndex(where: { $0.id == id }) else {
            return []
        }

        // The tab may close on its own, when its shell exits, while a question about it is open.
        if case .closeTab(let tab) = action, state.closeConfirmation?.target == .tab(tab) {
            state.closeConfirmation = nil
        }

        return tabsReduce(workspace: &state.workspaces[index], action: action).map(effect(for:))

    case .newTab:
        guard let workspace = state.selectedWorkspace else {
            return reduce(state: &state, action: .addWorkspace)
        }

        return reduce(state: &state, action: .tabs(.addTab, in: workspace.id))

    case .focusTerminal:
        guard let workspace = state.selectedWorkspace else {
            return []
        }

        return reduce(state: &state, action: .tabs(.focusTerminal, in: workspace.id))

    case .closeTabOrWindow:
        guard let workspace = state.selectedWorkspace, let tab = workspace.selectedTab else {
            return [.quit]
        }

        return reduce(state: &state, action: .tabs(.requestCloseTab(tab), in: workspace.id))

    case .requestCloseWorkspace(let id):
        guard let workspace = state.workspaces.first(where: { $0.id == id }) else {
            return []
        }

        return [.checkRunningProcesses(.workspace(id), tabs: workspace.tabs.map(\.id))]

    case .requestCloseWindow:
        return [.quit]

    case .runningProcessesChecked(let target, let processNames):
        guard !processNames.isEmpty else {
            return close(target, in: &state)
        }

        state.closeConfirmation = CloseConfirmation(target: target, processNames: processNames)

        return []

    case .confirmClose:
        guard let target = state.closeConfirmation?.target else {
            return []
        }

        state.closeConfirmation = nil

        return close(target, in: &state)

    case .cancelClose:
        state.closeConfirmation = nil

        return []
    }
}

/// Brings back the saved workspaces and asks for a fresh shell for each of their tabs.
/// With no workspace saved, the window gets its first one.
private nonisolated func restore(_ layout: SavedLayout?, in state: inout WorkspacesState) -> [WorkspacesEffect] {
    state.createdCount = layout?.createdCount ?? 0

    guard let layout, !layout.workspaces.isEmpty else {
        return reduce(state: &state, action: .addWorkspace)
    }

    let workspaces = layout.workspaces.map(Workspace.init(saved:))
    let selected = workspaces.first { $0.id == layout.selection } ?? workspaces.first

    state.workspaces = workspaces
    state.selection = selected?.id

    // A counter that is behind an id in use would hand that id out a second time.
    state.createdCount = max(state.createdCount, workspaces.map(\.id).max() ?? 0)

    return state.allTabs.map { .tabs(.startSession($0.id)) }
}

/// Closes the target without asking.
private nonisolated func close(_ target: CloseTarget, in state: inout WorkspacesState) -> [WorkspacesEffect] {
    switch target {
    case .tab(let tab):
        reduce(state: &state, action: .tabs(.closeTab(tab), in: tab.workspace))

    case .workspace(let id):
        reduce(state: &state, action: .closeWorkspace(id))
    }
}

/// A tab's wish to know what it is running becomes the window's check for closing that tab.
private nonisolated func effect(for effect: TabsEffect) -> WorkspacesEffect {
    switch effect {
    case .checkRunningProcess(let tab):
        .checkRunningProcesses(.tab(tab), tabs: [tab])

    case .startSession, .endSession, .focusTerminal:
        .tabs(effect)
    }
}

/// Drops an open question about a workspace that is gone, or about one of its tabs.
private nonisolated func withdrawQuestion(in state: inout WorkspacesState, aboutWorkspace id: Workspace.ID) {
    switch state.closeConfirmation?.target {
    case .workspace(id):
        state.closeConfirmation = nil

    case .tab(let tab) where tab.workspace == id:
        state.closeConfirmation = nil

    default:
        break
    }
}

/// The effects that end the session of every tab in the given workspaces.
private nonisolated func endSessions(of workspaces: [Workspace]) -> [WorkspacesEffect] {
    workspaces.flatMap(\.tabs).map { .tabs(.endSession($0.id)) }
}
