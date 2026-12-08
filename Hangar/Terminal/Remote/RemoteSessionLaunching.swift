//
//  RemoteSessionLaunching.swift
//  Hangar
//

import HangarRelay

/// Starts the session of a tab on another machine, finds it again after a launch, and
/// has it ended. The live one runs the system's `ssh` (`RemoteSessionLauncher`). A test,
/// a preview and the app while it hosts the unit tests hand in one that connects to
/// nothing.
///
/// As with a session on this Mac (`SessionLaunching`), nothing here throws and nothing
/// waits: a machine that is not reached, and a session that is not there, is a loss
/// the session side tells. The connection to a machine itself is another service's
/// (`RemoteConnecting`).
protocol RemoteSessionLaunching: AnyObject {
    /// Starts a session for the tab on the machine, and returns at once. The
    /// session's shell is chosen there.
    func launch(for tab: WorkspaceTab.ID, on machine: RemoteMachine) -> LaunchedSession

    /// Connects to a session a tab ran in before, on the machine. Only a machine
    /// that answered says that the session is gone: no such session listens there,
    /// which loses it as `unreachable`.
    func rejoin(_ session: SessionID, for tab: WorkspaceTab.ID, on machine: RemoteMachine) -> any ShellRelaying

    /// Connects to the holder of a Mac's catalog's session, by its socket there, through
    /// the agent's link. A socket that is not known (`nil`), and no holder listening on
    /// it, is lost as `unreachable`. The window says this `hello`.
    func attach(_ socket: String?, for tab: WorkspaceTab.ID, on machine: RemoteMachine, saying hello: WireHello) -> any ShellRelaying

    /// Has the machine asked to end a session, shell included, without waiting for
    /// how that goes: a machine that is not reached keeps the session.
    func end(_ session: SessionID, on machine: RemoteMachine)
}
