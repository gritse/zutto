//
//  WorkspacesState+Sidebar.swift
//  Hangar
//

import Foundation

// What the sidebar shows of the workspaces and the machines, worked out from the state:
// whether it groups the workspaces by machine, the groups, the machines a workspace
// can be made on, what is wrong with the list, and what stands in the way of sessions
// that run in the background.

nonisolated extension WorkspacesState {
    /// The machines a workspace can be made on, in the order the list has them: what
    /// the "+" and the File menu offer.
    var machinesOffered: [RemoteMachine] {
        remotes.offered
    }

    /// Whether the sidebar groups the workspaces by machine. It does once there is a
    /// machine to tell apart from this Mac: one a workspace can be made on, or one a
    /// workspace in sight is on. The second holds also when the list could not be read
    /// at launch, and a workspace came back from the last one. Without either, the
    /// sidebar is a plain list, as it is for whoever lists no machine.
    var isSidebarGrouped: Bool {
        !machinesOffered.isEmpty || shownWorkspaces.contains { $0.machine != nil }
    }

    /// The sidebar's groups, in order: this Mac, then every machine a workspace can be
    /// made on, in the order the list has them and also without a workspace, then the
    /// machines only a workspace knows, each with what is wrong. A machine that is
    /// switched off has no group.
    var sidebarSections: [SidebarSection] {
        let shown = shownWorkspaces
        var sections = [SidebarSection(id: .thisMac, workspaces: shown.filter { $0.machine == nil })]

        for machine in machinesOffered {
            sections.append(SidebarSection(id: .machine(machine.id), workspaces: shown.filter { $0.machine == machine.id }, status: status(of: machine), logInUnavailable: logInUnavailable))
        }

        for workspace in shown {
            guard let name = workspace.machine, !sections.contains(where: { $0.id == .machine(name) }) else {
                continue
            }

            sections.append(SidebarSection(id: .machine(name), workspaces: shown.filter { $0.machine == name }, status: .notListed))
        }

        return sections
    }

    /// How a machine in use stands: a Linux machine is ready, and a Mac as far as its
    /// agent answered.
    func status(of machine: RemoteMachine) -> MachineStatus {
        guard machine.isMac else {
            return .ready
        }

        switch catalog.machines[.mac(machine.id)]?.phase {
        case .ready: return .ready
        case .connecting, nil: return .connecting
        case .unreachable(let trouble): return .agentUnreachable(trouble)

        // A hand-over is over in a moment, and is no news.
        case .reconnecting(.handingOver): return .connecting
        case .reconnecting(let trouble): return .reconnecting(trouble)
        }
    }

    /// Why "Log In…" cannot be used now, or `nil` when it can: in a window that
    /// mirrors this Mac's catalog, the tab to log in from is the catalog's, and a
    /// catalog is asked nothing before its agent answers.
    var logInUnavailable: String? {
        guard let known = catalog.machines[.thisMac], known.phase != .ready else {
            return nil
        }

        return String(localized: "Hangar Agent on this Mac is not reached yet: see the note on This Mac.")
    }

    /// What is wrong with `remotes.json`, for the sidebar to tell, or `nil` when
    /// nothing is.
    var remotesNotice: RemotesNotice? {
        guard remotes.failure != nil || !remotes.problems.isEmpty else {
            return nil
        }

        return RemotesNotice(failure: remotes.failure, ignored: remotes.problems.map(\.message))
    }

    /// What the window says in place of the selected tab's terminal, or `nil` when
    /// the terminal, or what else the workspace shows, is there to see.
    ///
    /// A workspace whose machine is not in the list says so, whatever its tabs are.
    /// On a machine that is, a tab that is still finding its session says which
    /// machine it connects to: over a network that can take a moment, and the
    /// terminal's background alone would say nothing.
    var selectedWorkspaceNote: WorkspaceNote? {
        guard let workspace = selectedWorkspace else {
            return nil
        }

        switch host(of: workspace) {
        case .thisMac:
            return nil

        case .unavailable(let name, _):
            return .waiting(machine: name, .notListed)

        case .machine(let machine):
            let selected = workspace.tabs.first { $0.id == workspace.selectedTab }
            let status = status(of: machine)

            // A tab that waits for its Mac shows its last screen, dimmed, with this:
            // Reconnect when nothing is tried by itself.
            if selected?.relay?.phase.isReconnecting == true {
                if case .agentUnreachable = status {
                    return .notTried(machine: machine.name, status)
                }

                return .reconnecting(machine: machine.name)
            }

            // A Mac whose agent is not reached: a tab that is connected goes on, as
            // its holder runs without the agent.
            if status.isAgentUnreachable, selected?.relay?.phase.isConnected != true {
                return .waiting(machine: machine.name, status)
            }

            return selected?.relay?.phase == .rejoining ? .connecting(machine: machine.name) : nil
        }
    }
}
