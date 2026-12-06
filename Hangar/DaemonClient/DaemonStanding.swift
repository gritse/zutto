//
//  DaemonStanding.swift
//  Hangar
//

/// Who starts the sessions of this Mac's tabs, as far as the app has found out.
nonisolated enum DaemonStanding: Equatable, Sendable {
    /// Not found out yet, or the agent is not registered: it is registered when a
    /// session is first asked for.
    case unknown

    /// The daemon: sessions are the system's to keep, with Hangar's permissions.
    case daemon

    /// The app itself, because of this trouble with the daemon: such sessions end
    /// with a Force Quit of the app.
    case app(DaemonTrouble)
}
