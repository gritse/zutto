//
//  WorkspacesState+Hosts.swift
//  Hangar
//

// Where each workspace's tabs run, worked out from the list of machines as it is now,
// and what follows from it for which workspaces are in sight.

nonisolated extension WorkspacesState {
    /// Where a workspace's tabs run, going by the list of machines as it is now.
    func host(of workspace: Workspace) -> WorkspaceHost {
        guard let name = workspace.machine else {
            return .thisMac
        }

        guard let machine = remotes.machine(named: name) else {
            return .unavailable(name, .notListed)
        }

        return machine.isEnabled ? .machine(machine) : .unavailable(name, .switchedOff)
    }

    /// Where the tabs of the workspace with this id run. A workspace that is gone
    /// counts as one on this Mac: nothing is asked of a machine for it.
    func host(ofWorkspace id: Workspace.ID) -> WorkspaceHost {
        workspaces[id: id].map(host(of:)) ?? .thisMac
    }

    /// The workspaces that are in sight, in the order the sidebar lists them: those on
    /// this Mac first, then those of each machine in the order the list has the
    /// machines, then those whose machine the list does not have. Within a machine
    /// they keep the order they have in the window. A workspace whose machine is
    /// switched off is not among them.
    var shownWorkspaces: [Workspace] {
        let shown = workspaces.filter { host(of: $0).isShown }
        let listed = remotes.machines.map(\.id)
        var unlisted: [RemoteMachine.ID] = []

        for workspace in shown {
            if let name = workspace.machine, !listed.contains(name), !unlisted.contains(name) {
                unlisted.append(name)
            }
        }

        let order: [RemoteMachine.ID?] = [nil] + listed + unlisted

        return order.flatMap { name in
            shown.filter { $0.machine == name }
        }
    }

    /// The workspaces a dragged tab can be dropped on: all but the one the window shows,
    /// whose tabs are the ones in the tab strip. A tab is a session on its workspace's
    /// machine and stays there, so only workspaces on that machine take it, and none
    /// while the machine cannot be worked on. A workspace that is out of sight takes none.
    var tabDropTargets: Set<Workspace.ID> {
        // Without a workspace on screen there is no tab strip to drag a tab from.
        guard let selectedWorkspace else {
            return Set(shownWorkspaces.map(\.id))
        }

        guard host(of: selectedWorkspace).isAvailable else {
            return []
        }

        let targets = shownWorkspaces.filter { $0.id != selection && $0.machine == selectedWorkspace.machine }

        return Set(targets.map(\.id))
    }
}
