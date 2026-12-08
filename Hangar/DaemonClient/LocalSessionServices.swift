//
//  LocalSessionServices.swift
//  Hangar
//

import Foundation
import os
import HangarRelay

/// The services for the sessions on this Mac, made in one place: what connects to
/// them, what has the daemon that keeps them running, what takes away the copies of Hangar Agent that are of
/// no use any more, and the connection to the agent that keeps this Mac's catalog.
///
/// The live ones go through the daemon of this app's Hangar Agent, copied out of the
/// app and run as a launch agent. The app starts no session itself
/// (`NoSessionStarter`): they are the agent's, for its catalog.
///
/// A session outlives the app: a launch that hosts the unit tests reads the person's
/// own settings, and with sessions turned on there it would leave one behind at every
/// test run. So that launch is handed fakes: it starts no session, copies nothing,
/// removes nothing and asks `launchctl` nothing.
struct LocalSessionServices {
    let launcher: any SessionLaunching
    let daemon: any DaemonWatching
    let cleanup: any DaemonCleaning

    /// The connection to the agent that keeps this Mac's catalog.
    let agent: any AgentConnecting

    static func make() -> LocalSessionServices {
        guard !ProcessInfo.processInfo.isRunningTests else {
            return LocalSessionServices(launcher: FakeSessionLauncher(), daemon: FakeDaemonWatcher(), cleanup: FakeDaemonCleanup(), agent: FakeAgentChannel())
        }

        let build = SessionBuild.ofThisApp
        let agent = Bundle.main.bundlePath + "/" + DaemonProgram.bundleInApp
        let agents = DaemonPlace.agentsFolder(of: build)
        let agentBuild = ProgramBuild(bundle: agent)
        let place = agentBuild.map { DaemonPlace(build: build, agent: $0, agents: agents) }
        let jobs = SystemDaemonJobs(source: agent, build: build, agents: agents)
        let daemon = SessionDaemonConnection(path: place?.socket)
        let number = AgentOrder.number(ofBundle: agent)
        let keeper = AgentConnection(path: AgentSocket.path(of: build))
        let readiness = DaemonReadiness(jobs: jobs, daemon: daemon, agent: keeper, place: place, agentNumber: number)

        if number == nil {
            Logger(subsystem: "com.secfolder.Hangar", category: "Daemon").error("The build number (CFBundleVersion) of Hangar Agent in the app cannot be read: its daemon never takes the catalog from another copy's")
        }
        let sessions = SessionSocket.folder(of: AgentSocket.path(of: build))
        let cleanup = DaemonCleanup(jobs: jobs, agent: keeper, current: agentBuild, holders: { ProgramProcesses.holders(inside: sessions) }) { socket in
            SessionDaemonConnection(path: socket)
        }

        return LocalSessionServices(
            launcher: SessionProcessLauncher(starter: NoSessionStarter(), build: build),
            daemon: readiness,
            cleanup: cleanup,
            agent: AgentChannel(path: AgentSocket.path(of: build))
        )
    }
}
