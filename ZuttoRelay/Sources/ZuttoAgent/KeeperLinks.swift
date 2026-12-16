//
//  KeeperLinks.swift
//  Zutto Agent
//

import ZuttoRelay

/// What the daemon that keeps the catalog points at its own program once it serves
/// it, and takes away when every session is to end: on a Mac, the stable link through
/// which Zutto on another Mac reaches it and the login job that starts its copy at
/// login (`CopyLinks`); nothing for a daemon on a socket of its own, or on a system
/// that has neither (`NoKeeperLinks`).
nonisolated protocol KeeperLinks: Sendable {
    /// Points them at the program of the daemon that serves the catalog now. One
    /// that cannot be pointed is said in the log.
    func point(at program: String, log: SessionLog)

    /// Takes away what starts the agent at login, so that nothing starts at the next
    /// login.
    func removeLoginJobs(log: SessionLog)
}

/// No links: a daemon on a socket of its own, or a system without them.
nonisolated struct NoKeeperLinks: KeeperLinks {
    func point(at program: String, log: SessionLog) {}

    func removeLoginJobs(log: SessionLog) {}
}
