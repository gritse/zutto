import SwiftUI

@main
struct HangarApp: App {
    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate

    init() {
        HangarTerminalView.installOptionKeyMonitor()
    }

    var body: some Scene {
        WindowGroup {
            WindowView(openWindows: appDelegate.openWindows)
        }
        .commands {
            WorkspaceCommands()
        }
    }
}
