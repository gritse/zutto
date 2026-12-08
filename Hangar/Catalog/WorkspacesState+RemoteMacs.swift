//
//  WorkspacesState+RemoteMacs.swift
//  Hangar
//

import HangarRelay

// A Mac in the list (`"kind": "mac"`): its workspaces are its agent's catalog, shown
// for as long as the machine is listed and in use, and its workspaces of before are
// set aside.

nonisolated extension WorkspacesState {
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
            selection = inSight.remove(id: workspace.id, selection: selection)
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
            selection = inSight.remove(id: workspace.id, selection: selection)
        }

        setAside += own.map { $0.saved(withDirectories: config.restoresTabDirectories, withClaudeSessions: config.restoresClaudeSessions) }
        workspaces.removeAll { $0.machine == machine && $0.catalog == nil }

        if let selected = selection, workspaces[id: selected] == nil {
            selection = shownWorkspaces.first?.id
        }
    }
}

nonisolated extension WorkspacesState {
    /// The socket of a Mac's session, as its agent told it, or `nil` when the agent
    /// did not tell the session yet: a change on its way has no socket.
    func catalogSocket(of session: SessionID, on machine: RemoteMachine) -> String? {
        let socket = catalog.machines[.mac(machine.id)]?.mirror?.session(session.name)?.socket

        return socket?.isEmpty == false ? socket : nil
    }
}
