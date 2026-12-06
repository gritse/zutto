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
    /// starts them: Hangar's daemon, which the system runs as a launch agent of
    /// this build, or the app's own program while the daemon cannot be used.
    ///
    /// A session outlives the app: a launch that hosts the unit tests reads the
    /// person's own settings, and with sessions turned on there it would leave one
    /// behind at every test run. So that launch starts none, and asks the system
    /// nothing about a launch agent.
    ///
    /// Which build this app is, is read here, at launch: the file at the program's
    /// path can be another build's later.
    static func makeLocal() -> (launcher: any SessionLaunching, daemon: any DaemonWatching) {
        guard !ProcessInfo.processInfo.isRunningTests else {
            return (FakeSessionLauncher(), FakeDaemonWatcher())
        }

        let build = SessionBuild.ofThisApp
        let program = SessionProgram.thisApp
        let daemon = SessionDaemonConnection(path: build.daemonSocket)

        let readiness = DaemonReadiness(
            agent: SystemLaunchAgent(label: build.launchAgentLabel),
            daemon: daemon,
            build: program.flatMap { ProgramBuild(executable: $0.executable) },
            executable: program?.executable,
            files: SystemProgramFiles()
        )

        let starter = DaemonSessionStarter(readiness: readiness, daemon: daemon, fallback: ProgramSessionStarter(program: program))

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
