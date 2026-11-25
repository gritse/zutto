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
        return addTab(to: &workspace, directory: nil)

    case .newTab:
        guard let selected = workspace.selectedTab else {
            return addTab(to: &workspace, directory: nil)
        }

        return [.checkDirectoryForNewTab(selected)]

    case .newTabDirectoryChecked(let directory):
        return addTab(to: &workspace, directory: directory)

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

    case .goToTab(let position):
        guard workspace.tabs.indices.contains(position - 1) else {
            return []
        }

        workspace.selectedTab = workspace.tabs[position - 1].id

        return []

    case .selectLastTab:
        workspace.selectedTab = workspace.tabs.last?.id ?? workspace.selectedTab

        return []

    case .selectNextTab:
        workspace.selectedTab = workspace.tabs.id(steppingFrom: workspace.selectedTab, by: 1)

        return []

    case .selectPreviousTab:
        workspace.selectedTab = workspace.tabs.id(steppingFrom: workspace.selectedTab, by: -1)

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

    case .directoryChanged(let id, let directory):
        guard let index = workspace.tabs.firstIndex(where: { $0.id == id }) else {
            return []
        }

        workspace.tabs[index].directory = directory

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

    case .clearScreen:
        guard let tab = workspace.selectedTab else {
            return []
        }

        return [.clearScreen(tab)]
    }
}

/// Appends a tab, selects it and asks for its shell. The shell starts in `directory`,
/// or in the home directory without one.
private nonisolated func addTab(to workspace: inout Workspace, directory: String?) -> [TabsEffect] {
    workspace.createdTabCount += 1

    let tab = WorkspaceTab(
        id: WorkspaceTab.ID(workspace: workspace.id, number: workspace.createdTabCount),
        directory: directory
    )

    workspace.tabs.append(tab)
    workspace.selectedTab = tab.id

    return [.startSession(tab.id)]
}
