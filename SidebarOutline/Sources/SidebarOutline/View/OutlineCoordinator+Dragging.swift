//
//  OutlineCoordinator+Dragging.swift
//  SidebarOutline
//

import AppKit

// The drag of rows to another place. AppKit finds the place under the pointer, the level
// too; the rule says where that lands; and AppKit draws its line or its highlight there.
extension OutlineCoordinator {
    /// The item whose row the pointer is over, if any, and in which half of it.
    typealias Pointer = (over: ID?, isInUpperHalf: Bool)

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

    /// Whether a drag is of this outline's rows.
    func isOwn(_ info: any NSDraggingInfo) -> Bool {
        info.draggingSource as? NSOutlineView === outline
    }

    func dragBegan(_ items: [Any]) {
        dragged = tree.topmost(of: Set(items.compactMap { id(of: $0) }))
    }

    /// Forgets the drag, and shows what came meanwhile.
    func dragEnded() {
        dragged = []
        target = nil
        outline.dropLevel = nil
        outline.hideArrowsLeftBehind()
        showWhatWaited()
    }

    func validateDrop(_ info: any NSDraggingInfo, onto item: Any?, at index: Int) -> NSDragOperation {
        target = nil

        guard
            let place = place(onto: item, at: index),
            let answer = answer(to: place, dragging: dragged, at: pointer(of: info))
        else {
            return []
        }

        if answer == place, index != NSOutlineViewDropOnItemIndex {
            // AppKit's own place stays: beside a dragged row it is at the pointer, where
            // the one by the next row that stays is at the dragged row's other side.
            outline.dropLevel = outline.level(forItem: item)
        } else {
            point(at: answer)
        }

        target = answer

        return .move
    }

    /// Lets go of the items at the place that was shown last. It is asked about once more,
    /// with what came during the drag shown: an item or the place may be gone.
    func acceptDrop(_ info: any NSDraggingInfo) -> Bool {
        let items = dragged
        let pointer = pointer(of: info)

        guard let target else {
            return false
        }

        dragEnded()

        guard let answer = answer(to: target, dragging: items, at: pointer) else {
            return false
        }

        actions.move?.perform(items, answer)

        return true
    }

    /// Whether a drag of rows that rests on a collapsed item opens it: only one it may land
    /// in. The rule is asked, as another group, say, would stay open for nothing.
    func canOpen(_ item: Any) -> Bool {
        guard !dragged.isEmpty, let id = id(of: item) else {
            return true
        }

        switch answer(to: .on(id), dragging: dragged, at: (over: id, isInUpperHalf: false)) {
        case .on(let taker): return taker == id
        case .between(let parent, _): return parent == id
        case nil: return false
        }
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
    private func answer(to place: OutlinePlace<ID>, dragging items: [ID], at pointer: Pointer) -> OutlinePlace<ID>? {
        guard !items.isEmpty, items.allSatisfy(tree.contains), isThere(place), !tree.isPlace(place, inside: Set(items)) else {
            return nil
        }

        let over = pointer.over.flatMap { tree.contains($0) ? $0 : nil }
        let drop = OutlineDrop(dragged: items, proposal: place, over: over, isInUpperHalf: pointer.isInUpperHalf)

        guard let answer = actions.move?.rule(drop, tree), isThere(answer), !tree.isPlace(answer, inside: Set(items)) else {
            return nil
        }

        return tree.place(answer, dragging: Set(items))
    }

    private func isThere(_ place: OutlinePlace<ID>) -> Bool {
        switch place {
        case .on(let id): tree.contains(id)
        case .between(let parent, let before): tree.index(before: before, under: parent) != nil
        }
    }

    /// Has AppKit draw the drop at a place, wherever the pointer is.
    private func point(at place: OutlinePlace<ID>) {
        switch place {
        case .on(let id):
            outline.setDropItem(box(id), dropChildIndex: NSOutlineViewDropOnItemIndex)
            outline.dropLevel = nil

        case .between(let parent, let before):
            guard let index = tree.index(before: before, under: parent) else {
                return
            }

            let item = parent.flatMap(box)

            outline.setDropItem(item, dropChildIndex: index)
            outline.dropLevel = outline.level(forItem: item)
        }
    }

    private func pointer(of info: any NSDraggingInfo) -> Pointer {
        let point = outline.convert(info.draggingLocation, from: nil)
        let row = outline.row(at: point)

        guard row >= 0 else {
            return (over: nil, isInUpperHalf: false)
        }

        return (over: id(of: outline.item(atRow: row)), isInUpperHalf: point.y < outline.rect(ofRow: row).midY)
    }
}
