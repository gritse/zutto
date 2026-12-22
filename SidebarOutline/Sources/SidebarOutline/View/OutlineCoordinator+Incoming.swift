//
//  OutlineCoordinator+Incoming.swift
//  SidebarOutline
//

import AppKit

// Drops of what is dragged from elsewhere, onto a row and never between two. AppKit draws
// the row's highlight, and expands a collapsed folder the drag rests on.
extension OutlineCoordinator {
    func validateIncoming(_ info: any NSDraggingInfo) -> NSDragOperation {
        guard let box = target(of: info) else {
            return []
        }

        outline.dropLevel = nil
        outline.setDropItem(box, dropChildIndex: NSOutlineViewDropOnItemIndex)

        return info.draggingSourceOperationMask.contains(.move) ? .move : .copy
    }

    func acceptIncoming(_ info: any NSDraggingInfo) -> Bool {
        guard let incoming = actions.incoming, let box = target(of: info) else {
            return false
        }

        let dropped = (info.draggingPasteboard.pasteboardItems ?? []).compactMap { $0.data(forType: incoming.type) }

        guard !dropped.isEmpty else {
            return false
        }

        incoming.perform(dropped, box.id)

        return true
    }

    /// The item of the row under the pointer, if it takes what is dragged.
    private func target(of info: any NSDraggingInfo) -> Box? {
        guard
            let incoming = actions.incoming,
            info.draggingPasteboard.availableType(from: [incoming.type]) != nil,
            let box = box(outline.item(atRow: outline.row(at: outline.convert(info.draggingLocation, from: nil)))),
            incoming.isTaken(box.id)
        else {
            return nil
        }

        return box
    }
}
