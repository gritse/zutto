//
//  AppTermination.swift
//  Hangar
//

import AppKit

/// Quits the app through `NSApplication`, and gives it the window's answer.
final class AppTermination: AppTerminating {
    func quit() {
        NSApp.terminate(nil)
    }

    func answer(_ shouldQuit: Bool) {
        NSApp.reply(toApplicationShouldTerminate: shouldQuit)
    }
}
