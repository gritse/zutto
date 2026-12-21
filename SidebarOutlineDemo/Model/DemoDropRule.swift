//
//  DemoDropRule.swift
//  SidebarOutlineDemo
//

import SidebarOutline

/// Where a drag in the demo lands, close to Zutto's own rule: workspaces go anywhere in
/// their group, folders only among the items of the group.
nonisolated struct DemoDropRule: Sendable {
    typealias Tree = OutlineTree<DemoItem.ID>
    typealias Place = OutlinePlace<DemoItem.ID>

    /// The demo's groups, with what is in them.
    let items: [DemoNode]

    func place(for drop: OutlineDrop<DemoItem.ID>, in tree: Tree) -> Place? {
        guard let dragged = drop.dragged.first, let place = place(drop.proposal, of: drop, in: tree) else {
            return nil
        }

        // Only within the group.
        guard group(of: place, in: tree) == group(of: dragged, in: tree) else {
            return nil
        }

        return drop.dragged.contains { kind($0) == .folder } ? amongTheTop(place, of: drop, in: tree) : place
    }

    private func place(_ proposal: Place, of drop: OutlineDrop<DemoItem.ID>, in tree: Tree) -> Place? {
        switch proposal {
        case .on(let id) where kind(id) == .workspace:
            return beside(id, isBefore: drop.isInUpperHalf, dragging: drop.dragged, in: tree)

        case .on(let id) where kind(id) == .group:
            return tree.isExpanded(id) ? top(of: id, dragging: drop.dragged, in: tree) : nil

        case .on:
            return proposal

        case .between(let parent?, _) where !tree.isExpanded(parent):
            // Right under a collapsed folder, where what is dropped would be out of sight.
            return kind(parent) == .folder ? .on(parent) : nil

        case .between(nil, let before) where tree.children(of: nil).contains { kind($0) == .group }:
            // Between two groups is the end of the one above.
            let groups = tree.children(of: nil)
            let index = before.flatMap(groups.firstIndex) ?? groups.count

            return index == 0 ? nil : .between(parent: groups[index - 1], before: nil)

        case .between:
            return proposal
        }
    }

    /// Right below the top-level folder a place is inside of, for a folder, which goes in
    /// no other one.
    private func amongTheTop(_ place: Place, of drop: OutlineDrop<DemoItem.ID>, in tree: Tree) -> Place {
        switch place {
        case .on(let id):
            return beside(topmost(id, in: tree), isBefore: drop.isInUpperHalf && tree.parent(of: id) == topParent(in: tree, of: id), dragging: drop.dragged, in: tree)

        case .between(let parent?, _) where kind(parent) == .folder:
            return beside(topmost(parent, in: tree), isBefore: false, dragging: drop.dragged, in: tree)

        case .between:
            return place
        }
    }

    private func beside(_ id: DemoItem.ID, isBefore: Bool, dragging dragged: [DemoItem.ID], in tree: Tree) -> Place {
        let before = isBefore && !dragged.contains(id) ? id : tree.sibling(after: id, skipping: Set(dragged))

        return .between(parent: tree.parent(of: id), before: before)
    }

    private func top(of id: DemoItem.ID, dragging dragged: [DemoItem.ID], in tree: Tree) -> Place {
        .between(parent: id, before: tree.children(of: id).first { !dragged.contains($0) })
    }

    /// The item itself or the folder it is in, at any depth, that is in no other one.
    private func topmost(_ id: DemoItem.ID, in tree: Tree) -> DemoItem.ID {
        var current = id

        while let parent = tree.parent(of: current), kind(parent) == .folder {
            current = parent
        }

        return current
    }

    private func topParent(in tree: Tree, of id: DemoItem.ID) -> DemoItem.ID? {
        tree.parent(of: topmost(id, in: tree))
    }

    private func group(of place: Place, in tree: Tree) -> DemoItem.ID? {
        switch place {
        case .on(let id): group(of: id, in: tree)
        case .between(let parent, _): parent.flatMap { group(of: $0, in: tree) }
        }
    }

    /// The group an item is in, itself for a group, and `nil` where no headers are.
    private func group(of id: DemoItem.ID, in tree: Tree) -> DemoItem.ID? {
        let top = topmost(id, in: tree)
        let above = tree.parent(of: top) ?? top

        return kind(above) == .group ? above : nil
    }

    private func kind(_ id: DemoItem.ID) -> DemoItem.Kind? {
        items.node(id)?.item.kind
    }
}
