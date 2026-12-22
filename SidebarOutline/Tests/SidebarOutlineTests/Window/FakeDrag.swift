//
//  FakeDrag.swift
//  SidebarOutlineTests
//

import AppKit

/// What AppKit is told of a drag, for one without a mouse. The outline finds the place
/// under the pointer from it as it does for a real one.
final class FakeDrag: NSObject, NSDraggingInfo {
    let draggingSource: Any?
    let draggingPasteboard: NSPasteboard
    let draggingDestinationWindow: NSWindow?

    var draggingLocation = NSPoint.zero
    var draggingSourceOperationMask = NSDragOperation.move
    var draggedImageLocation = NSPoint.zero
    var draggedImage: NSImage?
    var draggingSequenceNumber = 1
    var draggingFormation = NSDraggingFormation.default
    var animatesToDestination = false
    var numberOfValidItemsForDrop = 1
    var springLoadingHighlight = NSSpringLoadingHighlight.none

    /// From nothing for a drag that comes from another app.
    init(from source: NSView?, type: NSPasteboard.PasteboardType, data: Data = Data()) {
        draggingSource = source
        draggingDestinationWindow = source?.window
        draggingPasteboard = NSPasteboard(name: NSPasteboard.Name("SidebarOutlineTests"))
        draggingPasteboard.clearContents()
        draggingPasteboard.setData(data, forType: type)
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
