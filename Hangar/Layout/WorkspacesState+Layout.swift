//
//  WorkspacesState+Layout.swift
//  Hangar
//

nonisolated extension WorkspacesState {
    /// The part of the state that is kept between launches: the workspaces and their tabs
    /// in order, their names and directories, what is selected, whether the sidebar is
    /// hidden, and the counters new ids are numbered from.
    var layout: SavedLayout {
        SavedLayout(
            workspaces: workspaces.map { $0.saved(withDirectories: config.restoresTabDirectories) },
            selection: selection,
            isSidebarHidden: isSidebarHidden ? true : nil,
            createdCount: createdCount
        )
    }
}
