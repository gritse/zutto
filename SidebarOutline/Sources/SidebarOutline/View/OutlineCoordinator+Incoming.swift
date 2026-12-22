//
//  OutlineCoordinator+Incoming.swift
//  SidebarOutline
//

import AppKit

// Drops of what is dragged from elsewhere, onto a row and never between two. AppKit draws
// the row's highlight, and expands a collapsed folder the drag rests on.
extension OutlineCoordinator {
    func validateIncoming(_ info: any NSDraggingInfo) -> NSDragOperation {
        isVisited = true
        taker = nil

        guard let operation = operation(of: info), let box = target(of: info) else {
            return []
        }

        taker = box.id
        outline.dropLevel = nil
        outline.setDropItem(box, dropChildIndex: NSOutlineViewDropOnItemIndex)

        return operation
    }

    /// Hands what is dropped to the item whose row is highlighted, and to no other.
    func acceptIncoming(_ info: any NSDraggingInfo) -> Bool {
        guard let incoming = actions.incoming, let taker else {
            return false
        }

        let dropped = (info.draggingPasteboard.pasteboardItems ?? []).compactMap { item in
            incoming.type(among: item.types).flatMap(item.data)
        }

        visitEnded()

        // What came during the drag is shown now: the item may be gone, or take it no more.
        guard !dropped.isEmpty, box(taker) != nil, actions.incoming?.isTaken(taker) == true else {
            return false
        }

        incoming.perform(dropped, taker)

        return true
    }

    /// Has the drag gone from the outline, or been dropped, and shows what came meanwhile.
    func visitEnded() {
        isVisited = false
        taker = nil
        outline.hideArrowsLeftBehind()
        showWhatWaited()
    }

    /// What a drop would do, or `nil` for a drag that is not of this app or may do neither.
    /// What a second copy of the app drags is of the same type, and means nothing here.
    private func operation(of info: any NSDraggingInfo) -> NSDragOperation? {
        guard info.draggingSource != nil else {
            return nil
        }

        return [.move, .copy].first { info.draggingSourceOperationMask.contains($0) }
    }

    /// The item of the row under the pointer, if it takes what is dragged.
    private func target(of info: any NSDraggingInfo) -> Box? {
        guard
            let incoming = actions.incoming,
            incoming.type(among: info.draggingPasteboard.types) != nil,
            let box = box(outline.item(atRow: outline.row(at: outline.convert(info.draggingLocation, from: nil)))),
            incoming.isTaken(box.id)
        else {
            return nil
        }

        return box
    }
}
