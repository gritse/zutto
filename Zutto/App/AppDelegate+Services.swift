//
//  AppDelegate+Services.swift
//  Zutto
//

import Foundation
import ZuttoRelay

// The services the app hands its window's store, decided in one place: the live ones,
// and for a launch that hosts the unit tests the ones that start nothing, read nothing
// of the person's and ask the system nothing. Those of the sessions on this Mac are
// made by `LocalSessionServices`, beside the daemon they go through.

extension AppDelegate {
    /// What reaches the machines in the list: what starts the sessions behind the tabs
    /// there, what keeps the connections to them, and what makes the connection to a
    /// Mac's agent, which the three share with one `ssh`.
    ///
    /// A launch that hosts the unit tests reads the person's own settings, and with
    /// machines listed there it would connect to them at every test run. So that
    /// launch runs no `ssh`.
    static func makeRemote() -> RemoteServices {
        guard !ProcessInfo.processInfo.isRunningTests else {
            return RemoteServices(launcher: FakeRemoteSessionLauncher(), connections: FakeRemoteConnections()) { _ in FakeAgentChannel() }
        }

        let ssh = SystemSSH()
        let connections = SSHConnections(ssh: ssh)

        return RemoteServices(launcher: RemoteSessionLauncher(ssh: ssh, connections: connections), connections: connections) { machine in
            RemoteAgentChannel(machine: machine, ssh: ssh, connections: connections, commands: SSHCommandLine(for: machine), build: .ofThisApp)
        }
    }

    /// Where the layout is kept between launches. Unit tests launch this app as their
    /// host, and that launch must neither bring back nor overwrite the person's layout.
    static func makeLayoutStore(file: URL) -> any LayoutStoring {
        ProcessInfo.processInfo.isRunningTests ? InMemoryLayoutStore() : FileLayoutStore(file: file)
    }

    /// Where the directories the person worked in lately are kept between launches. A
    /// launch that hosts the unit tests neither reads nor changes the person's.
    static func makeRecentDirectoriesStore(file: URL) -> any RecentDirectoriesStoring {
        ProcessInfo.processInfo.isRunningTests ? InMemoryRecentDirectoriesStore() : FileRecentDirectoriesStore(file: file)
    }

    /// Where the scripts of the shell integration are written for the shells of the old
    /// view, which the app starts itself. A launch that hosts the unit tests writes none.
    static func shellScriptsFolder(in locations: StorageLocations) -> String? {
        ProcessInfo.processInfo.isRunningTests ? nil : locations.shellScriptsFolder.path
    }

    /// What copies the person's Ghostty settings. A launch that hosts the unit tests must
    /// neither ask about them nor copy them.
    static func makeGhosttyImporter(configDirectory: URL) -> any GhosttyConfigImporting {
        guard !ProcessInfo.processInfo.isRunningTests else {
            return FakeGhosttyConfigImporter()
        }

        return GhosttyConfigImporter(
            zuttoDirectory: configDirectory,
            ghostty: GhosttyConfigFiles(home: FileManager.default.homeDirectoryForCurrentUser),
            defaults: .standard
        )
    }

    /// What writes Zutto's skill for Claude Code. A launch that hosts the unit tests
    /// neither offers it nor writes it.
    static func makeClaudeSkillInstaller() -> any ClaudeSkillInstalling {
        guard !ProcessInfo.processInfo.isRunningTests else {
            return FakeClaudeSkillInstaller()
        }

        return ClaudeSkillInstaller(
            environment: ProcessInfo.processInfo.environment,
            home: FileManager.default.homeDirectoryForCurrentUser,
            defaults: .standard
        )
    }

    /// What asks Claude Code for its sessions. A launch that hosts the unit tests starts
    /// without a saved layout every time, and must not run Claude Code to offer an import.
    static func makeClaudeSessionListing() -> any ClaudeSessionListing {
        ProcessInfo.processInfo.isRunningTests ? FakeClaudeSessionListing() : ClaudeAgentsListing()
    }

    /// What looks for a new version of the app and installs it. A launch that hosts the
    /// unit tests makes no updater and asks no network.
    static func makeUpdates() -> any AppUpdating {
        ProcessInfo.processInfo.isRunningTests ? FakeAppUpdates() : SparkleUpdates()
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
