//
//  OutlineCoordinator+Dragging.swift
//  SidebarOutline
//

import AppKit

// The drag of rows to another place. AppKit finds the place under the pointer, the level
// too; the rule says where that lands; and AppKit draws its line or its highlight there.
extension OutlineCoordinator {
    /// What a dragged row has on the pasteboard: only that it is one. `nil` for a row that
    /// is not dragged.
    func pasteboardItem(for item: Any) -> NSPasteboardWriting? {
        guard let move = actions.move, box(item)?.node.isDraggable == true else {
            return nil
        }

        let pasteboardItem = NSPasteboardItem()

        pasteboardItem.setData(Data(), forType: move.type)

        return pasteboardItem
    }

    func dragBegan(_ items: [Any]) {
        dragged = tree.topmost(of: Set(items.compactMap { id(of: $0) }))
    }

    func dragEnded() {
        dragged = []
        target = nil
    }

    func validateDrop(_ info: any NSDraggingInfo, onto item: Any?, at index: Int) -> NSDragOperation {
        target = nil

        guard
            info.draggingSource as? NSOutlineView === outline,
            let place = place(onto: item, at: index),
            let answer = answer(to: place, isInUpperHalf: isInUpperHalf(info)),
            point(at: answer)
        else {
            return []
        }

        target = answer

        return .move
    }

    /// Lets go of the items at the place that was shown last. It is asked about once more:
    /// the outline may have changed since.
    func acceptDrop(_ info: any NSDraggingInfo) -> Bool {
        guard let target, let answer = answer(to: target, isInUpperHalf: isInUpperHalf(info)) else {
            return false
        }

        actions.move?.perform(dragged, answer)

        return true
    }

    /// The place AppKit proposes, by the items it names.
    private func place(onto item: Any?, at index: Int) -> OutlinePlace<ID>? {
        guard index != NSOutlineViewDropOnItemIndex else {
            // On nothing is in the empty space below the rows.
            return id(of: item).map(OutlinePlace.on) ?? .between(parent: nil, before: nil)
        }

        return tree.place(at: index, under: id(of: item), dragging: Set(dragged))
    }

    /// Where a drop at a place lands, or `nil` where it cannot: what it names is gone, it
    /// is inside a dragged item, or the rule refuses.
    private func answer(to place: OutlinePlace<ID>, isInUpperHalf: Bool) -> OutlinePlace<ID>? {
        let items = dragged.filter(tree.contains)

        guard !items.isEmpty, items == dragged, isThere(place), !tree.isPlace(place, inside: Set(items)) else {
            return nil
        }

        let drop = OutlineDrop(dragged: items, proposal: place, isInUpperHalf: isInUpperHalf)

        guard let answer = actions.move?.rule(drop, tree), isThere(answer), !tree.isPlace(answer, inside: Set(items)) else {
            return nil
        }

        return answer
    }

    private func isThere(_ place: OutlinePlace<ID>) -> Bool {
        switch place {
        case .on(let id): tree.contains(id)
        case .between(let parent, let before): tree.index(before: before, under: parent) != nil
        }
    }

    /// Has AppKit draw the drop at a place, wherever the pointer is.
    private func point(at place: OutlinePlace<ID>) -> Bool {
        switch place {
        case .on(let id):
            outline.setDropItem(box(id), dropChildIndex: NSOutlineViewDropOnItemIndex)

        case .between(let parent, let before):
            guard let index = tree.index(before: before, under: parent) else {
                return false
            }

            outline.setDropItem(parent.flatMap(box), dropChildIndex: index)
        }

        return true
    }

    private func isInUpperHalf(_ info: any NSDraggingInfo) -> Bool {
        let point = outline.convert(info.draggingLocation, from: nil)
        let row = outline.row(at: point)

        return row >= 0 && point.y < outline.rect(ofRow: row).midY
    }
}
