//
//  WorkspacesState+MachineAttaching.swift
//  Zutto
//

import ZuttoRelay

// How a tab of a machine in the list attaches: by the socket its agent told, through
// the machine's shared connection, which takes only so many sessions at once
// (`MaxSessions` in the machine's `sshd_config`, 10 unless raised). The window keeps no
// more of a machine's tabs attached than that leaves room for beside its agent's
// connection: the one shown longest ago lets go, its holder runs on, and it attaches
// again, painted anew, when it is shown again.

nonisolated extension WorkspacesState {
    /// How many tabs of one machine are attached at most.
    static let machineTabsAttachedAtMost = 8

    /// The effects with each `rejoinSession` of a machine's tab made an
    /// `attachSession` by its socket, followed by what lets go of the tab of that
    /// machine shown longest ago when one too many is attached.
    mutating func attachingOnMachines(_ effects: [WorkspacesEffect]) -> [WorkspacesEffect] {
        var result: [WorkspacesEffect] = []

        for effect in effects {
            guard case .tabs(.rejoinSession(let tab, let session, .machine(let machine))) = effect else {
                result.append(effect)

                continue
            }

            result.append(.tabs(.attachSession(tab, socket: catalogSocket(of: session, on: machine), on: machine)))
            result += keepFewAttached(on: machine.id, newest: session.name)
        }

        return result
    }

    /// The socket of a machine's session, as its agent told it, or `nil` when the agent
    /// did not tell the session yet: a change on its way has no socket.
    func catalogSocket(of session: SessionID, on machine: RemoteMachine) -> String? {
        let socket = catalog.machines[.machine(machine.id)]?.mirror?.session(session.name)?.socket

        return socket?.isEmpty == false ? socket : nil
    }

    /// Puts a session last among the attached ones of its machine, and lets go of the
    /// first ones while there are too many, but never of a pane on screen: a split
    /// has no more panes than may be attached, so one that is not shown is there to
    /// let go of, or nothing need be.
    private mutating func keepFewAttached(on name: RemoteMachine.ID, newest: String) -> [WorkspacesEffect] {
        let machine = CatalogMachine.machine(name)
        let attached = attachedTabs(on: machine)
        let shown = Set(shownTabs)
        var order = (catalog.machines[machine]?.attachOrder ?? []).filter { $0 != newest && attached[$0] != nil }
        var effects: [WorkspacesEffect] = []

        order.append(newest)

        while order.count > Self.machineTabsAttachedAtMost {
            guard let place = order.firstIndex(where: { attached[$0].map { !shown.contains($0) } ?? true }) else {
                break
            }

            let oldest = order.remove(at: place)

            guard let tab = attached[oldest], let workspace = workspaces.firstIndex(id: tab.workspace), let index = workspaces[workspace].tabs.firstIndex(id: tab) else {
                continue
            }

            effects += workspaces[workspace].tellAttachment(ofTabAt: index, on: nil) { $0.putAway() }.map(WorkspacesEffect.tabs)
        }

        catalog.machines[machine]?.attachOrder = order

        return effects
    }

    /// The tabs of a machine's catalog that are attached or attaching, by session.
    private func attachedTabs(on machine: CatalogMachine) -> [String: WorkspaceTab.ID] {
        var tabs: [String: WorkspaceTab.ID] = [:]

        for workspace in workspaces where catalogMachine(of: workspace) == machine {
            for tab in workspace.tabs {
                if let relay = tab.relay, let session = relay.session, relay.phase.isConnected || relay.phase == .rejoining {
                    tabs[session.name] = tab.id
                }
            }
        }

        return tabs
    }
}
