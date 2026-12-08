//
//  WorkspacesState+CatalogAttaching.swift
//  Hangar
//

import HangarRelay

// When the tabs of a catalog connect to their sessions: only the tab in front, and
// the tabs whose holders this window had started, so that a window with many tabs
// does not connect to every holder at once, nor take a tab another Hangar shows. Attaching is what a tab that comes back from the last
// launch does (`rejoinSession`): the holder runs its shell from its start. A holder that does not listen yet is attached to
// again a moment later (`tabsReduce`).

nonisolated extension WorkspacesState {
    /// Attaches the tab in front, the selected tab of the selected workspace, when it
    /// is a catalog's and not attached yet. One whose session ended is started again
    /// first (`restart`), and attached once the agent answers that its holder listens;
    /// one whose holder is being started at the window's request waits for that
    /// answer. A tab that lost its session, which the catalog says ended, is put back
    /// to `unattached` for that, a limited number of times in a row. Tabs that are
    /// attached stay attached.
    mutating func attachTabInFrontOfCatalog() -> [WorkspacesEffect] {
        guard let index = selectedIndex, let selected = workspaces[index].selectedTab else {
            return []
        }

        let workspace = workspaces[index]

        guard let machine = catalogMachine(of: workspace), let place = host(of: workspace).place else {
            return []
        }

        // Only a tab that waits is looked at: this runs after every action.
        guard let relay = workspace.tabs[id: selected]?.relay, let session = relay.session, relay.phase == .unattached || relay.phase.loss != nil else {
            return []
        }

        guard var known = catalog.machines[machine], let view = known.view, !known.isStarting(session.name) else {
            return []
        }

        let hasEnded = view.session(session.name)?.state == .ended

        if relay.phase.loss != nil {
            guard hasEnded, known.phase == .ready, relay.attachTries < TabRelay.attachTriesAtMost else {
                return []
            }

            workspaces[index].tabs[id: selected]?.relay?.attachTries += 1
        }

        guard hasEnded else {
            workspaces[index].tabs[id: selected]?.relay?.phase = .rejoining

            return [.tabs(.rejoinSession(selected, session, on: place))]
        }

        // A holder is started only by an agent that answers.
        guard known.phase == .ready else {
            return []
        }

        // The agent brings back what ran in the session, unless the settings say not to.
        let resume: Bool? = config.restoresClaudeSessions ? nil : false
        let request = known.ask { .restart(id: $0, session: session.name, resume: resume) }

        catalog.machines[machine] = known
        workspaces[index].tabs[id: selected]?.relay?.phase = .rejoining

        let letGo: [WorkspacesEffect] = relay.phase.loss != nil ? [.tabs(.letGoOfSession(selected))] : []

        return letGo + [.catalog(.send(machine, request))]
    }

    /// Attaches the tabs of the sessions whose holders were started at the window's
    /// request, now that they listen, and enters the line to log in to a machine in
    /// the one that was asked for it ("Log In…").
    mutating func attachCatalogTabs(started sessions: [String], on machine: CatalogMachine?) -> [WorkspacesEffect] {
        guard let machine, !sessions.isEmpty else {
            return []
        }

        var effects: [WorkspacesEffect] = []

        for (workspace, tab) in catalogTabs(of: sessions, on: machine) {
            guard let place = host(of: workspaces[workspace]).place, let relay = workspaces[workspace].tabs[tab].relay, let session = relay.session else {
                continue
            }

            let attached = workspaces[workspace].tabs[tab]

            // One that was attached meanwhile, as the tab in front, stays as it is.
            if relay.phase == .unattached || relay.phase == .rejoining {
                workspaces[workspace].tabs[tab].relay?.phase = .rejoining
                effects.append(.tabs(.rejoinSession(attached.id, session, on: place)))
            }

            if let logIn = catalog.machines[machine]?.logIns.removeValue(forKey: session.name) {
                effects.append(.remotes(.logIn(logIn, inTab: attached.id)))
            }
        }

        forgetLogIns(of: sessions, on: machine)

        return effects
    }

    /// Says in the tabs of the sessions whose holders could not be started that no
    /// session is there: the snapshot that follows takes away one the agent does not
    /// have.
    mutating func loseCatalogTabs(refused sessions: [String], on machine: CatalogMachine?) {
        guard let machine, !sessions.isEmpty else {
            return
        }

        forgetLogIns(of: sessions, on: machine)

        for (workspace, tab) in catalogTabs(of: sessions, on: machine) {
            guard let phase = workspaces[workspace].tabs[tab].relay?.phase, phase == .unattached || phase == .rejoining else {
                continue
            }

            workspaces[workspace].tabs[tab].relay?.phase = .lost(.unreachable)

            // Not started again by itself: the agent said no.
            workspaces[workspace].tabs[tab].relay?.attachTries = TabRelay.attachTriesAtMost
        }
    }

    /// Forgets the lines to log in that were waiting for these sessions: their
    /// holders were started, or refused.
    private mutating func forgetLogIns(of sessions: [String], on machine: CatalogMachine) {
        for session in sessions {
            catalog.machines[machine]?.logIns[session] = nil
        }
    }

    /// Where the tabs of these sessions are, among the workspaces of a machine's
    /// catalog: another Mac's catalog may have sessions of the same ids.
    private func catalogTabs(of sessions: [String], on machine: CatalogMachine) -> [(workspace: Int, tab: Int)] {
        var places: [(workspace: Int, tab: Int)] = []

        for workspace in workspaces.indices where catalogMachine(of: workspaces[workspace]) == machine {
            for tab in workspaces[workspace].tabs.indices {
                if let session = workspaces[workspace].tabs[tab].relay?.session?.name, sessions.contains(session) {
                    places.append((workspace, tab))
                }
            }
        }

        return places
    }
}
