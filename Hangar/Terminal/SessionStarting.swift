//
//  SessionStarting.swift
//  Hangar
//

/// Has a session started that listens on a socket, on this Mac, and returns once it
/// does. The app starts none on this Mac (`NoSessionStarter`): this Mac's sessions are
/// its agent's, for its catalog (0.6). A test hands in one that runs the session
/// program itself, or one that starts nothing.
///
/// The launcher of a tab's session calls this and then connects to the socket
/// (`SessionProcessLauncher`): what is started here is only a process that listens.
protocol SessionStarting: AnyObject {
    /// Starts a session that listens on a socket.
    ///
    /// - Parameter socket: The absolute path of the session's socket, which fits an
    ///   address: the caller has checked.
    func start(socket: String) async throws(SessionLaunchError)
}
