//
//  CatalogNote.swift
//  Hangar
//

import Foundation

/// What the window says about this Mac's agent in place of a terminal, while it has
/// no catalog to show or was not reached: nothing is started in its place.
nonisolated enum CatalogNote: Equatable, Sendable {
    /// Connecting to the agent, before its first snapshot.
    case connecting

    /// The agent was not reached, for this reason, and is tried again only when the
    /// person asks.
    case unreachable(CatalogTrouble)

    /// The agent refused a change, saying this: as the first workspace of an empty
    /// catalog that does not fit it.
    case refused(String)

    /// "End All Sessions and Quit" is ending every session, and then the agent.
    case endingEverything

    /// "End All Sessions and Quit" could not stop the agent: these launch agents are
    /// still loaded, or the system did not say (`nil`).
    case agentNotStopped([String]?)

    var text: String {
        switch self {
        case .connecting:
            String(localized: "Connecting to Hangar Agent…")

        case .unreachable(let trouble):
            String(localized: "Hangar Agent on this Mac could not be reached: \(Self.reason(trouble)). This Mac's sessions may still run.")

        case .refused(let message):
            String(localized: "Hangar Agent refused a change: \(message).")

        case .endingEverything:
            String(localized: "Ending every session on this Mac, then Hangar Agent…")

        case .agentNotStopped(let labels?):
            String(localized: "This Mac's sessions ended, but Hangar Agent is still loaded: \(labels.formatted(.list(type: .and))). Quit Hangar, then run launchctl bootout gui/$(id -u)/<label> in Terminal for each.")

        case .agentNotStopped(nil):
            String(localized: "This Mac's sessions ended, but whether Hangar Agent stopped could not be told. Quit Hangar, then look with launchctl list in Terminal.")
        }
    }

    private static func reason(_ trouble: CatalogTrouble) -> String {
        trouble.reason
    }

    /// Whether the note offers to try again.
    var offersRetry: Bool {
        if case .unreachable = self {
            return true
        }

        return false
    }
}
