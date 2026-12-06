//
//  DaemonJobManaging.swift
//  Hangar
//

/// The copies of Hangar Agent and their launch agents, as the system has them: copying
/// the agent out of the app, starting its launch agent, and taking an old one away.
/// The live one copies files and runs `launchctl` (`SystemDaemonJobs`). A test hands
/// in a fake, and so does the app that hosts the tests: no test bootstraps, kickstarts
/// or boots out a launch agent.
///
/// A launch agent is bootstrapped into the person's login session, never put into
/// `~/Library/LaunchAgents`: nothing has to start at login, as sessions end at logout
/// anyway, and the app bootstraps it again when a session is next asked for.
protocol DaemonJobManaging: AnyObject {
    /// Whether the system has the launch agent of a copy.
    func isLoaded(_ place: DaemonPlace) async -> Bool

    /// Copies the agent into its place unless it is there, writes the file that
    /// describes its launch agent, and has the system load it, which starts its
    /// daemon.
    func install(_ place: DaemonPlace) async throws(DaemonJobError)

    /// Has the system end the daemon of a copy and start it again.
    func kickstart(_ place: DaemonPlace) async throws(DaemonJobError)

    /// Takes the launch agent of a copy away from the system, which ends its daemon.
    /// The sessions it started run on.
    func bootout(_ place: DaemonPlace) async throws(DaemonJobError)

    /// The copies there are, of every build of the agent.
    func copies() -> [DaemonPlace]

    /// Whether any process runs a program from inside a copy's folder.
    func isRunning(from place: DaemonPlace) -> Bool

    /// Removes a copy's folder, with its launch agent's file.
    func remove(_ place: DaemonPlace) throws(DaemonJobError)
}
