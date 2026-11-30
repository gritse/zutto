//
//  AppDelegate.swift
//  Hangar
//

import AppKit
import os

/// Handles what only the application object is told about: the request to quit, and the
/// window closing. It owns the store of the app's one window, which decides whether the
/// app quits at once or asks first.
final class AppDelegate: NSObject, NSApplicationDelegate {
    private static let logger = Logger(subsystem: "com.secfolder.Hangar", category: "App")

    let store: WorkspacesStore

    /// Decides where the app keeps its files, once, and hands the places to the services.
    /// Nothing above the services knows where they are.
    override init() {
        let locations = StorageLocations(environment: ProcessInfo.processInfo.environment)

        store = WorkspacesStore(
            sessions: TerminalSessions(),
            configLoader: FileConfigLoader(
                directory: locations.configDirectory,
                bundledThemes: Bundle.main.url(forResource: "GhosttyThemes", withExtension: "bundle")
            ),
            layoutStore: AppDelegate.makeLayoutStore(file: locations.layoutFile),
            layoutSaves: DelayedLayoutSave(),
            sounds: SystemSoundPlayer(),
            closeQuestions: CloseQuestionAlert(window: { AppDelegate.window }),
            ghosttyImporter: AppDelegate.makeGhosttyImporter(configDirectory: locations.configDirectory),
            claudeSessions: AppDelegate.makeClaudeSessionListing()
        )

        super.init()

        store.quit = {
            NSApp.terminate(nil)
        }

        store.answerQuit = { shouldQuit in
            NSApp.reply(toApplicationShouldTerminate: shouldQuit)
        }

        if locations != .standard {
            let folder = locations.configDirectory.path

            Self.logger.notice("HANGAR_HOME is set: the config and the layout are kept in \(folder, privacy: .public)")
        }
    }

    /// The app's one window, while it has one: what a close question is a sheet on.
    private static var window: NSWindow? {
        NSApp.windows.first { $0.canBecomeMain && !($0 is NSPanel) }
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

    /// Hangar never runs without its window: closing the window quits the app.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    /// Passes the request to quit on to the store and answers what the store decided: the
    /// app quits, or it waits for the person's answer to "Quit Hangar?", or it carries on.
    /// `send` runs the reducer before it returns, so the decision is in the state right after.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        store.send(.quitRequested(isSystemShutdown: NSAppleEventManager.shared().isHandlingSystemShutdown))

        switch store.state.quitReply {
        case .now: return .terminateNow
        case .later: return .terminateLater
        case .cancel: return .terminateCancel
        }
    }

    /// The layout is saved a moment after it changes. Quitting saves it once more, at
    /// once, with the directory every shell is in, and then stops the saving.
    func applicationWillTerminate(_ notification: Notification) {
        store.send(.appWillQuit)
    }
}
