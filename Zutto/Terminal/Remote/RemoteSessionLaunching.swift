//
//  RemoteSessionLaunching.swift
//  Zutto
//

import ZuttoRelay

/// Attaches a tab of another machine's catalog to its session there. The live one runs
/// the system's `ssh` (`RemoteSessionLauncher`). A test, a preview and the app while it
/// hosts the unit tests hand in one that connects to nothing.
///
/// As with a session on this Mac (`SessionLaunching`), nothing here throws and nothing
/// waits: a machine that is not reached, and a session that is not there, is a loss
/// the session side tells. The connection to a machine itself is another service's
/// (`RemoteConnecting`).
protocol RemoteSessionLaunching: AnyObject {
    /// Connects to the holder of a machine's catalog's session, by its socket there,
    /// through the agent's program. A socket that is not known (`nil`), and no holder
    /// listening on it, is lost as `unreachable`. The window names this run of the
    /// app, and takes the session from another Zutto's window only when
    /// `takingBack` says so, as the person's Take Back does.
    func attach(_ socket: String?, for tab: WorkspaceTab.ID, on machine: RemoteMachine, takingBack: Bool) -> any ShellRelaying
}
