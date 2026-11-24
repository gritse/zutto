//
//  AppDelegate.swift
//  Hangar
//

import AppKit

/// Handles what only the application object is told about: here, the request to quit.
final class AppDelegate: NSObject, NSApplicationDelegate {
    let openWindows = OpenWindows()

    /// Asks before quitting while something is still running in any window.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let processNames = openWindows.runningProcessNames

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
}
