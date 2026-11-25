//
//  AppDelegate.swift
//  Hangar
//

import AppKit

/// Handles what only the application object is told about: the request to quit, and the
/// window closing. It owns the store of the app's one window, so it can ask what is
/// still running before the app quits.
final class AppDelegate: NSObject, NSApplicationDelegate {
    let store = WorkspacesStore(layoutStore: AppDelegate.makeLayoutStore())

    override init() {
        super.init()

        store.quit = {
            NSApp.terminate(nil)
        }
    }

    /// Where the layout is kept between launches. Unit tests launch this app as their
    /// host, and that launch must neither bring back nor overwrite the person's layout.
    private static func makeLayoutStore() -> any LayoutStoring {
        ProcessInfo.processInfo.isRunningTests ? InMemoryLayoutStore() : FileLayoutStore()
    }

    /// Hangar never runs without its window: closing the window quits the app.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    /// Asks before quitting while something is still running in any tab.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let processNames = store.runningProcessNames

        guard !processNames.isEmpty else {
            return .terminateNow
        }

        let processes = processNames.formatted(.list(type: .and))
        let alert = NSAlert()

        alert.messageText = String(localized: "Quit Hangar?")
        alert.informativeText = String(localized: "Quitting will end what is running: \(processes).")
        alert.addButton(withTitle: String(localized: "Quit"))
        alert.addButton(withTitle: String(localized: "Cancel"))

        return alert.runModal() == .alertFirstButtonReturn ? .terminateNow : .terminateCancel
    }

    /// The layout is saved as it changes. Quitting saves it once more, with the
    /// directory every shell is in, and then stops the saving.
    func applicationWillTerminate(_ notification: Notification) {
        store.send(.appWillQuit)
    }
}
