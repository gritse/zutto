//
//  AppDelegate.swift
//  Zutto
//

import AppKit
import os

/// Handles what only the application object is told about: the request to quit, and the
/// window closing. It owns the store of the app's one window, which decides whether the
/// app quits at once or asks first.
final class AppDelegate: NSObject, NSApplicationDelegate {
    private static let logger = Logger(subsystem: "com.secfolder.Zutto", category: "App")

    let store: WorkspacesStore

    /// What quits the app for the store, and tells the app what the store answered.
    private let termination: AppTermination

    /// What says that About Zutto or another window that is not ours is in front.
    private var otherWindows: OtherWindowWatch?

    /// What has `zutto reload` read the config again.
    private var reloadRequests: ConfigReloadRequests?

    /// Decides where the app keeps its files, once, and hands the places to the services.
    /// Nothing above the services knows where they are.
    override init() {
        let locations = StorageLocations(environment: ProcessInfo.processInfo.environment)
        let termination = AppTermination()
        let remote = AppDelegate.makeRemote()
        let local = LocalSessionServices.make()

        self.termination = termination

        store = WorkspacesStore(
            sessions: TerminalSessions(
                launcher: local.launcher,
                remote: remote.launcher,
                shellScriptsFolder: AppDelegate.shellScriptsFolder(in: locations)
            ),
            configLoader: FileConfigLoader(
                directory: locations.configDirectory,
                bundledThemes: Bundle.main.url(forResource: "GhosttyThemes", withExtension: "bundle")
            ),
            layoutStore: AppDelegate.makeLayoutStore(file: locations.layoutFile),
            layoutSaves: DelayedLayoutSave(),
            recentDirectories: AppDelegate.makeRecentDirectoriesStore(file: locations.recentDirectoriesFile),
            presence: SystemUserPresence(),
            sounds: SystemSoundPlayer(),
            closeQuestions: CloseQuestionAlert(window: { AppDelegate.window }),
            app: termination,
            ghosttyImporter: AppDelegate.makeGhosttyImporter(configDirectory: locations.configDirectory),
            claudeSkillInstaller: AppDelegate.makeClaudeSkillInstaller(),
            zuttoHome: locations.home,
            claudeSessions: AppDelegate.makeClaudeSessionListing(),
            remoteMachinesLoader: AppDelegate.makeRemoteMachinesLoader(directory: locations.configDirectory),
            remoteConnections: remote.connections,
            daemon: local.daemon,
            daemonCleanup: local.cleanup,
            agent: local.agent,
            remoteAgents: remote.agent,
            updates: AppDelegate.makeUpdates()
        )

        super.init()

        TerminalKeyMonitor.install { [store] in store.perform($0) }
        otherWindows = OtherWindowWatch { [store] in store.send(.otherWindowInFront($0)) }

        // The tests' host listens to no other program, and writes nothing into
        // Application Support.
        if !ProcessInfo.processInfo.isRunningTests {
            ToolLink.pointAtThisApp()

            let requests = ConfigReloadRequests(folder: locations.configDirectory, center: DistributedConfigReloadCenter()) { [store] in
                store.send(.config(.reloadRequested))
            }

            requests.start()
            reloadRequests = requests
        }

        if locations != .standard {
            let folder = locations.configDirectory.path

            Self.logger.notice("ZUTTO_HOME is set: the config and the layout are kept in \(folder, privacy: .public)")
        }
    }

    /// The app's one window, while it has one: what a close question is a sheet on.
    private static var window: NSWindow? {
        appWindow(among: NSApp.windows)
    }

    /// Zutto's own window among the app's windows: the one whose delegate is the
    /// `WindowCloseGuard`, which `WindowCloseGuardView` puts on that window alone.
    /// Sparkle's update window can become main too, and the list has no order.
    static func appWindow(among windows: [NSWindow]) -> NSWindow? {
        windows.first { $0.delegate is WindowCloseGuard }
    }

    /// Zutto never runs without its window: closing the window quits the app.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    /// Passes the request to quit on to the store. The store's answer reaches the app
    /// through `termination`: the app quits, or it carries on, or it waits for the
    /// person's answer to "Quit Zutto?". The state is not read for it.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let isSystemShutdown = NSAppleEventManager.shared().isHandlingSystemShutdown

        return termination.shouldTerminate {
            store.send(.closing(.quitRequested(isSystemShutdown: isSystemShutdown)))
        }
    }

    /// The layout is saved a moment after it changes. Quitting saves it once more, at
    /// once, with the directory every shell is in, and then stops the saving. The
    /// shared connections to machines end with it.
    func applicationWillTerminate(_ notification: Notification) {
        store.send(.appWillQuit)
    }
}
