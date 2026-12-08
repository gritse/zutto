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

    /// A Mac whose agent is being connected to: what it showed stays, and nothing of
    /// it is changed or closed until it answers.
    case connecting

    /// A Mac whose agent was not reached, for this reason, and is tried again when the
    /// person asks: what it showed stays, and nothing of it is changed or closed.
    case agentUnreachable(CatalogTrouble)

    /// A Mac whose agent was not reached, or whose connection ended, for this reason,
    /// and is tried again by itself a while later: what it showed stays, and nothing
    /// of it is changed or closed meanwhile.
    case reconnecting(CatalogTrouble)

    /// What is wrong with the machine of this name, as one sentence, or `nil` when
    /// nothing is.
    func problem(of name: String) -> String? {
        switch self {
        case .ready, .connecting: nil
        case .notListed: String(localized: "\(name) is not in remotes.json.")
        case .agentUnreachable(let trouble), .reconnecting(let trouble): String(localized: "Hangar on \(name) could not be reached: \(trouble.reason).")
        }
    }

    /// What the header warns of, or `nil`: the problem, and what comes of it.
    func warning(of name: String) -> String? {
        switch self {
        case .ready, .connecting:
            nil

        case .notListed:
            problem(of: name).map { String(localized: "\($0) Its workspaces wait until it is.") }

        case .agentUnreachable:
            problem(of: name).map { String(localized: "\($0) Its workspaces and tabs cannot be changed until it is. Choose Reconnect to try again.") }

        case .reconnecting:
            problem(of: name).map { String(localized: "\($0) Hangar tries again by itself; until then its workspaces and tabs cannot be changed. Choose Reconnect to try now.") }
        }
    }

    /// Whether the Mac's agent is not reached now, whether or not it is tried again by
    /// itself.
    var isAgentUnreachable: Bool {
        switch self {
        case .agentUnreachable, .reconnecting: true
        case .ready, .notListed, .connecting: false
        }
    }

    /// Whether workspaces can be made on the machine, and its tabs tried again.
    var takesNewWork: Bool {
        self == .ready
    }

    /// Whether the machine is listed and in use, reached or not: it can be tried
    /// again, and logged in to.
    var isListed: Bool {
        self != .notListed
    }
}
