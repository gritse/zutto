//
//  WorkspacesState+ListedMachines.swift
//  Zutto
//

import ZuttoRelay

// A machine in the list: its workspaces are its agent's catalog, shown for as long
// as the machine is listed and in use.

nonisolated extension WorkspacesState {
    /// A machine that went from the list as it was: its catalog is no longer shown
    /// (`endCatalog`).
    mutating func machineGone(_ machine: RemoteMachine) -> [WorkspacesEffect] {
        endCatalog(of: .machine(machine.id))
    }

    /// A machine that came into the list as it is: its agent is connected to.
    mutating func machineBack(_ machine: RemoteMachine) -> [WorkspacesEffect] {
        beginCatalog(of: .machine(machine.id), in: &catalog).map(WorkspacesEffect.catalog)
    }

    /// Stops showing a machine's catalog: the machine was switched off, taken out of
    /// the list, or is reached elsewhere or as another kind now. How the window
    /// showed it is kept, as the layout keeps it, for when it is back; its tabs let go
    /// of their sessions, which run on there; the window selects a neighbour of a
    /// workspace that went; and the connection to its agent ends.
    mutating func endCatalog(of machine: CatalogMachine) -> [WorkspacesEffect] {
        guard catalog.machines[machine] != nil else {
            return []
        }

        let view = savedView(of: machine)

        if !view.isEmpty {
            savedCatalogViews.removeAll { $0.machine == view.machine }
            savedCatalogViews.append(view)
        }

        let gone = workspaces.filter { catalogMachine(of: $0) == machine }
        var inSight = shownWorkspaces
        var effects: [WorkspacesEffect] = gone.flatMap(\.tabs).map { .tabs(.letGoOfSession($0.id)) }

        for workspace in gone {
            selection = inSight.remove(id: workspace.id, selection: selection, recent: recentWorkspaces.ids)
        }

        let ids = Set(gone.map(\.id))

        workspaces.removeAll { ids.contains($0.id) }
        forgetFolders(of: machine)
        catalog.machines[machine] = nil
        logIns[machine] = nil

        // One that went out of sight with its machine had no neighbour in sight.
        if let selected = selection, workspaces[id: selected] == nil {
            selection = recentWorkspaceInSight
        }
        effects.append(.catalog(.disconnect(machine)))

        return effects
    }
}
