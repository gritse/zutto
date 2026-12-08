//
//  WorkspacesState+RemoteMacs.swift
//  Hangar
//

import HangarRelay

// A Mac in the list (`"kind": "mac"`): its workspaces are its agent's catalog, shown
// for as long as the machine is listed and in use, and its workspaces of before are
// set aside.

nonisolated extension WorkspacesState {
    /// A machine that went from the list as it was: a Mac's catalog is no longer
    /// shown (`endCatalog`).
    mutating func macGone(_ machine: RemoteMachine) -> [WorkspacesEffect] {
        machine.isMac ? endCatalog(of: .mac(machine.id)) : []
    }

    /// A Mac that came into the list as it is: what the window kept of it from
    /// before it was a Mac is set aside, and its agent is connected to.
    mutating func macBack(_ machine: RemoteMachine) -> [WorkspacesEffect] {
        setAsideWorkspaces(of: machine.id)

        return beginCatalog(of: .mac(machine.id), in: &catalog).map(WorkspacesEffect.catalog)
    }

    /// Brings back the workspaces set aside of a machine while it was a Mac, as they
    /// were kept, now that it is listed as a Linux machine: their tabs find their
    /// sessions as a launch's do.
    mutating func bringBackSetAside(of machine: RemoteMachine.ID) {
        let back = setAside.filter { $0.machine == machine }

        guard !back.isEmpty else {
            return
        }

        setAside.removeAll { $0.machine == machine }
        workspaces += back.map { saved in
            Workspace(saved: saved, withDirectories: config.restoresTabDirectories, withClaudeSessions: config.restoresClaudeSessions)
        }
        createdCount = max(createdCount, back.map(\.id).max() ?? 0)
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
        catalog.machines[machine] = nil

        // One that went out of sight with its machine had no neighbour in sight.
        if let selected = selection, workspaces[id: selected] == nil {
            selection = shownWorkspaces.first?.id
        }
        effects.append(.catalog(.disconnect(machine)))

        return effects
    }

    /// Sets the workspaces the window keeps of a machine aside, as they are, now that
    /// it is a Mac whose catalog the window shows: they are kept in the layout, and
    /// come back once it is listed as a Linux machine again. Their tabs let go of
    /// their sessions already, as the machine they were of is gone.
    mutating func setAsideWorkspaces(of machine: RemoteMachine.ID) {
        let own = workspaces.filter { $0.machine == machine && $0.catalog == nil }

        guard !own.isEmpty else {
            return
        }

        var inSight = shownWorkspaces

        for workspace in own {
            selection = inSight.remove(id: workspace.id, selection: selection, recent: recentWorkspaces.ids)
        }

        setAside += own.map { $0.saved(withDirectories: config.restoresTabDirectories, withClaudeSessions: config.restoresClaudeSessions) }
        workspaces.removeAll { $0.machine == machine && $0.catalog == nil }

        if let selected = selection, workspaces[id: selected] == nil {
            selection = shownWorkspaces.first?.id
        }
    }
}
