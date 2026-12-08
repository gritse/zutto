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

    /// Nothing of the agent's runs on this Mac any more, nor starts at login.
    case everythingEnded
}
