//
//  LocalSessionServices.swift
//  Hangar
//

import Foundation
import HangarRelay

/// The services for the sessions on this Mac, made in one place: what starts them,
/// what says who starts them, and what takes away the copies of Hangar Agent that are
/// of no use any more.
///
/// The live ones go through the daemon of this app's Hangar Agent, copied out of the
/// app and run as a launch agent, or the agent inside the app while the daemon cannot
/// be used.
///
/// A session outlives the app: a launch that hosts the unit tests reads the person's
/// own settings, and with sessions turned on there it would leave one behind at every
/// test run. So that launch is handed fakes: it starts no session, copies nothing,
/// removes nothing and asks `launchctl` nothing.
struct LocalSessionServices {
    let launcher: any SessionLaunching
    let daemon: any DaemonWatching
    let cleanup: any DaemonCleaning

    static func make() -> LocalSessionServices {
        guard !ProcessInfo.processInfo.isRunningTests else {
            return LocalSessionServices(launcher: FakeSessionLauncher(), daemon: FakeDaemonWatcher(), cleanup: FakeDaemonCleanup())
        }

        let build = SessionBuild.ofThisApp
        let agent = Bundle.main.bundlePath + "/" + DaemonProgram.bundleInApp
        let agents = DaemonPlace.agentsFolder(of: build)
        let agentBuild = ProgramBuild(bundle: agent)
        let place = agentBuild.map { DaemonPlace(build: build, agent: $0, agents: agents) }
        let jobs = SystemDaemonJobs(source: agent, build: build, agents: agents)
        let daemon = SessionDaemonConnection(path: place?.socket)
        let number = (Bundle(path: agent)?.object(forInfoDictionaryKey: kCFBundleVersionKey as String) as? String).flatMap { Int($0) }
        let readiness = DaemonReadiness(jobs: jobs, daemon: daemon, place: place, agentNumber: number ?? 0)
        let starter = DaemonSessionStarter(readiness: readiness, fallback: ProgramSessionStarter(program: .agentInThisApp))

        let cleanup = DaemonCleanup(jobs: jobs, current: agentBuild) { socket in
            SessionDaemonConnection(path: socket)
        }

        return LocalSessionServices(launcher: SessionProcessLauncher(starter: starter, build: build), daemon: readiness, cleanup: cleanup)
    }
}
