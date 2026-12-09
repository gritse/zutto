//
//  DaemonAction.swift
//  Zutto
//

import ZuttoRelay

/// Everything that can happen to what the window knows of Zutto's daemon.
nonisolated enum DaemonAction: Equatable, Sendable {
    /// It was found out whether the daemon can be used now, and why not.
    case standingChanged(DaemonStanding)

    /// The holders older Zuttos left on this Mac, found for "End All Sessions and
    /// Quit".
    case leftoversFound([HolderProcess])

    /// The agent's launch agents were booted out and its login jobs taken away:
    /// these labels of this build's agents are still loaded, none when nothing of
    /// the agent's runs any more, or `nil` when the system did not say.
    case everythingEnded(left: [String]?)
}
