//
//  TabTerminal+ImagePaste.swift
//  Zutto
//

import AppKit

extension TabTerminal {
    /// Hands the images a paste would send to the tab's machine to the window, in
    /// place of a paste or of the key, when the tab sends images at all and what the
    /// paste came from and the pasteboard say so (`ImagePasteTrigger`). The window
    /// decides the rest, also whether ⌃V goes to the program after all. Returns whether
    /// it did: when not, nothing happened, and the key does what it always did. No
    /// picture is read here.
    func sendPastedImages(from pasteboard: NSPasteboard, for origin: ImagePasteOrigin) -> Bool {
        // A tab on this Mac, or with the setting off, does not even look.
        guard let imagesPasted, let trigger = ImagePasteTrigger.decide(origin, contents: pasteboard.imagePasteContents, onAnotherMachine: true) else {
            return false
        }

        imagesPasted(trigger, origin)

        return true
    }
}
