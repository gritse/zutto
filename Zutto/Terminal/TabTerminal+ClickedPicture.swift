//
//  TabTerminal+ClickedPicture.swift
//  Zutto
//

import AppKit
import SwiftTerm

// The pane's context menu offers "Copy Image" for a picture under the pointer. SwiftUI
// makes the menu and does not say where the click was, so a view overrides AppKit's
// methods for a click and hands them here before the menu opens.

extension TabTerminal {
    /// Whether a right-click may open the context menu. It is the program's while one reads
    /// the mouse, unless Shift is held.
    ///
    /// A program can ask for the clicks with Shift, too, which SwiftTerm does not tell. It
    /// gets such a click all the same, as SwiftTerm hands it on in place of opening the
    /// menu.
    func mayOpenContextMenu(with event: NSEvent) -> Bool {
        let readsMouse = allowMouseReporting && terminalInputStateSnapshot()?.mouseMode.sendButtonPress() == true

        return !readsMouse || event.modifierFlags.contains(.shift)
    }

    /// Opens the context menu with the picture under the pointer in it, if there is one.
    ///
    /// - Parameter openMenu: Hands the click on, which opens the menu and returns once it
    ///   is closed.
    func openContextMenu(with event: NSEvent, by openMenu: () -> Void) {
        let picture = kittyImage(at: convert(event.locationInWindow, from: nil))

        clickedPicture.hold(picture) {
            // SwiftUI opens the menu with the items it had last, and puts in what changed
            // a moment later, before the person's eyes. Laying the window out has it take
            // the change first.
            window?.contentView?.layoutSubtreeIfNeeded()

            openMenu()
        }
    }
}
