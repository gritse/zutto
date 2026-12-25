//
//  DaemonJobManaging.swift
//  Zutto
//

import ZuttoRelay

/// The copies of Zutto Agent and their launch agents, as the system has them: copying
/// the agent out of the app, starting its launch agent, and taking an old one away.
/// The live one copies files and runs `launchctl` (`SystemDaemonJobs`). A test hands
/// in a fake, and so does the app that hosts the tests: no test bootstraps, kickstarts
/// or boots out a launch agent.
///
/// A launch agent is bootstrapped into the person's login session from its file
/// beside the copy. The agent that keeps the catalog copies its own into
/// `~/Library/LaunchAgents`, and takes away the one before, so that it starts at
/// login and brings back the sessions a restart of the Mac ended (`LoginJob` in
/// Zutto Agent). It has the same label, which the app then finds loaded. The app
/// puts one there only to put back what is missing: the keeper's own, at a launch
/// with sessions switched on (`DaemonCleanup.keepLoginJob`).
protocol DaemonJobManaging: AnyObject {
    /// Whether the system has the launch agent of a copy.
    func isLoaded(_ place: DaemonPlace) async -> Bool

    /// Copies the agent into its place unless a copy of its build is there, writes
    /// the file that describes its launch agent, and has the system load it, which
    /// starts its daemon. A launch agent the system has already counts as loaded.
    func install(_ place: DaemonPlace) async throws(DaemonJobError)

    /// Has the system end the daemon of a copy and start it again.
    func kickstart(_ place: DaemonPlace) async throws(DaemonJobError)

    /// Takes the launch agent of a copy away from the system, which ends its daemon,
    /// and returns once the system has it no more. The sessions it started run on.
    func bootout(_ place: DaemonPlace) async throws(DaemonJobError)

    /// Takes a launch agent away from the system by its label, and returns once the
    /// system has it no more.
    func bootout(label: String) async throws(DaemonJobError)

    /// The labels of this build's agents that the system has loaded, whether a copy
    /// is there for them or not, or `nil` when the system does not say.
    func loadedAgentLabels() async -> [String]?

    /// Takes away the launch agent of the daemon Zutto had before Zutto Agent, if
    /// the system has it.
    func bootOutRetiredDaemon() async

    /// The copies there are, of every build of the agent.
    func copies() -> [DaemonPlace]

    /// Whether a copy's folder or its launch agent's file changed so lately that
    /// another app may be installing it now.
    func isFresh(_ place: DaemonPlace) -> Bool

    /// Whether any process runs a program from inside a copy's folder.
    func isRunning(from place: DaemonPlace) -> Bool

    /// A copy's place in `AgentOrder`, or `nil` when its number cannot be read.
    func order(of place: DaemonPlace) -> AgentOrder?

    /// Removes a copy's folder, with its launch agent's file and its login job's
    /// (`LoginJob`), should it have one.
    func remove(_ place: DaemonPlace) throws(DaemonJobError)

    /// Takes away the login jobs of every copy of this build of Zutto, the files
    /// alone: an agent that runs is not booted out, and only the next login does
    /// not start it.
    func removeLoginJobs()

    /// Whether a copy's login job is where it starts at login.
    func hasLoginJob(_ place: DaemonPlace) -> Bool

    /// Puts a copy's login job where it starts at login, from its launch agent's
    /// file beside the copy. No other copy's is taken away (`LoginJob.put`).
    func putLoginJob(of place: DaemonPlace) throws(DaemonJobError)

    /// Removes the folders of copies that were cut short long ago.
    func removeUnfinishedCopies()

    /// The copy the stable link leads to (`StableLink`), or `nil` when there is no
    /// link, or it leads to nothing there is, or to no copy.
    func linkedCopy() -> ProgramBuild?

    /// Points the stable link at a copy's program.
    func link(to place: DaemonPlace) throws(DaemonJobError)
}
