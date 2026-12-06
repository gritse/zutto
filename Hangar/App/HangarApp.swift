import SwiftUI

/// The app with its window: what Hangar's program is. The daemon and the sessions on
/// this Mac are Hangar Agent's.
@main
struct HangarApp: App {
    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate

    init() {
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
