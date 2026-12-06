import SwiftUI

/// The app with its window. It is started from `HangarMain`, and only when Hangar's
/// program was started to be the app.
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
