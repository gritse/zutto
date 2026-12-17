//
//  WorkspaceHost.swift
//  Zutto
//

/// Where a workspace's tabs run, as the window knows it now: on this Mac, or on a
/// machine the person listed and has in use.
///
/// A workspace remembers its machine by name alone. What that name stands for is
/// worked out from the list of machines each time it is asked (`WorkspacesState.host`).
/// A machine's workspaces are its catalog's, which leave the window when the machine
/// is switched off, taken out of the file, or given another destination or kind
/// (`endCatalog`): no workspace is on a machine that cannot be worked on.
nonisolated enum WorkspaceHost: Equatable, Sendable {
    /// The workspace's tabs run on this Mac.
    case thisMac

    /// The workspace's tabs are sessions on this machine, which is listed and in use.
    case machine(RemoteMachine)

    /// The machine the workspace's sessions are on, or `nil` on this Mac.
    var machine: RemoteMachine? {
        guard case .machine(let machine) = self else {
            return nil
        }

        return machine
    }

    /// Where a session for one of the workspace's tabs is found.
    var place: SessionPlace {
        switch self {
        case .thisMac: .thisMac
        case .machine(let machine): .machine(machine)
        }
    }
}
