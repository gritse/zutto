//
//  MachineStatus.swift
//  Hangar
//

import Foundation

/// How a machine that has workspaces in the sidebar stands with the list of machines:
/// what its header warns of, what can be done under it, and what the window says in
/// place of its tabs' terminals all follow from this one value.
nonisolated enum MachineStatus: Equatable, Sendable {
    /// The machine is this Mac, or is listed and in use: workspaces can be made on
    /// it, and its tabs connect.
    case ready

    /// The list has no machine of that name. Its workspaces wait, and nothing can be
    /// started on it.
    case notListed

    /// What is wrong with the machine of this name, as one sentence, or `nil` when
    /// nothing is.
    func problem(of name: String) -> String? {
        switch self {
        case .ready: nil
        case .notListed: String(localized: "\(name) is not in remotes.json.")
        }
    }

    /// Whether workspaces can be made on the machine, and its tabs tried again.
    var takesNewWork: Bool {
        self == .ready
    }
}
