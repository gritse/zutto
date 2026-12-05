//
//  RemoteSessionLaunching.swift
//  Hangar
//

/// Starts the session of a tab on another machine, finds it again after a launch, and
/// has it ended. The live one runs the system's `ssh` (`RemoteSessionLauncher`). A test,
/// a preview and the app while it hosts the unit tests hand in one that connects to
/// nothing.
///
/// As with a session on this Mac (`SessionLaunching`), nothing here throws and nothing
/// waits: a machine that is not reached, and a session that is not there, is a loss
/// the session side tells.
protocol RemoteSessionLaunching: AnyObject {
    /// Starts a session for the tab on the machine, and returns at once. The
    /// session's shell is chosen there.
    func launch(for tab: WorkspaceTab.ID, on machine: RemoteMachine) -> LaunchedSession

    /// Connects to a session a tab ran in before, on the machine. Only a machine
    /// that answered, with no such session on it, loses the session as
    /// `unreachable`.
    func rejoin(_ session: SessionID, for tab: WorkspaceTab.ID, on machine: RemoteMachine) -> any ShellRelaying

    /// Has the machine asked to end a session, shell included, without waiting for
    /// how that goes: a machine that is not reached keeps the session.
    func end(_ session: SessionID, on machine: RemoteMachine)

    /// Ends the connection every tab of the machine shares, at once.
    func disconnect(from machine: RemoteMachine)

    /// The line a person enters in a terminal to log in to the machine, after which
    /// its tabs connect without being asked anything.
    func loginCommand(for machine: RemoteMachine) -> String
}
