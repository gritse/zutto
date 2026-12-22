//
//  OutlineTree+Places.swift
//  SidebarOutline
//

// Between a place, which names items, and how AppKit says it: an item and an index among
// its children.
nonisolated extension OutlineTree {
    /// The place of a child index under a parent, for a drag of some items. A dragged item
    /// is no item to go before, as it leaves: the next one that stays is.
    func place(at index: Int, under parent: ID?, dragging dragged: Set<ID>) -> OutlinePlace<ID> {
        let before = children(of: parent).dropFirst(index).first { !dragged.contains($0) }

        return .between(parent: parent, before: before)
    }

    /// The same place without a dragged item to go before, as it leaves: the next one that
    /// stays instead.
    func place(_ place: OutlinePlace<ID>, dragging dragged: Set<ID>) -> OutlinePlace<ID> {
        guard case .between(let parent, let before?) = place, dragged.contains(before) else {
            return place
        }

        return .between(parent: parent, before: sibling(after: before, skipping: dragged))
    }

    /// The child index of a place among the items as they are, the dragged ones too, or
    /// `nil` when what it names is not there any more.
    func index(before: ID?, under parent: ID?) -> Int? {
        if let parent, !contains(parent) {
            return nil
        }

        guard let before else {
            return children(of: parent).count
        }

        return children(of: parent).firstIndex(of: before)
    }

    /// Whether the place is one of the items or inside one of them, where they cannot go.
    func isPlace(_ place: OutlinePlace<ID>, inside items: Set<ID>) -> Bool {
        let target: ID? = switch place {
        case .on(let id): id
        case .between(let parent, _): parent
        }

        guard let target else {
            return false
        }

        return items.contains(target) || items.contains { isInside(target, $0) }
    }

    /// The items that are not under another one of them, in the order they are shown: what
    /// a drag of all of them moves.
    func topmost(of items: Set<ID>) -> [ID] {
        everything.filter { id in
            items.contains(id) && !items.contains { isInside(id, $0) }
        }
    }
}
