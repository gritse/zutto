//
//  WorkspacesState+NewWorkspace.swift
//  Zutto
//

// Where a new workspace that names no machine goes (⌘N, a "+" without a machine):
// on the machine of the selected workspace, in the folder that one is in, its last,
// or at the top level for a loose one; on this Mac when none is selected.

nonisolated extension WorkspacesState {
    /// Whether a new workspace that names no machine can be made now: the selected
    /// workspace's machine, or this Mac without a selection, takes one. A catalog's
    /// takes one once its agent answered. While it cannot, New Workspace and the "+"
    /// that names no machine are greyed out, and New Workspace On still offers this
    /// Mac and the machines.
    var canAddWorkspace: Bool {
        guard let workspace = selectedWorkspace else {
            return thisMacTakesAWorkspace
        }

        if let machine = catalogMachine(of: workspace) {
            return catalogTakesAWorkspace(on: machine)
        }

        // Every machine's workspace is its catalog's.
        return workspace.machine == nil && thisMacTakesAWorkspace
    }

    /// Whether this Mac takes a workspace: always, but for its catalog before its
    /// agent answered.
    private var thisMacTakesAWorkspace: Bool {
        !usesCatalogOnThisMac || catalogTakesAWorkspace(on: .thisMac)
    }

    /// Whether a new workspace can be made on the machine of a group now: this Mac, or
    /// one in the list that is in use and reached.
    func takesAWorkspace(on section: SidebarSection.ID) -> Bool {
        guard let name = section.machine else {
            return thisMacTakesAWorkspace
        }

        return remotes.machine(named: name)?.isEnabled == true && catalogTakesAWorkspace(on: .machine(name))
    }

    /// Whether a machine's catalog may be asked for a workspace now.
    func catalogTakesAWorkspace(on machine: CatalogMachine) -> Bool {
        catalogAnswers(on: machine) && mayAskForSessions(on: machine)
    }
}
