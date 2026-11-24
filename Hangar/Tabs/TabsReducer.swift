//
//  TabsReducer.swift
//  Hangar
//

import Foundation

/// Applies an action to the tabs of one workspace and returns the side effects it calls for.
/// This is the only place the tabs change.
@discardableResult
nonisolated func tabsReduce(workspace: inout Workspace, action: TabsAction) -> [TabsEffect] {
    switch action {
    case .addTab:
        workspace.createdTabCount += 1

        let tab = WorkspaceTab(
            id: WorkspaceTab.ID(workspace: workspace.id, number: workspace.createdTabCount)
        )

        workspace.tabs.append(tab)
        workspace.selectedTab = tab.id

        return [.startSession(tab.id)]

    case .requestCloseTab(let id):
        guard workspace.tabs.contains(where: { $0.id == id }) else {
            return []
        }

        return [.checkRunningProcess(id)]

    case .closeTab(let id):
        guard workspace.tabs.contains(where: { $0.id == id }) else {
            return []
        }

        workspace.selectedTab = workspace.tabs.remove(id: id, selection: workspace.selectedTab)

        return [.endSession(id)]

    case .selectTab(let id):
        workspace.selectedTab = id

        return []

    case .moveTabs(let ids, let target):
        workspace.tabs.move(ids: ids, before: target)

        return []

    case .titleChanged(let id, let title):
        guard let index = workspace.tabs.firstIndex(where: { $0.id == id }) else {
            return []
        }

        workspace.tabs[index].title = title

        return []

    case .renameTab(let id, let name):
        guard let index = workspace.tabs.firstIndex(where: { $0.id == id }) else {
            return []
        }

        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)

        workspace.tabs[index].name = name.isEmpty ? nil : name

        return []

    case .focusTerminal:
        guard let tab = workspace.selectedTab else {
            return []
        }

        return [.focusTerminal(tab)]
    }
}
