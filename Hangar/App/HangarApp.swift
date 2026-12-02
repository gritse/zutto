import SwiftUI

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
