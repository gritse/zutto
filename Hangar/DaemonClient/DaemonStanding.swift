//
//  DaemonStanding.swift
//  Hangar
//

/// Whether the daemon that keeps this Mac's catalog can be used, as far as the app
/// has found out.
nonisolated enum DaemonStanding: Equatable, Sendable {
    /// Not found out yet, or the agent's launch agent is not loaded: it is
    /// installed when the catalog is first asked for.
    case unknown

    /// The daemon: sessions are the system's to keep, and ask the system's privacy
    /// as Hangar Agent.
    case daemon

    /// Not at all, because of this trouble with the daemon: the app starts no
    /// session itself, and this Mac's catalog shows a note with Retry (0.6).
    case unusable(DaemonTrouble)
}
