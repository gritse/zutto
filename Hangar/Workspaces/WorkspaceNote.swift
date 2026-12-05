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

    /// The list has no machine of this name, so nothing is connected.
    case notListed(machine: String)

    var text: String {
        switch self {
        case .connecting(let machine):
            String(localized: "Connecting to \(machine)…")

        case .notListed(let machine):
            String(localized: "\(machine) is not in remotes.json. Its sessions may still run there.")
        }
    }
}
