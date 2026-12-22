import SwiftUI

/// The app with its window: what Zutto's program is. The daemon and the sessions on
/// this Mac are Zutto Agent's.
@main
struct ZuttoApp: App {
    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate

    init() {
        // #79's launch agent, which a Mac that ran that build may still have registered,
        // starts this program with `daemon` at login. That mode is Zutto Agent's now:
        // end at once and well, so that launchd does not start it again, and no window
        // opens behind the person's back.
        if CommandLine.arguments.dropFirst().first == "daemon" {
            exit(EXIT_SUCCESS)
        }

        TerminalKeyMonitor.install()
    }

    var body: some Scene {
        Window("Zutto", id: "main") {
            WindowView(store: appDelegate.store)
                .frame(minWidth: WindowSizing.minimumContentSize.width, minHeight: WindowSizing.minimumContentSize.height)
        }
        // Only while the window has no frame to bring back: after that it opens at the
        // size it was left at, or at the config's (`window-width`, `window-height`).
        .defaultSize(WindowSizing.defaultSceneSize)
        .commands {
            WorkspaceCommands(app: appDelegate.store)
        }

        Settings {
            SettingsView(store: appDelegate.store)
        }
        // The scene would add a "Settings…" of its own beside the one whose key is the
        // config's.
        .commandsRemoved()
    }
}
