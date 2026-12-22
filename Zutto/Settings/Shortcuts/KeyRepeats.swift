//
//  KeyRepeats.swift
//  Zutto
//

import AppKit

/// Keeps the repeats of a key that is held down from everything in the app until another
/// key is pressed. The keys that were just recorded are a menu item's at once, and holding
/// them would choose it, closing the settings window with keys recorded for Close Tab.
enum KeyRepeats {
    private static var monitor: Any?

    static func swallow() {
        guard monitor == nil else {
            return
        }

        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard !event.isARepeat else {
                return nil
            }

            stop()

            return event
        }
    }

    private static func stop() {
        monitor.map(NSEvent.removeMonitor)
        monitor = nil
    }
}
