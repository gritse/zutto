//
//  SidebarSection.swift
//  Zutto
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

    /// The section's loose workspaces, those in no folder, in the order they have in
    /// the window, which the sidebar lists before its folders. A machine without any
    /// has its header all the same.
    var workspaces: [Workspace] = []

    /// The section's folders, each with its workspaces, after the loose ones (0.1.6).
    var folders: [SidebarFolder] = []

    /// Whether a folder can be made in the section now: its machine's catalog's agent
    /// answers. Never in this Mac's of the old view, which is no catalog.
    var takesNewFolders = false

    /// Whether workspaces dragged in the sidebar can be dropped on the header, which
    /// makes them the loose ones: only while the section has no loose workspace and one
    /// in a folder, when the list has no place between rows to drop that one out of its
    /// folder, and is a catalog's whose agent answers. Otherwise, an empty section too,
    /// the list takes the place over the header for the end of the section above.
    /// Never in this Mac's of the old view, which has no folders.
    var takesDroppedWorkspaces = false

    /// How the section's machine stands with its agent.
    var status = MachineStatus.ready

    /// Why "Log In…" cannot be used now, or `nil` when it can: the tab it opens is
    /// one of this Mac's catalog, which is asked of its agent, and the agent is not
    /// reached yet (0.6).
    var logInUnavailable: String?

    /// Whether the section's machine's agent said that its sessions end when the
    /// person logs out there.
    var endsAtLogout = false

    /// What is wrong with the section's machine, in words for its header, or `nil`
    /// when nothing is: why its agent is not reached, or else, for one that is,
    /// that its sessions end at logout.
    var warning: String? {
        if let problem = status.warning(of: name) {
            return problem
        }

        guard endsAtLogout, status == .ready else {
            return nil
        }

        return String(localized: "Sessions on \(name) end when your last login there ends, Zutto's own connection included. Zutto's README says how to keep them, in “Keeping sessions after logout, and starting at boot”.")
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
    /// machine whose agent answered.
    var takesNewWorkspaces: Bool {
        status.takesNewWork
    }

    /// Whether the section's machine is one whose tabs can be tried again and that
    /// can be logged in to: a machine that is not this Mac.
    var offersConnecting: Bool {
        id != .thisMac
    }
}
