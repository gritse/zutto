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

    /// What is wrong with the section's machine, in words, or `nil` when nothing is:
    /// the list does not have it, so its workspaces wait. Nothing can be started
    /// under a header that says this.
    var warning: String?

    /// What the header says: "This Mac", or the machine's name as the person wrote it.
    var name: String {
        id.machine ?? String(localized: "This Mac")
    }

    /// The SF Symbol beside the name.
    var symbol: String {
        id == .thisMac ? "laptopcomputer" : "server.rack"
    }

    /// Whether a workspace can be made in the section: it is this Mac's, or of a
    /// machine that is listed and in use.
    var takesNewWorkspaces: Bool {
        warning == nil
    }
}
