//
//  WorkspacesState+CatalogAttaching.swift
//  Hangar
//

import HangarRelay

// When the tabs of a catalog connect to their sessions: only when they are shown, so
// that a window with many tabs does not connect to every holder at once. A tab is
// shown when it is the selected tab of its workspace: the one the window shows when
// the workspace is selected. Attaching is what a tab that comes back from the last
// launch does, with the shell started should the holder have none yet
// (`attachSession`), and a holder that does not listen yet is attached to
// again a moment later (`tabsReduce`).

nonisolated extension WorkspacesState {
    /// Attaches every catalog tab that is shown and not attached yet. One whose
    /// session ended is started again first (`restart`), and attached once the agent
    /// answers that its holder listens; one whose holder is being started at the
    /// window's request waits for that answer.
    mutating func attachShownCatalogTabs() -> [WorkspacesEffect] {
        var effects: [WorkspacesEffect] = []

        for index in workspaces.indices {
            let workspace = workspaces[index]

            guard let machine = catalogMachine(of: workspace), let place = host(of: workspace).place else {
                continue
            }

            guard var known = catalog.machines[machine], let view = known.view, let selected = workspace.selectedTab else {
                continue
            }

            guard let relay = workspace.tabs[id: selected]?.relay, relay.phase == .unattached, let session = relay.session else {
                continue
            }

            guard !known.isStarting(session.name) else {
                continue
            }

            if view.session(session.name)?.state == .ended {
                // A holder is started only by an agent that answers.
                guard known.phase == .ready else {
                    continue
                }

                let request = known.ask { .restart(id: $0, session: session.name) }

                catalog.machines[machine] = known
                effects.append(.catalog(.send(machine, request)))
            } else {
                effects.append(.tabs(.attachSession(selected, session, directory: workspace.tabs[id: selected]?.directory, on: place)))
            }

            workspaces[index].tabs[id: selected]?.relay?.phase = .rejoining
        }

        return effects
    }

    /// Attaches the tabs of the sessions whose holders were started at the window's
    /// request, now that they listen.
    mutating func attachCatalogTabs(started sessions: [String]) -> [WorkspacesEffect] {
        var effects: [WorkspacesEffect] = []

        for (workspace, tab) in catalogTabs(of: sessions) {
            guard let place = host(of: workspaces[workspace]).place, let relay = workspaces[workspace].tabs[tab].relay, let session = relay.session else {
                continue
            }

            guard relay.phase == .unattached || relay.phase == .rejoining else {
                continue
            }

            let attached = workspaces[workspace].tabs[tab]

            workspaces[workspace].tabs[tab].relay?.phase = .rejoining
            effects.append(.tabs(.attachSession(attached.id, session, directory: attached.directory, on: place)))
        }

        return effects
    }

    /// Says in the tabs of the sessions whose holders could not be started that no
    /// session is there: the snapshot that follows takes away one the agent does not
    /// have.
    mutating func loseCatalogTabs(refused sessions: [String]) {
        for (workspace, tab) in catalogTabs(of: sessions) {
            guard let phase = workspaces[workspace].tabs[tab].relay?.phase, phase == .unattached || phase == .rejoining else {
                continue
            }

            workspaces[workspace].tabs[tab].relay?.phase = .lost(.unreachable)
        }
    }

    /// Where the tabs of these sessions are, among the catalogs' workspaces.
    private func catalogTabs(of sessions: [String]) -> [(workspace: Int, tab: Int)] {
        var places: [(workspace: Int, tab: Int)] = []

        for workspace in workspaces.indices where catalogMachine(of: workspaces[workspace]) != nil {
            for tab in workspaces[workspace].tabs.indices {
                if let session = workspaces[workspace].tabs[tab].relay?.session?.name, sessions.contains(session) {
                    places.append((workspace, tab))
                }
            }
        }

        return places
    }
}
