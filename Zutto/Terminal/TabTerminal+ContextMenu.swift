//
//  TabTerminal+ContextMenu.swift
//  Zutto
//

import AppKit
import SwiftTerm

extension TabTerminal {
    /// Hands the key the Mac opens context menus with to the program, when it is Return
    /// with other keys: Claude Code takes ⌥↩ for a new line. ⌃↩ is what macOS has, and the
    /// person can choose another in System Settings, which goes on opening the menu.
    ///
    /// - Returns: Whether the program got it.
    func takesContextMenuKey(_ event: NSEvent) -> Bool {
        guard KeyStroke(event: event)?.key == .enter, !event.modifierFlags.contains(.command) else {
            return false
        }

        keyDown(with: event)

        return true
    }

    /// Opens the menu a right-click in the terminal opens (`PaneContextMenu`).
    ///
    /// Not at once: the menu waits for the person, and what asked for it has to end first,
    /// so that the other tabs go on meanwhile.
    func showContextMenu() {
        RunLoop.main.perform { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.window != nil else {
                    return
                }

                self.showContextMenuForSelection(nil)
            }
        }
    }
}
