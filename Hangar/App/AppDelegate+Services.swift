//
//  AppDelegate+Services.swift
//  Hangar
//

import Foundation
import HangarRelay

// The services the app hands its window's store, decided in one place: the live ones,
// and for a launch that hosts the unit tests the ones that start nothing, read nothing
// of the person's and ask the system nothing.

extension AppDelegate {
    /// What starts the sessions behind the tabs on other machines, and what keeps
    /// the connections to those machines, which the two share with one `ssh`.
    ///
    /// A launch that hosts the unit tests reads the person's own settings, and with
    /// machines listed there it would connect to them at every test run. So that
    /// launch runs no `ssh`.
    static func makeRemote() -> (launcher: any RemoteSessionLaunching, connections: any RemoteConnecting) {
        guard !ProcessInfo.processInfo.isRunningTests else {
            return (FakeRemoteSessionLauncher(), FakeRemoteConnections())
        }

        let ssh = SystemSSH()
        let connections = SSHConnections(ssh: ssh)

        return (RemoteSessionLauncher(ssh: ssh, connections: connections), connections)
    }

    /// What starts the sessions behind the tabs on this Mac, and what says who
    /// starts them: the daemon of this app's Hangar Agent, copied out of the app
    /// and run as a launch agent, or the agent inside the app while the daemon
    /// cannot be used. Copies of older agents that hold no session any more are
    /// taken away, at once, in the background.
    ///
    /// A session outlives the app: a launch that hosts the unit tests reads the
    /// person's own settings, and with sessions turned on there it would leave one
    /// behind at every test run. So that launch starts none, copies nothing and
    /// asks `launchctl` nothing.
    static func makeLocal() -> (launcher: any SessionLaunching, daemon: any DaemonWatching) {
        guard !ProcessInfo.processInfo.isRunningTests else {
            return (FakeSessionLauncher(), FakeDaemonWatcher())
        }

        let build = SessionBuild.ofThisApp
        let agent = Bundle.main.bundlePath + "/" + DaemonProgram.bundleInApp
        let agents = DaemonPlace.agentsFolder(of: build)
        let agentBuild = ProgramBuild(bundle: agent)
        let place = agentBuild.map { DaemonPlace(build: build, agent: $0, agents: agents) }
        let jobs = SystemDaemonJobs(source: agent, build: build, agents: agents)
        let daemon = SessionDaemonConnection(path: place?.socket ?? "")
        let readiness = DaemonReadiness(jobs: jobs, daemon: daemon, place: place)
        let cleanup = DaemonCleanup(jobs: jobs, current: agentBuild) { SessionDaemonConnection(path: $0) }
        let starter = DaemonSessionStarter(readiness: readiness, daemon: daemon, fallback: ProgramSessionStarter(program: .agentInThisApp))

        Task {
            await cleanup.run()
        }

        return (SessionProcessLauncher(starter: starter, build: build), readiness)
    }

    /// What has the system ask about the local network when a session is first
    /// started. A launch that hosts the unit tests must raise no question of the
    /// system's.
    static func makeLocalNetworkPrompt() -> any LocalNetworkAsking {
        ProcessInfo.processInfo.isRunningTests ? FakeLocalNetworkPrompt() : BonjourLocalNetworkPrompt()
    }

    /// Where the layout is kept between launches. Unit tests launch this app as their
    /// host, and that launch must neither bring back nor overwrite the person's layout.
    static func makeLayoutStore(file: URL) -> any LayoutStoring {
        ProcessInfo.processInfo.isRunningTests ? InMemoryLayoutStore() : FileLayoutStore(file: file)
    }

    /// What copies the person's Ghostty settings. A launch that hosts the unit tests must
    /// neither ask about them nor copy them.
    static func makeGhosttyImporter(configDirectory: URL) -> any GhosttyConfigImporting {
        guard !ProcessInfo.processInfo.isRunningTests else {
            return FakeGhosttyConfigImporter()
        }

        return GhosttyConfigImporter(
            hangarDirectory: configDirectory,
            ghostty: GhosttyConfigFiles(home: FileManager.default.homeDirectoryForCurrentUser),
            defaults: .standard
        )
    }

    /// What asks Claude Code for its sessions. A launch that hosts the unit tests starts
    /// without a saved layout every time, and must not run Claude Code to offer an import.
    static func makeClaudeSessionListing() -> any ClaudeSessionListing {
        ProcessInfo.processInfo.isRunningTests ? FakeClaudeSessionListing() : ClaudeAgentsListing()
    }

    /// What reads the remote machines the person listed. A launch that hosts the unit
    /// tests must not read the person's own list: once workspaces run on those machines,
    /// it would connect to them at every test run.
    static func makeRemoteMachinesLoader(directory: URL) -> any RemoteMachinesLoading {
        guard !ProcessInfo.processInfo.isRunningTests else {
            return FakeRemoteMachinesLoader()
        }

        return FileRemoteMachinesLoader(directory: directory)
    }
}
