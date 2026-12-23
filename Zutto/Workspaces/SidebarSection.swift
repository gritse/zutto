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

    /// The section's workspaces and folders, in their one order. A machine without any
    /// has its header all the same.
    var items: [SidebarItem] = []

    /// Whether a folder can be made in the section now: its machine's catalog's agent
    /// answers. Never in this Mac's of the old view, which is no catalog.
    var takesNewFolders = false

    /// How the section's machine stands with its agent.
    var status = MachineStatus.ready

    /// Why "Log In…" cannot be used now, or `nil` when it can: the window its tab would
    /// open in is in the Dock, or the tab is one of this Mac's catalog, whose agent is
    /// not reached yet (`WorkspacesState.logInUnavailable`).
    var logInUnavailable: String?

    /// Whether the section's machine's agent said, when it was last connected, that its
    /// sessions end when the person logs out there, or `nil` when it said nothing yet.
    var endsAtLogout: Bool?

    /// What is wrong with the section's machine, in words for its header, or `nil`
    /// when nothing is: why its agent is not reached, or else, for one that is,
    /// that its sessions end at logout.
    var warning: String? {
        if let problem = status.warning(of: name) {
            return problem
        }

        guard endsAtLogout == true, status == .ready else {
            return nil
        }

        return String(localized: "Sessions on \(name) end when your last login there ends, Zutto's own connection included. Zutto's README says how to keep them, in “Keeping sessions after logout, and starting at boot”.")
    }

    /// What becomes of the machine's sessions once Zutto is not connected to it, or `nil`
    /// while that is not known, as of one that is switched off.
    var sessionsWithoutZutto: String? {
        endsAtLogout.map { ends in
            ends
                ? String(localized: "Its sessions end if Zutto’s connection is your last login there.")
                : String(localized: "Its sessions keep running.")
        }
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
