//
//  WorkspaceHost.swift
//  Zutto
//

/// Where a workspace's tabs run, as the window knows it now: on this Mac, on a machine
/// the person listed and has in use, or on one that cannot be worked on right now.
///
/// A workspace remembers its machine by name alone. What that name stands for is
/// worked out from the list of machines each time it is asked (`WorkspacesState.host`),
/// so a workspace follows the list: its machine is switched off, taken out of the file,
/// or given another destination, and the workspace is on what the list says then.
nonisolated enum WorkspaceHost: Equatable, Sendable {
    /// The workspace's tabs run on this Mac.
    case thisMac

    /// The workspace's tabs are sessions on this machine, which is listed and in use.
    case machine(RemoteMachine)

    /// The workspace is on a machine of this name that cannot be worked on, for this
    /// reason. Nothing is started or connected to for it, and its tabs wait.
    case unavailable(RemoteMachine.ID, Reason)

    /// Why a workspace's machine cannot be worked on.
    nonisolated enum Reason: Equatable, Sendable {
        /// The person switched the machine off in the list. Its workspaces are out
        /// of sight until it is switched on again.
        case switchedOff

        /// The list has no machine of that name: it was removed or renamed, its entry
        /// is refused, or the list could not be read at launch. Its workspaces stay
        /// in sight, and say so.
        case notListed
    }

    /// The machine to start and find sessions on, or `nil` on this Mac and while the
    /// machine cannot be worked on.
    var machine: RemoteMachine? {
        guard case .machine(let machine) = self else {
            return nil
        }

        return machine
    }

    /// Where a session for one of the workspace's tabs is started, found and ended,
    /// or `nil` while the workspace's machine cannot be worked on: nothing is
    /// started for it then, and least of all on this Mac.
    var place: SessionPlace? {
        switch self {
        case .thisMac: .thisMac
        case .machine(let machine): .machine(machine)
        case .unavailable: nil
        }
    }

    /// Whether sessions can be started for the workspace's tabs: it is on this Mac,
    /// or on a machine that is listed and in use.
    var isAvailable: Bool {
        switch self {
        case .thisMac, .machine: true
        case .unavailable: false
        }
    }

    /// Whether the workspace is in sight. One whose machine is switched off is not.
    var isShown: Bool {
        if case .unavailable(_, .switchedOff) = self {
            return false
        }

        return true
    }

    /// The name of the machine the workspace is on, or `nil` on this Mac.
    var name: RemoteMachine.ID? {
        switch self {
        case .thisMac: nil
        case .machine(let machine): machine.id
        case .unavailable(let name, _): name
        }
    }
}
