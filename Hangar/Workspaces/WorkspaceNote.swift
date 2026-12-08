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

    /// The selected tab's connection to the Mac of this name is gone, and is made
    /// again once the Mac is reached: the note is over its last screen, dimmed.
    case reconnecting(machine: String)

    /// Whether the note is shown over the tab's terminal, dimmed, and not in its place.
    var isOverTheTerminal: Bool {
        if case .reconnecting = self {
            return true
        }

        return false
    }

    var text: String {
        switch self {
        case .connecting(let machine):
            return String(localized: "Connecting to \(machine)…")

        case .reconnecting(let machine):
            return String(localized: "Reconnecting to \(machine)… What runs there goes on; typing waits until the tab is back.")

        case .waiting(let machine, let status):
            guard let problem = status.problem(of: machine) else {
                return String(localized: "Connecting to \(machine)…")
            }

            return String(localized: "\(problem) Its sessions may still run there.")
        }
    }
}
