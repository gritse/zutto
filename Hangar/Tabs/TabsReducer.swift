//
//  TabsReducer.swift
//  Hangar
//

/// Applies an action to the tabs of one workspace. This is the only place they change.
nonisolated func tabsReduce(workspace: inout Workspace, action: TabsAction) {
    switch action {
    case .addTab:
        workspace.createdTabCount += 1

        let tab = WorkspaceTab(
            id: WorkspaceTab.ID(workspace: workspace.id, number: workspace.createdTabCount)
        )

        workspace.tabs.append(tab)
        workspace.selectedTab = tab.id

    case .closeTab(let id):
        workspace.selectedTab = workspace.tabs.remove(id: id, selection: workspace.selectedTab)

    case .selectTab(let id):
        workspace.selectedTab = id

    case .moveTabs(let ids, let target):
        workspace.tabs.move(ids: ids, before: target)
    }
}
