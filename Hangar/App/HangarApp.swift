import SwiftUI

/// The app with its window: what Hangar's program is. The daemon and the sessions on
/// this Mac are Hangar Agent's.
@main
struct HangarApp: App {
    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate

    init() {
        // #79's launch agent, which a Mac that ran that build may still have registered,
        // starts this program with `daemon` at login. That mode is Hangar Agent's now:
        // end at once and well, so that launchd does not start it again, and no window
        // opens behind the person's back.
        if CommandLine.arguments.dropFirst().first == "daemon" {
            exit(EXIT_SUCCESS)
        }

        TerminalKeyMonitor.install()
    }

    var body: some Scene {
        Window("Hangar", id: "main") {
            WindowView(store: appDelegate.store)
        }
        .commands {
            WorkspaceCommands()
        }
    }
}
