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
        var sections = [section(.thisMac, among: shown)]

        for machine in machinesOffered {
            var section = header(of: machine)

            section.items = sidebarItems(of: section.id, among: shown.filter { $0.machine == machine.id })
            section.takesNewFolders = takesNewFolders(in: section.id)
            sections.append(section)
        }

        return sections
    }

    /// A machine's group without what is in it: how the machine stands, and what is wrong
    /// with it. The settings window's Machines pane says the same.
    func header(of machine: RemoteMachine) -> SidebarSection {
        var section = SidebarSection(id: .machine(machine.id))

        section.status = status(of: machine)
        section.logInUnavailable = logInUnavailable
        section.endsAtLogout = catalog.machines[.machine(machine.id)]?.greeting.endsAtLogout ?? false

        return section
    }

    /// A group with its workspaces among those shown, in its folders or in none.
    private func section(_ id: SidebarSection.ID, among shown: [Workspace]) -> SidebarSection {
        SidebarSection(
            id: id,
            items: sidebarItems(of: id, among: shown.filter { $0.machine == id.machine }),
            takesNewFolders: takesNewFolders(in: id)
        )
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

    /// Why "Log In…" cannot be used now, or `nil` when it can: the tab to log in from
    /// would open unseen in a window that is in the Dock, and in one that mirrors this
    /// Mac's catalog it is the catalog's, which is asked nothing before its agent answers.
    var logInUnavailable: String? {
        guard !isWindowMinimized else {
            return String(localized: "Zutto’s window is in the Dock: open it to log in.")
        }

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

    /// What the window says in place of a pane's terminal, or over its last screen,
    /// for a tab on another machine: that it waits for its machine, with Reconnect
    /// when nothing is tried by itself; that the machine's agent is not reached, while
    /// the tab is not connected (a connected one goes on, as its holder runs without
    /// the agent); or which machine it connects to, while it finds its session again,
    /// over a network that can take a moment, where the terminal's background alone
    /// would say nothing. `nil` for a tab on this Mac, and for one that shows its
    /// terminal.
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
