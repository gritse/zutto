//
//  Workspace+Saved.swift
//  Hangar
//

// Both directions between a workspace in the state and the one kept between launches.

nonisolated extension Workspace {
    /// The workspace as it is kept between launches.
    var saved: SavedWorkspace {
        SavedWorkspace(
            id: id,
            name: name,
            tabs: tabs.map { SavedTab(number: $0.id.number, name: $0.name, directory: $0.directory) },
            selectedTab: selectedTab?.number,
            createdTabCount: createdTabCount
        )
    }

    /// A saved workspace as it goes back into the state.
    ///
    /// A selection that points at no tab moves to the first one, and a tab counter that
    /// is behind a number in use is raised to it, so that number is not handed out twice.
    init(saved: SavedWorkspace) {
        let tabs = saved.tabs.map { tab in
            WorkspaceTab(
                id: WorkspaceTab.ID(workspace: saved.id, number: tab.number),
                name: tab.name,
                directory: tab.directory
            )
        }

        let selected = tabs.first { $0.id.number == saved.selectedTab } ?? tabs.first

        self.init(
            id: saved.id,
            title: Workspace.defaultTitle(for: saved.id),
            name: saved.name,
            tabs: tabs,
            selectedTab: selected?.id,
            createdTabCount: max(saved.createdTabCount, tabs.map(\.id.number).max() ?? 0)
        )
    }
}
