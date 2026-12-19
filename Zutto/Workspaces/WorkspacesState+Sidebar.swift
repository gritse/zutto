//
//  WorkspacesState+Sidebar.swift
//  Zutto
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
    /// machine to tell apart from this Mac, one a workspace can be made on. Without
    /// one, the sidebar is a plain list, as it is for whoever lists no machine.
    var isSidebarGrouped: Bool {
        !machinesOffered.isEmpty
    }

    /// The sidebar's groups, in order: this Mac, then every machine a workspace can be
    /// made on, in the order the list has them and also without a workspace, each with
    /// what is wrong. A machine that is switched off has no group.
    var sidebarSections: [SidebarSection] {
        let shown = shownWorkspaces
        var sections = [SidebarSection(id: .thisMac, workspaces: shown.filter { $0.machine == nil })]

        for machine in machinesOffered {
            sections.append(SidebarSection(
                id: .machine(machine.id),
                workspaces: shown.filter { $0.machine == machine.id },
                status: status(of: machine),
                logInUnavailable: logInUnavailable,
                endsAtLogout: catalog.machines[.machine(machine.id)]?.endsAtLogout ?? false
            ))
        }

        return sections
    }

    /// How a machine in use stands: as far as its agent answered.
    func status(of machine: RemoteMachine) -> MachineStatus {
        switch catalog.machines[.machine(machine.id)]?.phase {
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

        return String(localized: "Zutto Agent on this Mac is not reached yet: see the note on This Mac.")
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
    /// On a machine, a tab that is still finding its session says which machine it
    /// connects to: over a network that can take a moment, and the terminal's
    /// background alone would say nothing.
    var selectedWorkspaceNote: WorkspaceNote? {
        selectedWorkspace?.selectedTab.flatMap(workspaceNote(for:))
    }

    /// What the window says in place of a pane's terminal, or over it, as for the
    /// selected tab (`selectedWorkspaceNote`).
    func workspaceNote(for tab: WorkspaceTab.ID) -> WorkspaceNote? {
        guard let workspace = workspaces[id: tab.workspace], case .machine(let machine)? = host(of: workspace) else {
            return nil
        }

        let selected = workspace.tabs[id: tab]
        let status = status(of: machine)

        // A tab that waits for its machine shows its last screen, dimmed, with this:
        // Reconnect when nothing is tried by itself.
        if selected?.relay?.phase.isReconnecting == true {
            if case .agentUnreachable = status {
                return .notTried(machine: machine.name, status)
            }

            return .reconnecting(machine: machine.name)
        }

        // A machine whose agent is not reached: a tab that is connected goes on, as
        // its holder runs without the agent.
        if status.isAgentUnreachable, selected?.relay?.phase.isConnected != true {
            return .waiting(machine: machine.name, status)
        }

        return selected?.relay?.phase == .rejoining ? .connecting(machine: machine.name) : nil
    }
}
