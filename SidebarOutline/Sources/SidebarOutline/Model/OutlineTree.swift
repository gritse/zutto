//
//  OutlineTree.swift
//  SidebarOutline
//

/// Which items are shown, by their ids: what is under what, in which order, and what is
/// expanded. What decides where a drop lands looks things up in it.
public nonisolated struct OutlineTree<ID: Hashable & Sendable>: Equatable, Sendable {
    /// The items under each item, and under the root (`nil`). An item with nothing under
    /// it is not a key.
    private var childrenByParent: [ID?: [ID]] = [:]

    /// What each item is under. An item at the root has `.some(nil)`: it is known.
    private var parents: [ID: ID?] = [:]

    private var expanded: Set<ID> = []

    public init() {}

    /// The tree of some nodes. An id that comes twice counts where it comes first.
    public init<Item: Identifiable>(_ nodes: [OutlineNode<Item>]) where Item.ID == ID {
        add(nodes, under: nil)
    }

    public func contains(_ id: ID) -> Bool {
        parents[id] != nil
    }

    /// What the item is under, or `nil` when it is at the root or not here.
    public func parent(of id: ID) -> ID? {
        parents[id] ?? nil
    }

    /// The items under an item, or at the root for `nil`.
    public func children(of id: ID?) -> [ID] {
        childrenByParent[id] ?? []
    }

    public func isExpanded(_ id: ID) -> Bool {
        expanded.contains(id)
    }

    /// Whether the item is somewhere under the other one, at any depth.
    public func isInside(_ id: ID, _ ancestor: ID) -> Bool {
        var current = parent(of: id)

        while let item = current {
            if item == ancestor {
                return true
            }

            current = parent(of: item)
        }

        return false
    }

    /// The next item under the same parent that is not one of `skipped`, or `nil` when
    /// there is none.
    public func sibling(after id: ID, skipping skipped: Set<ID> = []) -> ID? {
        let siblings = children(of: parent(of: id))

        guard let place = siblings.firstIndex(of: id) else {
            return nil
        }

        return siblings[(place + 1)...].first { !skipped.contains($0) }
    }

    private mutating func add<Item: Identifiable>(_ nodes: [OutlineNode<Item>], under parent: ID?) where Item.ID == ID {
        for node in nodes where !contains(node.item.id) {
            insert(node.item.id, at: children(of: parent).count, under: parent)

            if node.isExpanded {
                expanded.insert(node.item.id)
            }

            add(node.children, under: node.item.id)
        }
    }
}

// How the outline's changes are worked out on it (`OutlineDiff`), one at a time.
nonisolated extension OutlineTree {
    /// Every item, those above before those under them.
    var everything: [ID] {
        children(of: nil).flatMap { [$0] + everything(under: $0) }
    }

    func everything(under id: ID) -> [ID] {
        children(of: id).flatMap { [$0] + everything(under: $0) }
    }

    mutating func insert(_ id: ID, at index: Int, under parent: ID?) {
        childrenByParent[parent, default: []].insert(id, at: index)
        parents[id] = .some(parent)
    }

    /// Takes an item away, and what is under it.
    mutating func remove(_ id: ID) {
        for item in everything(under: id) {
            forget(item)
        }

        detach(id)
        forget(id)
    }

    /// Puts an item somewhere else, with what is under it. `index` counts once the item
    /// is taken out.
    mutating func move(_ id: ID, to index: Int, under parent: ID?) {
        detach(id)
        insert(id, at: index, under: parent)
    }

    mutating func setExpanded(_ id: ID, _ isExpanded: Bool) {
        if isExpanded {
            expanded.insert(id)
        } else {
            expanded.remove(id)
        }
    }

    private mutating func detach(_ id: ID) {
        let parent = parent(of: id)

        childrenByParent[parent]?.removeAll { $0 == id }

        if childrenByParent[parent]?.isEmpty == true {
            childrenByParent[parent] = nil
        }
    }

    private mutating func forget(_ id: ID) {
        childrenByParent[id] = nil
        parents[id] = nil
        expanded.remove(id)
    }
}
