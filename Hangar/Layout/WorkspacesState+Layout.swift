//
//  WorkspacesState+Layout.swift
//  Hangar
//

nonisolated extension WorkspacesState {
    /// The part of the state that is kept between launches: the workspaces and their tabs
    /// in order, their names, icons, directories and Claude Code sessions, what is selected,
    /// whether the sidebar is hidden, which of its groups are collapsed, the counter new
    /// ids are numbered from, and how the window shows each machine's catalog. A
    /// workspace of a catalog is not in it, only what the window shows of it, by the
    /// catalog's ids. This Mac's workspaces of the old view that the window set aside
    /// while it shows the catalog are in it as they were. A workspace that is out of
    /// sight because its machine is switched off is kept too: its sessions run on.
    ///
    /// It is version 3 as soon as it keeps how a catalog is shown, version 2 as soon as
    /// one workspace is on another machine, and version 1 otherwise (`SavedLayout`).
    var layout: SavedLayout {
        let own = workspaces.filter { $0.catalog == nil }.map { workspace in
            workspace.saved(
                withDirectories: config.restoresTabDirectories,
                withClaudeSessions: config.restoresClaudeSessions
            )
        }

        let kept = setAside + own
        let catalogs = catalogViews
        let version = if !catalogs.isEmpty {
            SavedLayout.versionWithCatalogs
        } else if kept.contains(where: { $0.machine != nil }) {
            SavedLayout.versionWithMachines
        } else {
            SavedLayout.versionWithoutMachines
        }

        return SavedLayout(
            version: version,
            workspaces: kept,
            selection: own.contains { $0.id == selection } ? selection : nil,
            isSidebarHidden: isSidebarHidden ? true : nil,
            isThisMacCollapsed: collapsedSections.savedThisMac,
            collapsedMachines: collapsedSections.savedMachines,
            createdCount: createdCount,
            catalogs: catalogs.isEmpty ? nil : catalogs
        )
    }
}
