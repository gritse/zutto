//
//  DaemonAction.swift
//  Hangar
//

/// Everything that can happen to what the window knows of Hangar's daemon.
nonisolated enum DaemonAction: Equatable, Sendable {
    /// It was found out who starts the sessions on this Mac now: the daemon, or
    /// the app itself, and why.
    case standingChanged(DaemonStanding)
}
