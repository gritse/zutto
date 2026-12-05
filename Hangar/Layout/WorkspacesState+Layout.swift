//
//  WorkspacesState+Layout.swift
//  Hangar
//

nonisolated extension WorkspacesState {
    /// The part of the state that is kept between launches: the workspaces and their tabs
    /// in order, their names, icons, directories and Claude Code sessions, what is selected,
    /// whether the sidebar is hidden, which of its groups are collapsed, and the
    /// counters new ids are numbered from. A workspace that is out of sight because
    /// its machine is switched off is kept too: its sessions run on.
    ///
    /// It is version 2 as soon as one workspace is on another machine, and version 1
    /// otherwise (`SavedLayout`).
    var layout: SavedLayout {
        let hasMachines = workspaces.contains { $0.machine != nil }

        return SavedLayout(
            version: hasMachines ? SavedLayout.currentVersion : SavedLayout.versionWithoutMachines,
            workspaces: workspaces.map { workspace in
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
