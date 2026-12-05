//
//  WorkspaceNote.swift
//  Hangar
//

import Foundation

/// What the window says in place of a tab's terminal while a workspace on another
/// machine has none to show: its tab is still finding its session, or its machine
/// cannot be worked on.
nonisolated enum WorkspaceNote: Equatable, Sendable {
    /// The selected tab is connecting to its session on the machine of this name.
    case connecting(machine: String)

    /// Nothing is connected on the machine of this name, for what its status says.
    case waiting(machine: String, MachineStatus)

    var text: String {
        switch self {
        case .connecting(let machine):
            return String(localized: "Connecting to \(machine)…")

        case .waiting(let machine, let status):
            guard let problem = status.problem(of: machine) else {
                return String(localized: "Connecting to \(machine)…")
            }

            return String(localized: "\(problem) Its sessions may still run there.")
        }
    }
}
