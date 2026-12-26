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
    /// while the view takes no drop (`takesDrops`), for a drag without a file or text,
    /// and for one whose source allows no copy, which the keys held during the drag can
    /// change.
    func dropOperation(for drag: any NSDraggingInfo) -> NSDragOperation {
        guard takesDrops,
              drag.draggingSourceOperationMask.contains(.copy),
              drag.draggingPasteboard.availableType(from: [.fileURL, .string]) != nil else {
            return []
        }

        return .copy
    }

    /// What a drop would do as the drag moves on, or rests, over the terminal, with the
    /// pointer that says so.
    ///
    /// macOS brings an app to the front when a drag from another one stays over it for a
    /// second or so, and the pointer loses its plus sign then, though a drop would still
    /// copy: AppKit sets the pointer only when the answer changes. So its own pointer for
    /// a copy is set again. AppKit takes it away once the drag leaves or the answer is
    /// another one.
    func dropOperationWhileOver(_ drag: any NSDraggingInfo) -> NSDragOperation {
        let operation = dropOperation(for: drag)

        if operation == .copy {
            NSCursor.dragCopy.set()
        }

        return operation
    }

    /// Pastes what was dropped, as ⌘V would, and takes the keyboard, so that the person
    /// types on where they dropped it. It does not bring Zutto to the front: macOS does
    /// that by itself when the drag stays over the window for a second or so.
    ///
    /// All that is needed of the drag's pasteboard is read here: it is the drop's only
    /// until this returns.
    ///
    /// - Parameter beep: What says that nothing was pasted; a test hands in its own.
    /// - Returns: Whether the drop was taken. One that is answered with a beep or a note
    ///   was. One the view does not take, as its tab began to wait or a sheet came while
    ///   the drag was over it, does nothing at all.
    func takeDrop(_ drag: any NSDraggingInfo, beep: () -> Void = { NSSound.beep() }) -> Bool {
        guard takesDrops else {
            return false
        }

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

    /// Zutto's part of ⌘V, for a view's `paste(_:)`, which hands it the clipboard.
    /// Returns `false`, and does nothing, when the clipboard's text is what is pasted.
    func takePaste(from pasteboard: NSPasteboard) -> Bool {
        pasteImagesOrFiles(from: pasteboard, for: .commandV)
    }

    /// Whether anything can be dropped here now. In a tab that waits for its machine
    /// what is pasted would be lost without a word. Behind a sheet ⌘V does not reach the
    /// terminal, and a drop would paste unseen and could move the focus to another pane
    /// while the sheet asks about this one.
    private var takesDrops: Bool {
        !refusesTyping && window?.attachedSheet == nil
    }

    /// The part of a paste that is Zutto's own, the same for ⌘V and a drop: images for
    /// the tab's machine are sent there, and other files pasted as their paths. Returns
    /// `false`, and does nothing, when the pasteboard has neither: then its text is
    /// what is pasted.
    ///
    /// - Parameter beep: What says that nothing was pasted; a test hands in its own.
    private func pasteImagesOrFiles(from pasteboard: NSPasteboard, for origin: ImagePasteOrigin, beep: () -> Void = { NSSound.beep() }) -> Bool {
        sendPastedImages(from: pasteboard, for: origin) || pasteFiles(from: pasteboard, beep: beep)
    }
}
