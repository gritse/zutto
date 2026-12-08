//
//  WorkspacesState+NewWorkspace.swift
//  Hangar
//

// Where a new workspace that names no machine goes (⌘N, a "+" without a machine):
// on the machine of the selected workspace, or on this Mac when none is selected.

nonisolated extension WorkspacesState {
    /// Whether a new workspace that names no machine can be made now: the selected
    /// workspace's machine, or this Mac without a selection, takes one. A catalog's
    /// takes one once its agent answered, and a machine the list does not have takes
    /// none. While it cannot, New Workspace and the "+" that names no machine are
    /// greyed out, and New Workspace On still offers this Mac and the machines.
    var canAddWorkspace: Bool {
        guard let workspace = selectedWorkspace else {
            return thisMacTakesAWorkspace
        }

        if let machine = catalogMachine(of: workspace) {
            return catalogTakesAWorkspace(on: machine)
        }

        switch host(of: workspace) {
        case .thisMac: return thisMacTakesAWorkspace
        case .machine: return true
        case .unavailable: return false
        }
    }

    /// Whether this Mac takes a workspace: always, but for its catalog before its
    /// agent answered.
    private var thisMacTakesAWorkspace: Bool {
        !usesCatalogOnThisMac || catalogTakesAWorkspace(on: .thisMac)
    }

    /// Whether a machine's catalog may be asked for a workspace now.
    private func catalogTakesAWorkspace(on machine: CatalogMachine) -> Bool {
        catalog.machines[machine]?.phase == .ready && mayAskForSessions(on: machine)
    }
}
