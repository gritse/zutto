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
            sections.append(SidebarSection(id: .machine(machine.id), workspaces: shown.filter { $0.machine == machine.id }))
        }

        for workspace in shown {
            guard let name = workspace.machine, !sections.contains(where: { $0.id == .machine(name) }) else {
                continue
            }

            sections.append(SidebarSection(id: .machine(name), workspaces: shown.filter { $0.machine == name }, status: .notListed))
        }

        return sections
    }

    /// What is wrong with `remotes.json`, for the sidebar to tell, or `nil` when
    /// nothing is.
    var remotesNotice: RemotesNotice? {
        guard remotes.failure != nil || !remotes.problems.isEmpty else {
            return nil
        }

        return RemotesNotice(failure: remotes.failure, ignored: remotes.problems.map(\.message))
    }

    /// What the sidebar tells while Hangar's daemon is not in use, or `nil`: the
    /// app starts sessions itself, and the window has to do with sessions on this
    /// Mac. Whoever uses none is told nothing about them.
    var daemonNotice: DaemonNotice? {
        // A catalog's sessions are never started by the app: the catalog's note says
        // what is wrong instead.
        guard case .app(let trouble) = daemon, usesSessionsOnThisMac, !usesCatalogOnThisMac else {
            return nil
        }

        return DaemonNotice(trouble: trouble)
    }

    /// Whether the window has to do with sessions on this Mac: the settings put new
    /// tabs on the relay, or a tab of a workspace on this Mac is on it.
    var usesSessionsOnThisMac: Bool {
        config.usesRelay || workspaces.contains { $0.machine == nil && $0.tabs.contains { $0.relay != nil } }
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

            return selected?.relay?.phase == .rejoining ? .connecting(machine: machine.name) : nil
        }
    }
}
