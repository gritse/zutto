//
//  Workspace+Saved.swift
//  Hangar
//

// Both directions between a workspace in the state and the one kept between launches.

nonisolated extension Workspace {
    /// The workspace as it is kept between launches. Without directories, the file
    /// holds no paths and the tabs come back in the home directory.
    func saved(withDirectories: Bool) -> SavedWorkspace {
        SavedWorkspace(
            id: id,
            number: number == id ? nil : number,
            name: name,
            tabs: tabs.map { tab in
                SavedTab(number: tab.id.number, name: tab.name, directory: withDirectories ? tab.directory : nil)
            },
            selectedTab: selectedTab?.number,
            createdTabCount: createdTabCount
        )
    }

    /// A saved workspace as it goes back into the state.
    ///
    /// A selection that points at no tab moves to the first one, and a tab counter that
    /// is behind a number in use is raised to it, so that number is not handed out twice.
    ///
    /// - Parameter withDirectories: Whether the tabs get their saved directories back.
    init(saved: SavedWorkspace, withDirectories: Bool = true) {
        let tabs = saved.tabs.map { tab in
            WorkspaceTab(
                id: WorkspaceTab.ID(workspace: saved.id, number: tab.number),
                name: tab.name,
                directory: withDirectories ? tab.directory : nil
            )
        }

        let selected = tabs.first { $0.id.number == saved.selectedTab } ?? tabs.first

        self.init(
            id: saved.id,
            number: saved.number ?? saved.id,
            name: saved.name,
            tabs: tabs,
            selectedTab: selected?.id,
            createdTabCount: max(saved.createdTabCount, tabs.map(\.id.number).max() ?? 0)
        )
    }
}
