//
//  WorkspacesState+MachineReconnecting.swift
//  Zutto
//

import ZuttoRelay

// A machine's tabs while it is not reached, and when it is again. Whether the machine
// is reached is its own, kept apart from whether its agent is: an agent that is not
// running, or hands over, is on a machine whose holders still answer, and its tabs go on.
// A machine that is not reached (`CatalogTrouble.saysTheMachineIsNotReached`) has its tabs
// wait, their last screens dimmed (`TabRelayPhase.reconnecting`), and once it is
// reached again, its agent answering or saying why not (`MachineCatalog.isMachineReached`),
// they attach again from what the window has of its catalog, painted anew, under the
// ids they kept.

nonisolated extension WorkspacesState {
    /// The machine is not reached any more: its tabs that are attached wait to attach
    /// again, dimmed and taking no typing. Their connections, which ride the same,
    /// may not have noticed yet. A tab the person detached stays detached.
    mutating func waitForMachine(_ machine: CatalogMachine) -> [WorkspacesEffect] {
        var effects: [WorkspacesEffect] = []

        for (workspace, tab) in machineTabs(on: machine) where workspaces[workspace].tabs[tab].relay?.phase == .attached {
            workspaces[workspace].tabs[tab].relay?.phase = .reconnecting(hasView: true)
            effects.append(.tabs(.refuseTyping(workspaces[workspace].tabs[tab].id)))
        }

        return effects
    }

    /// Attaches the tabs of a machine that wait for it again, once it is reached: each
    /// lets go of what it had and attaches anew, under its kept id, by the socket the
    /// catalog has. One whose session the catalog says ended waits to be shown, and is
    /// started again then, as any such tab is (`attachTabInFrontOfCatalog`).
    ///
    /// - Parameter only: The one tab to attach, when its wait is over
    ///   (`reattachDue`), or `nil` for all of them, the machine reached again, each with
    ///   its tries counted anew.
    mutating func attachReconnectingTabs(on machine: CatalogMachine, only: WorkspaceTab.ID? = nil) -> [WorkspacesEffect] {
        guard let known = catalog.machines[machine], known.isMachineReached, let view = known.view else {
            return []
        }

        var effects: [WorkspacesEffect] = []

        for (workspace, tab) in machineTabs(on: machine) {
            let id = workspaces[workspace].tabs[tab].id

            guard only == nil || only == id, let relay = workspaces[workspace].tabs[tab].relay, relay.phase.isReconnecting else {
                continue
            }

            if only == nil {
                workspaces[workspace].tabs[tab].relay?.attachTries = 0
            }

            guard let session = relay.session, let place = host(of: workspaces[workspace])?.place, view.session(session.name)?.state == .running else {
                workspaces[workspace].tabs[tab].relay?.phase = .unattached
                effects.append(.tabs(.letGoOfSession(id)))

                continue
            }

            workspaces[workspace].tabs[tab].relay?.phase = .rejoining
            effects += [.tabs(.letGoOfSession(id)), .tabs(.rejoinSession(id, session, on: place))]
        }

        return effects
    }

    /// Leaves the sessions another Zutto's window shows now to it: a tab of them that
    /// waits for its machine does not attach again by itself, which would take the session
    /// back (decision 4), but says that another Zutto shows it, with Take Back
    /// (`lost(.replaced)`). Only a tab that waits: one that is not attached attaches
    /// when it is shown, as always.
    mutating func yieldTabsShownElsewhere(_ sessions: [String], on machine: CatalogMachine?) -> [WorkspacesEffect] {
        guard let machine, !sessions.isEmpty else {
            return []
        }

        var effects: [WorkspacesEffect] = []

        for (workspace, tab) in machineTabs(on: machine) {
            guard let relay = workspaces[workspace].tabs[tab].relay, relay.phase.isReconnecting, let session = relay.session?.name, sessions.contains(session) else {
                continue
            }

            workspaces[workspace].tabs[tab].relay?.phase = .lost(.replaced)
            effects.append(.tabs(.letGoOfSession(workspaces[workspace].tabs[tab].id)))
        }

        return effects
    }

    /// The machine of the catalog a tab is in, when the tab waits for its machine.
    func reconnectingMachine(of tab: WorkspaceTab.ID) -> CatalogMachine? {
        guard let workspace = workspaces[id: tab.workspace], workspace.tabs[id: tab]?.relay?.phase.isReconnecting == true else {
            return nil
        }

        return catalogMachine(of: workspace)
    }

    /// Where a machine's tabs are, among the workspaces of its catalog.
    private func machineTabs(on machine: CatalogMachine) -> [(workspace: Int, tab: Int)] {
        guard machine != .thisMac else {
            return []
        }

        var places: [(workspace: Int, tab: Int)] = []

        for workspace in workspaces.indices where catalogMachine(of: workspaces[workspace]) == machine {
            for tab in workspaces[workspace].tabs.indices {
                places.append((workspace, tab))
            }
        }

        return places
    }
}
