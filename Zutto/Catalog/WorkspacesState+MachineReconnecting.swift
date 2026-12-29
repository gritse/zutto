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
// ids they kept. The tabs of a machine that is suspected not to be reached, as nothing
// comes from it (`CatalogAction.suspected`), wait as well, and go on as they were when it
// was there all along.

nonisolated extension WorkspacesState {
    /// The machine is not reached any more: its tabs that are attached wait to attach
    /// again, dimmed and taking no typing. Their connections, which ride the same,
    /// may not have noticed yet. A tab the person detached stays detached.
    mutating func waitForMachine(_ machine: CatalogMachine) -> [WorkspacesEffect] {
        tellTabs(on: machine) { $0.machineWentAway() }
    }

    /// Nothing comes from the machine: its tabs that are attached wait, dimmed too, and
    /// keep their connections until it is known whether it is there.
    mutating func waitForSuspectedMachine(_ machine: CatalogMachine) -> [WorkspacesEffect] {
        tellTabs(on: machine) { $0.machineIsSuspected() }
    }

    private mutating func tellTabs(
        on machine: CatalogMachine,
        _ happened: (inout SessionAttachment) -> [SessionAttachmentEffect]
    ) -> [WorkspacesEffect] {
        var effects: [WorkspacesEffect] = []

        for (workspace, tab) in machineTabs(on: machine) {
            effects += workspaces[workspace].tellAttachment(ofTabAt: tab, on: nil, happened).map(WorkspacesEffect.tabs)
        }

        return effects
    }

    /// Attaches the tabs of a machine that wait for it again, once it is reached: each
    /// lets go of what it had and attaches anew, under its kept id, by the socket the
    /// catalog has, its tries counted anew. One whose session the catalog says ended
    /// waits to be shown, and is started again then, as any such tab is
    /// (`attachShownTabsOfCatalog`).
    mutating func attachReconnectingTabs(on machine: CatalogMachine) -> [WorkspacesEffect] {
        tellReconnectingTabs(on: machine) { $0.machineIsBack(sessionRuns: $1) }
    }

    /// The machine was there all along, over the connection from before: its tabs that
    /// waited for it go on with the connections and the screens they have, and take
    /// typing again. One whose own connection ended meanwhile attaches anew.
    mutating func goOnWithTabs(on machine: CatalogMachine) -> [WorkspacesEffect] {
        tellReconnectingTabs(on: machine) { $0.machineWasThere(sessionRuns: $1) }
    }

    /// Tells the tabs of a machine that is reached something of it, each with whether its
    /// session runs.
    private mutating func tellReconnectingTabs(
        on machine: CatalogMachine,
        _ happened: (inout SessionAttachment, _ sessionRuns: Bool) -> [SessionAttachmentEffect]
    ) -> [WorkspacesEffect] {
        guard let known = catalog.machines[machine], known.isMachineReached, let view = known.view else {
            return []
        }

        var effects: [WorkspacesEffect] = []

        for (workspace, tab) in machineTabs(on: machine) {
            let place = host(of: workspaces[workspace])?.place
            let runs = place != nil && sessionRuns(ofTabAt: tab, inWorkspaceAt: workspace, in: view)

            effects += workspaces[workspace].tellAttachment(ofTabAt: tab, on: place) { happened(&$0, runs) }.map(WorkspacesEffect.tabs)
        }

        return effects
    }

    /// Attaches a catalog's tab again whose wait is over (`reattachDue`): one that
    /// waits for its machine as the machine's tabs do once it is reached, its tries
    /// counted on, and one whose holder did not listen yet by connecting again. One
    /// that does not try any more, as it was given up or another Zutto took it
    /// meanwhile, is left as it is.
    mutating func attachTabWhoseWaitIsOver(_ id: WorkspaceTab.ID) -> [WorkspacesEffect] {
        guard let workspace = workspaces.firstIndex(id: id.workspace), let tab = workspaces[workspace].tabs.firstIndex(id: id) else {
            return []
        }

        guard let machine = catalogMachine(of: workspaces[workspace]) else {
            return []
        }

        let known = catalog.machines[machine]
        let place = host(of: workspaces[workspace])?.place

        // This Mac's tabs never wait for it.
        let isReached = machine != .thisMac && known?.isMachineReached == true && known?.view != nil
        let runs = place != nil && known?.view.map { sessionRuns(ofTabAt: tab, inWorkspaceAt: workspace, in: $0) } == true

        return workspaces[workspace].tellAttachment(ofTabAt: tab, on: place) {
            $0.attachDue(machineIsReached: isReached, sessionRuns: runs)
        }.map(WorkspacesEffect.tabs)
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
            guard let session = workspaces[workspace].tabs[tab].relay?.session?.name, sessions.contains(session) else {
                continue
            }

            effects += workspaces[workspace].tellAttachment(ofTabAt: tab, on: nil) { $0.shownElsewhere() }.map(WorkspacesEffect.tabs)
        }

        return effects
    }

    /// Whether a tab's session runs, as a catalog shows it.
    private func sessionRuns(ofTabAt tab: Int, inWorkspaceAt workspace: Int, in view: Catalog) -> Bool {
        guard let session = workspaces[workspace].tabs[tab].relay?.session else {
            return false
        }

        return view.session(session.name)?.state == .running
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
