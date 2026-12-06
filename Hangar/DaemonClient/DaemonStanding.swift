//
//  DaemonStanding.swift
//  Hangar
//

/// Who starts the sessions of this Mac's tabs, as far as the app has found out.
nonisolated enum DaemonStanding: Equatable, Sendable {
    /// Not found out yet, or the agent's launch agent is not loaded: it is
    /// installed when a session is first asked for.
    case unknown

    /// The daemon: sessions are the system's to keep, and ask the system's privacy
    /// as Hangar Agent.
    case daemon

    /// The app itself, because of this trouble with the daemon: such sessions end
    /// with a Force Quit of the app.
    case app(DaemonTrouble)
}
