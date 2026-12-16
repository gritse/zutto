//
//  SavedLayout+MachinesTabs.swift
//  Zutto
//

nonisolated extension SavedLayout {
    /// The layout without the workspaces of machines in the list, which a version
    /// before every listed machine kept a catalog saved: each machine's workspaces
    /// are its agent's catalog's now, which are never saved as workspaces, so a saved
    /// workspace with a machine is always one of those. Their sessions are ended on
    /// the machine by its agent; nothing would find them again. How the window
    /// showed the catalogs (`catalogs`) stays.
    func withoutMachinesWorkspaces() -> SavedLayout {
        var layout = self

        layout.workspaces = workspaces.filter { $0.machine == nil }

        return layout
    }
}
