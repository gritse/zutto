//
//  WorkspacesState+MacReconnecting.swift
//  Hangar
//

import HangarRelay

// A Mac's tabs while their Mac is not reached, and when it is again. Whether the Mac
// is reached is its own, kept apart from whether its agent is: an agent that is not
// running, or hands over, is on a Mac whose holders still answer, and its tabs go on.
// A Mac that is not reached (`CatalogTrouble.saysTheMacIsNotReached`) has its tabs
// wait, their last screens dimmed (`TabRelayPhase.reconnecting`), and once its agent
// answers again they attach again, painted anew, under the ids they kept.

nonisolated extension WorkspacesState {
    /// The Mac is not reached any more: its tabs that have a view wait to attach
    /// again, dimmed and taking no typing, and those without one wait to be shown
    /// again. Their connections, which ride the same, may not have noticed yet.
    mutating func waitForMac(_ machine: CatalogMachine) -> [WorkspacesEffect] {
        var effects: [WorkspacesEffect] = []

        for (workspace, tab) in macTabs(on: machine) {
            let id = workspaces[workspace].tabs[tab].id

            switch workspaces[workspace].tabs[tab].relay?.phase {
            case .attached:
                workspaces[workspace].tabs[tab].relay?.phase = .reconnecting
                effects.append(.tabs(.refuseTyping(id)))

            case .detached:
                workspaces[workspace].tabs[tab].relay?.phase = .unattached
                effects.append(.tabs(.letGoOfSession(id)))

            default:
                break
            }
        }

        return effects
    }

    /// Attaches the tabs of a Mac that wait for it again, once its agent answers: each
    /// lets go of what it had and attaches anew, under its kept id. One whose session
    /// the catalog says ended waits to be shown, and is started again then, as any
    /// such tab is (`attachTabInFrontOfCatalog`).
    ///
    /// - Parameter only: The one tab to attach, when its wait is over
    ///   (`reattachDue`), or `nil` for all of them.
    mutating func attachReconnectingTabs(on machine: CatalogMachine, only: WorkspaceTab.ID? = nil) -> [WorkspacesEffect] {
        guard let known = catalog.machines[machine], known.phase == .ready, let view = known.view else {
            return []
        }

        var effects: [WorkspacesEffect] = []

        for (workspace, tab) in macTabs(on: machine) {
            let id = workspaces[workspace].tabs[tab].id

            guard only == nil || only == id, let relay = workspaces[workspace].tabs[tab].relay, relay.phase == .reconnecting else {
                continue
            }

            guard let session = relay.session, let place = host(of: workspaces[workspace]).place, view.session(session.name)?.state == .running else {
                workspaces[workspace].tabs[tab].relay?.phase = .unattached
                effects.append(.tabs(.letGoOfSession(id)))

                continue
            }

            workspaces[workspace].tabs[tab].relay?.phase = .rejoining
            effects += [.tabs(.letGoOfSession(id)), .tabs(.rejoinSession(id, session, on: place))]
        }

        return effects
    }

    /// The machine of the catalog a tab is in, when the tab waits for its Mac.
    func reconnectingMac(of tab: WorkspaceTab.ID) -> CatalogMachine? {
        guard let workspace = workspaces[id: tab.workspace], workspace.tabs[id: tab]?.relay?.phase == .reconnecting else {
            return nil
        }

        return catalogMachine(of: workspace)
    }

    /// Where a Mac's tabs are, among the workspaces of its catalog.
    private func macTabs(on machine: CatalogMachine) -> [(workspace: Int, tab: Int)] {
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
