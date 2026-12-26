//
//  FakeDrag.swift
//  ZuttoTests
//

import AppKit

/// What AppKit tells a view of a drag, for one without a mouse, with a pasteboard of its
/// own, which `end()` lets go of.
final class FakeDrag: NSObject, NSDraggingInfo {
    let draggingPasteboard = NSPasteboard.withUniqueName()

    /// What the drag's source allows, with the keys that are held.
    var draggingSourceOperationMask: NSDragOperation

    let draggingSource: Any? = nil
    let draggingDestinationWindow: NSWindow? = nil
    let draggingLocation = NSPoint.zero
    let draggedImageLocation = NSPoint.zero
    let draggedImage: NSImage? = nil
    let draggingSequenceNumber = 1
    var draggingFormation = NSDraggingFormation.default
    var animatesToDestination = false
    var numberOfValidItemsForDrop = 1
    let springLoadingHighlight = NSSpringLoadingHighlight.none

    /// Finder allows all of these for a file.
    init(_ items: [NSPasteboardItem], allowing mask: NSDragOperation = [.copy, .link, .generic]) {
        draggingSourceOperationMask = mask

        super.init()

        draggingPasteboard.clearContents()
        draggingPasteboard.writeObjects(items)
    }

    func end() {
        draggingPasteboard.releaseGlobally()
    }

    func slideDraggedImage(to screenPoint: NSPoint) {}

    func enumerateDraggingItems(
        options: NSDraggingItemEnumerationOptions,
        for view: NSView?,
        classes: [AnyClass],
        searchOptions: [NSPasteboard.ReadingOptionKey: Any],
        using block: (NSDraggingItem, Int, UnsafeMutablePointer<ObjCBool>) -> Void
    ) {}

    func resetSpringLoading() {}
}
