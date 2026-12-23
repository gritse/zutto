//
//  WorkspacesState+CatalogAttaching.swift
//  Zutto
//

import ZuttoRelay

// When the tabs of a catalog connect to their sessions: only the tab in front, and
// the tabs whose holders this window had started, so that a window with many tabs
// does not connect to every holder at once, nor take a tab another Zutto shows. Attaching is what a tab that comes back from the last
// launch does (`rejoinSession`): the holder runs its shell from its start. A holder that does not listen yet is attached to
// again a moment later (`tabsReduce`).

nonisolated extension WorkspacesState {
    /// Attaches every pane on screen, the selected tab of the selected workspace and
    /// the other panes of its split, when it is a catalog's, not attached yet, and its
    /// session runs: the focused pane first. One whose session ended is not started
    /// again by the window: its agent starts again the sessions lost while it did not
    /// run, and the person the others (`restartCatalogTab`); meanwhile the tab says why
    /// it ended (`endedTab`). One whose holder is being started at the window's request
    /// waits for that answer, and one that lost its session waits for the person. Tabs
    /// that are attached stay attached.
    mutating func attachShownTabsOfCatalog() -> [WorkspacesEffect] {
        guard let index = selectedIndex else {
            return []
        }

        return shownTabsFocusedFirst.flatMap { attachShownTab($0, ofWorkspaceAt: index) }
    }

    /// Attaches one pane on screen, when it waits.
    private mutating func attachShownTab(_ selected: WorkspaceTab.ID, ofWorkspaceAt index: Int) -> [WorkspacesEffect] {
        let workspace = workspaces[index]

        guard let machine = catalogMachine(of: workspace), let place = host(of: workspace)?.place else {
            return []
        }

        // Only a tab that waits is looked at: this runs after every action.
        guard let relay = workspace.tabs[id: selected]?.relay, let session = relay.session, relay.phase == .unattached else {
            return []
        }

        guard let known = catalog.machines[machine], let view = known.view, !known.isStarting(session.name), view.session(session.name)?.state == .running else {
            return []
        }

        workspaces[index].tabs[id: selected]?.relay?.phase = .rejoining

        // The person's Take Back says so before its connection; any other keeps
        // another Zutto's window.
        guard relay.takesBack else {
            return [.tabs(.rejoinSession(selected, session, on: place))]
        }

        workspaces[index].tabs[id: selected]?.relay?.takesBack = false

        return [.tabs(.takeBack(selected)), .tabs(.rejoinSession(selected, session, on: place))]
    }

    /// The sessions of a machine's catalog that have tabs here and ended, as the
    /// window shows the catalog.
    func endedCatalogSessions(on machine: CatalogMachine) -> [String] {
        guard let view = catalog.machines[machine]?.view else {
            return []
        }

        return catalogTabs(on: machine).keys.filter { view.session($0)?.state == .ended }.sorted()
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
            guard let place = host(of: workspaces[workspace])?.place, let relay = workspaces[workspace].tabs[tab].relay, let session = relay.session else {
                continue
            }

            let attached = workspaces[workspace].tabs[tab]

            // One that was attached meanwhile, as the tab in front, stays as it is.
            if relay.phase == .unattached || relay.phase == .rejoining {
                workspaces[workspace].tabs[tab].relay?.phase = .rejoining
                effects.append(.tabs(.rejoinSession(attached.id, session, on: place)))
            }

            if let logIn = takeLogIn(of: session.name, on: machine) {
                effects.append(.remotes(.logIn(logIn, inTab: attached.id)))
            }

            if let line = catalog.machines[machine]?.lines.removeValue(forKey: session.name) {
                effects.append(.tabs(.enterCommand(attached.id, line)))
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
            _ = takeLogIn(of: session, on: machine)
            catalog.machines[machine]?.lines[session] = nil
        }
    }

    /// Takes the machine to log in to from a session's tab out of what waits, if the
    /// window asked for one.
    private mutating func takeLogIn(of session: String, on machine: CatalogMachine) -> RemoteMachine? {
        guard let logIn = logIns[machine]?.removeValue(forKey: session) else {
            return nil
        }

        if logIns[machine]?.isEmpty == true {
            logIns[machine] = nil
        }

        return logIn
    }

    /// Where the tabs of these sessions are, among the workspaces of a machine's
    /// catalog: another machine's catalog may have sessions of the same ids.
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
