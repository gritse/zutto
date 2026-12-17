//
//  WorkspaceNote.swift
//  Zutto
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

    /// The selected tab's connection to the machine of this name is gone, and is made
    /// again once the machine is reached: the note is over its last screen, dimmed.
    case reconnecting(machine: String)

    /// The selected tab's connection to the machine of this name is gone, and its machine is
    /// tried no more by itself, for what its status says: the note is over its last
    /// screen, dimmed, with Reconnect.
    case notTried(machine: String, MachineStatus)

    /// Whether the note is shown over the tab's terminal, dimmed, and not in its place.
    var isOverTheTerminal: Bool {
        switch self {
        case .reconnecting, .notTried: true
        case .connecting, .waiting: false
        }
    }

    /// Whether the note offers Reconnect.
    var offersReconnect: Bool {
        if case .notTried = self {
            return true
        }

        return false
    }

    var text: String {
        switch self {
        case .connecting(let machine):
            return String(localized: "Connecting to \(machine)…")

        case .reconnecting(let machine):
            return String(localized: "Reconnecting to \(machine)… Typing waits until the tab is back.")

        case .notTried(let machine, let status):
            guard let problem = status.problem(of: machine) else {
                return String(localized: "Reconnecting to \(machine)…")
            }

            return String(localized: "\(problem) Choose Reconnect to try again.")

        case .waiting(let machine, let status):
            guard let problem = status.problem(of: machine) else {
                return String(localized: "Connecting to \(machine)…")
            }

            return String(localized: "\(problem) Its sessions may still run there.")
        }
    }

    /// The text, with the page of the release it names, should it name one, as a
    /// link the person can follow.
    var linkedText: AttributedString {
        var linked = AttributedString(text)
        let page = ReleasePage.ofThisApp.url

        if let range = linked.range(of: page) {
            linked[range].link = URL(string: page)
        }

        return linked
    }
}
