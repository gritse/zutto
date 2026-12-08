//
//  SidebarSection.swift
//  Hangar
//

import Foundation

/// One group of workspaces in the sidebar: those on this Mac, or those on one machine,
/// under a header that names it.
nonisolated struct SidebarSection: Identifiable, Equatable, Sendable {
    /// Which machine a section is of.
    nonisolated enum ID: Hashable, Sendable {
        case thisMac
        case machine(RemoteMachine.ID)

        /// The group of the workspaces that have this as their machine: this Mac's
        /// for `nil`.
        init(machine: RemoteMachine.ID?) {
            self = machine.map(Self.machine) ?? .thisMac
        }

        /// The name of the machine, or `nil` for this Mac: what a workspace on it has
        /// as its machine.
        var machine: RemoteMachine.ID? {
            switch self {
            case .thisMac: nil
            case .machine(let name): name
            }
        }
    }

    let id: ID

    /// The section's workspaces, in the order they have in the window. A machine
    /// without any has its header all the same.
    var workspaces: [Workspace] = []

    /// How the section's machine stands with the list of machines.
    var status = MachineStatus.ready

    /// Why "Log In…" cannot be used now, or `nil` when it can: the tab it opens is
    /// one of this Mac's catalog, which is asked of its agent, and the agent is not
    /// reached yet (0.6).
    var logInUnavailable: String?

    /// What is wrong with the section's machine, in words for its header, or `nil`
    /// when nothing is.
    var warning: String? {
        status.warning(of: name)
    }

    /// Whether the header says that the machine's agent is being connected to.
    var isConnecting: Bool {
        status == .connecting
    }

    /// What the header says: "This Mac", or the machine's name as the person wrote it.
    var name: String {
        id.machine ?? String(localized: "This Mac")
    }

    /// Whether a workspace can be made in the section: it is this Mac's, or of a
    /// machine that is listed and in use.
    var takesNewWorkspaces: Bool {
        status.takesNewWork
    }

    /// Whether the section's machine is one whose tabs can be tried again and that
    /// can be logged in to: a machine that is not this Mac, listed and in use.
    var offersConnecting: Bool {
        id != .thisMac && status.isListed
    }
}
