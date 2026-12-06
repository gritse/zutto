//
//  AppDelegate.swift
//  Hangar
//

import AppKit
import os
import HangarRelay

/// Handles what only the application object is told about: the request to quit, and the
/// window closing. It owns the store of the app's one window, which decides whether the
/// app quits at once or asks first.
final class AppDelegate: NSObject, NSApplicationDelegate {
    private static let logger = Logger(subsystem: "com.secfolder.Hangar", category: "App")

    let store: WorkspacesStore

    /// What quits the app for the store, and tells the app what the store answered.
    private let termination: AppTermination

    /// Decides where the app keeps its files, once, and hands the places to the services.
    /// Nothing above the services knows where they are.
    override init() {
        let locations = StorageLocations(environment: ProcessInfo.processInfo.environment)
        let termination = AppTermination()
        let remote = AppDelegate.makeRemote()

        self.termination = termination

        store = WorkspacesStore(
            sessions: TerminalSessions(
                launcher: remote.local,
                remote: remote.launcher,
                localNetwork: AppDelegate.makeLocalNetworkPrompt()
            ),
            configLoader: FileConfigLoader(
                directory: locations.configDirectory,
                bundledThemes: Bundle.main.url(forResource: "GhosttyThemes", withExtension: "bundle")
            ),
            layoutStore: AppDelegate.makeLayoutStore(file: locations.layoutFile),
            layoutSaves: DelayedLayoutSave(),
            sounds: SystemSoundPlayer(),
            closeQuestions: CloseQuestionAlert(window: { AppDelegate.window }),
            app: termination,
            ghosttyImporter: AppDelegate.makeGhosttyImporter(configDirectory: locations.configDirectory),
            claudeSessions: AppDelegate.makeClaudeSessionListing(),
            remoteMachinesLoader: AppDelegate.makeRemoteMachinesLoader(directory: locations.configDirectory),
            remoteConnections: remote.connections,
            daemon: remote.daemon
        )

        super.init()

        if locations != .standard {
            let folder = locations.configDirectory.path

            Self.logger.notice("HANGAR_HOME is set: the config and the layout are kept in \(folder, privacy: .public)")
        }
    }

    /// The app's one window, while it has one: what a close question is a sheet on.
    private static var window: NSWindow? {
        NSApp.windows.first { $0.canBecomeMain && !($0 is NSPanel) }
    }

    /// What starts the sessions behind the tabs, on this Mac and on other machines,
    /// what keeps the connections to those machines, which the two that reach a
    /// machine share with one `ssh`, and what says who starts the sessions here.
    ///
    /// A session of a tab outlives the app: a launch that hosts the unit tests reads
    /// the person's own settings, and with sessions turned on there it would leave
    /// one behind at every test run. So that launch starts none, runs no `ssh`, and
    /// asks the system nothing about a launch agent.
    static func makeRemote() -> (
        local: any SessionLaunching,
        launcher: any RemoteSessionLaunching,
        connections: any RemoteConnecting,
        daemon: any DaemonWatching
    ) {
        guard !ProcessInfo.processInfo.isRunningTests else {
            return (FakeSessionLauncher(), FakeRemoteSessionLauncher(), FakeRemoteConnections(), FakeDaemonWatcher())
        }

        let ssh = SystemSSH()
        let connections = SSHConnections(ssh: ssh)
        let starter = makeSessionStarter()
        let local = SessionProcessLauncher(starter: starter)

        return (local, RemoteSessionLauncher(ssh: ssh, connections: connections), connections, starter)
    }

    /// What has the sessions on this Mac started, and says who does: Hangar's
    /// daemon, which the system runs as a launch agent of this build, and the app's
    /// own program when the daemon cannot be used. Which build this app is, is read
    /// here, at launch: the file at the program's path can be another build's later.
    private static func makeSessionStarter() -> DaemonSessionStarter {
        let build = SessionBuild(bundleIdentifier: Bundle.main.bundleIdentifier)
        let program = SessionProgram.thisApp

        return DaemonSessionStarter(
            agent: SystemLaunchAgent(label: build.launchAgentLabel),
            daemon: SessionDaemonConnection(path: DaemonSocket.path(of: build)),
            fallback: ProgramSessionStarter(program: program),
            build: program.flatMap { ProgramBuild(executable: $0.executable) },
            executable: program?.executable
        )
    }

    /// What has the system ask about the local network when a session is first
    /// started. A launch that hosts the unit tests must raise no question of the
    /// system's.
    static func makeLocalNetworkPrompt() -> any LocalNetworkAsking {
        ProcessInfo.processInfo.isRunningTests ? FakeLocalNetworkPrompt() : BonjourLocalNetworkPrompt()
    }

    /// Where the layout is kept between launches. Unit tests launch this app as their
    /// host, and that launch must neither bring back nor overwrite the person's layout.
    private static func makeLayoutStore(file: URL) -> any LayoutStoring {
        ProcessInfo.processInfo.isRunningTests ? InMemoryLayoutStore() : FileLayoutStore(file: file)
    }

    /// What copies the person's Ghostty settings. A launch that hosts the unit tests must
    /// neither ask about them nor copy them.
    private static func makeGhosttyImporter(configDirectory: URL) -> any GhosttyConfigImporting {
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
    private static func makeClaudeSessionListing() -> any ClaudeSessionListing {
        ProcessInfo.processInfo.isRunningTests ? FakeClaudeSessionListing() : ClaudeAgentsListing()
    }

    /// What reads the remote machines the person listed. A launch that hosts the unit
    /// tests must not read the person's own list: once workspaces run on those machines,
    /// it would connect to them at every test run.
    private static func makeRemoteMachinesLoader(directory: URL) -> any RemoteMachinesLoading {
        guard !ProcessInfo.processInfo.isRunningTests else {
            return FakeRemoteMachinesLoader()
        }

        return FileRemoteMachinesLoader(directory: directory)
    }

    /// Hangar never runs without its window: closing the window quits the app.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    /// Passes the request to quit on to the store. The store's answer reaches the app
    /// through `termination`: the app quits, or it carries on, or it waits for the
    /// person's answer to "Quit Hangar?". The state is not read for it.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let isSystemShutdown = NSAppleEventManager.shared().isHandlingSystemShutdown

        return termination.shouldTerminate {
            store.send(.closing(.quitRequested(isSystemShutdown: isSystemShutdown)))
        }
    }

    /// The layout is saved a moment after it changes. Quitting saves it once more, at
    /// once, with the directory every shell is in, and then stops the saving.
    func applicationWillTerminate(_ notification: Notification) {
        store.send(.appWillQuit)
    }
}
