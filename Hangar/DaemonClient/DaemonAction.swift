//
//  DaemonAction.swift
//  Hangar
//

/// Everything that can happen to what the window knows of Hangar's daemon.
nonisolated enum DaemonAction: Equatable, Sendable {
    /// It was found out whether the daemon can be used now, and why not.
    case standingChanged(DaemonStanding)
}
