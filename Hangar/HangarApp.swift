import SwiftUI

@main
struct HangarApp: App {
    init() {
        HangarTerminalView.installOptionKeyMonitor()
    }

    var body: some Scene {
        WindowGroup {
            WindowView()
        }
        .commands {
            WorkspaceCommands()
        }
    }
}
