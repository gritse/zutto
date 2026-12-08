//
//  WorkspacesState+Layout.swift
//  Hangar
//

nonisolated extension WorkspacesState {
    /// The part of the state that is kept between launches: the workspaces and their tabs
    /// in order, their names, icons, directories and Claude Code sessions, what is selected,
    /// whether the sidebar is hidden, which of its groups are collapsed, and the
    /// counters new ids are numbered from. A workspace of a catalog is not in it. A workspace that is out of sight because
    /// its machine is switched off is kept too: its sessions run on.
    ///
    /// It is version 2 as soon as one workspace is on another machine, and version 1
    /// otherwise (`SavedLayout`).
    var layout: SavedLayout {
        // A catalog's workspaces are its agent's, which keeps them; beside them, this
        // Mac's only other one ends with the app ("Log In…").
        let kept = workspaces.filter { $0.catalog == nil && !(usesCatalogOnThisMac && $0.machine == nil) }
        let hasMachines = kept.contains { $0.machine != nil }

        return SavedLayout(
            version: hasMachines ? SavedLayout.currentVersion : SavedLayout.versionWithoutMachines,
            workspaces: kept.map { workspace in
                workspace.saved(
                    withDirectories: config.restoresTabDirectories,
                    withClaudeSessions: config.restoresClaudeSessions
                )
            },
            selection: selection,
            isSidebarHidden: isSidebarHidden ? true : nil,
            isThisMacCollapsed: collapsedSections.savedThisMac,
            collapsedMachines: collapsedSections.savedMachines,
            createdCount: createdCount
        )
    }
}
