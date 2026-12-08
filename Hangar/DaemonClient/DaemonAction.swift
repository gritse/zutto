//
//  DaemonAction.swift
//  Hangar
//

import HangarRelay

/// Everything that can happen to what the window knows of Hangar's daemon.
nonisolated enum DaemonAction: Equatable, Sendable {
    /// It was found out whether the daemon can be used now, and why not.
    case standingChanged(DaemonStanding)

    /// The holders older Hangars left on this Mac, found for "End All Sessions and
    /// Quit".
    case leftoversFound([HolderProcess])

    /// The agent's launch agents were booted out and its login jobs taken away:
    /// these labels of this build's agents are still loaded, none when nothing of
    /// the agent's runs any more, or `nil` when the system did not say.
    case everythingEnded(left: [String]?)
}
