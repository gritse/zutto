//
//  SessionLaunching.swift
//  Hangar
//

import HangarRelay

/// Starts the session of a tab on the relay, finds it again after a launch, and ends
/// one that cannot be told to end. The live one has a session started that outlives
/// the app, by Hangar's daemon, and connects to its socket (`SessionProcessLauncher`).
/// A test hands in one that starts nothing.
///
/// Where a session runs is known here and nowhere above: the tab's session is told
/// that its shell runs behind the relay, and is handed what this returns.
///
/// Nothing here throws, and nothing waits. A session that cannot be started, or is
/// not there any more, is one that is lost, which the session side says: `outputs`
/// ends, and `loss` says why. What follows from that is decided above, by the reducer.
protocol SessionLaunching: AnyObject {
    /// Starts a session for the tab, and returns at once: the session is started
    /// meanwhile, and what the session side is told until then waits for it. The
    /// tab's shell is started later, through that session side.
    func launch(for tab: WorkspaceTab.ID) -> LaunchedSession

    /// Connects to a session that a tab ran in before, at once, saying this `hello`.
    /// A session that is not there any more is lost from the start, as `unreachable`.
    func rejoin(_ session: SessionID, for tab: WorkspaceTab.ID, saying hello: WireHello) -> any ShellRelaying

    /// Ends a session without speaking to it, shell included: its process is told
    /// to end. This is for a session nobody can tell otherwise: one that does not
    /// speak this app's protocol, and one that the app leaves behind for good when
    /// it quits without keeping its layout. Which of a window's sessions that is,
    /// is decided by the reducer. A session that is not there is left alone, as is
    /// whatever else may be at its socket's path.
    func end(_ session: SessionID)
}
