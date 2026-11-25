//
//  WorkspacesState+Layout.swift
//  Hangar
//

nonisolated extension WorkspacesState {
    /// The part of the state that is kept between launches: the workspaces and their tabs
    /// in order, their names, what is selected, and the counters new ids are numbered from.
    var layout: SavedLayout {
        SavedLayout(
            workspaces: workspaces.map(\.saved),
            selection: selection,
            createdCount: createdCount
        )
    }
}
