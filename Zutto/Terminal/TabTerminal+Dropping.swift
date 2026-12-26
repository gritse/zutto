//
//  TabTerminal+Dropping.swift
//  Zutto
//

import AppKit
import SwiftTerm

// What is dropped onto a terminal is pasted: a drop is ⌘V with what was dragged in place
// of the clipboard, as in Ghostty. A view overrides AppKit's methods for a drag and
// hands them here.

extension TabTerminal {
    /// Has AppKit tell the view of a drag that carries files or text. Of any other, a
    /// tab dragged from the strip or a workspace, the view hears nothing.
    func registerForDrops() {
        registerForDraggedTypes([.fileURL, .string])
    }

    /// What a drop here would do: copy, which gives the pointer its plus sign. Nothing
    /// for a drag without a file or text, and for one whose source allows no copy, which
    /// the keys held during the drag can change.
    func dropOperation(for drag: any NSDraggingInfo) -> NSDragOperation {
        guard drag.draggingSourceOperationMask.contains(.copy),
              drag.draggingPasteboard.availableType(from: [.fileURL, .string]) != nil else {
            return []
        }

        return .copy
    }

    /// Pastes what was dropped, as ⌘V would, and takes the keyboard, so that the person
    /// types on where they dropped it. The app the drag came from stays in front.
    ///
    /// All that is needed of the drag's pasteboard is read here: it is the drop's only
    /// until this returns.
    ///
    /// - Parameter beep: What says that nothing was pasted; a test hands in its own.
    /// - Returns: Whether the drop was taken. One that is answered with a beep or a note
    ///   was.
    func takeDrop(_ drag: any NSDraggingInfo, beep: () -> Void = { NSSound.beep() }) -> Bool {
        let pasteboard = drag.draggingPasteboard

        if !pasteImagesOrFiles(from: pasteboard, for: .drop, beep: beep) {
            guard let text = pasteboard.string(forType: .string), !text.isEmpty else {
                return false
            }

            pasteText(text)
        }

        window?.makeFirstResponder(self)

        return true
    }

    /// The part of a paste that is Zutto's own, the same for ⌘V and a drop: images for
    /// the tab's machine are sent there, and other files pasted as their paths. Returns
    /// `false`, and does nothing, when the pasteboard has neither: then its text is
    /// what is pasted.
    ///
    /// - Parameter beep: What says that nothing was pasted; a test hands in its own.
    func pasteImagesOrFiles(from pasteboard: NSPasteboard, for origin: ImagePasteOrigin, beep: () -> Void = { NSSound.beep() }) -> Bool {
        sendPastedImages(from: pasteboard, for: origin) || pasteFiles(from: pasteboard, beep: beep)
    }
}
