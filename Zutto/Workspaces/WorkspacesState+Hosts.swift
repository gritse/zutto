//
//  WorkspacesState+Hosts.swift
//  Zutto
//

// Where each workspace's tabs run, worked out from the list of machines as it is now,
// and what follows from it for which workspaces are in sight.

nonisolated extension WorkspacesState {
    /// Where a workspace's tabs run, going by the list of machines as it is now, or
    /// `nil` for a workspace whose machine is not in use. None is: a machine's
    /// workspaces leave the window with it (`endCatalog`). Nothing is started or
    /// connected for such a workspace, and least of all on this Mac.
    func host(of workspace: Workspace) -> WorkspaceHost? {
        guard let name = workspace.machine else {
            return .thisMac
        }

        guard let machine = remotes.machine(named: name), machine.isEnabled else {
            return nil
        }

        return .machine(machine)
    }

    /// The workspaces that are in sight, in the order the sidebar lists them: those on
    /// this Mac first, then those of each machine in the order the list has the
    /// machines. Within a machine they keep the order they have in the window.
    var shownWorkspaces: [Workspace] {
        let shown = workspaces.filter { host(of: $0) != nil }
        let order: [RemoteMachine.ID?] = [nil] + remotes.machines.map(\.id)

        return order.flatMap { name in
            shown.filter { $0.machine == name }
        }
    }

    /// The workspaces a dragged tab can be dropped on: all but the one the window shows,
    /// whose tabs are the ones in the tab strip. A tab is a session on its workspace's
    /// machine and stays there, so only workspaces on that machine take it.
    var tabDropTargets: Set<Workspace.ID> {
        // Without a workspace on screen there is no tab strip to drag a tab from.
        guard let selectedWorkspace else {
            return Set(shownWorkspaces.map(\.id))
        }

        guard host(of: selectedWorkspace) != nil else {
            return []
        }

        let targets = shownWorkspaces.filter { $0.id != selection && $0.machine == selectedWorkspace.machine }

        return Set(targets.map(\.id))
    }
}
