//
//  Entry.swift
//  SidebarOutlineTests
//

@testable import SidebarOutline

/// An item of the tests: an id, and for some a badge.
nonisolated struct Entry: Identifiable, Hashable, Sendable {
    let id: String
    var badge: String?
}

/// A tree written short: `"a"` is a row, `"F" + ["a", "b"]` a folder that is expanded.
nonisolated struct Outline: ExpressibleByStringLiteral {
    var node: OutlineNode<Entry>

    init(stringLiteral name: String) {
        node = OutlineNode(Entry(id: name))
    }

    init(node: OutlineNode<Entry>) {
        self.node = node
    }

    static func + (name: Outline, children: [Outline]) -> Outline {
        folder(name, children, isExpanded: true)
    }

    /// A collapsed folder.
    static func - (name: Outline, children: [Outline]) -> Outline {
        folder(name, children, isExpanded: false)
    }

    private static func folder(_ name: Outline, _ children: [Outline], isExpanded: Bool) -> Outline {
        var node = name.node

        node.isExpandable = true
        node.isExpanded = isExpanded
        node.isSelectable = false
        node.togglesOnClick = true
        node.children = children.map(\.node)

        return Outline(node: node)
    }

    /// The same with a badge on its row.
    func badge(_ badge: String) -> Outline {
        var outline = self

        outline.node.item.badge = badge

        return outline
    }

    /// The header of a group.
    static func group(_ name: String, _ children: [Outline], isExpanded: Bool = true) -> Outline {
        var group = folder(Outline(stringLiteral: name), children, isExpanded: isExpanded)

        group.node.kind = .header
        group.node.isDraggable = false
        group.node.togglesOnClick = false

        return group
    }
}

nonisolated func nodes(_ outline: [Outline]) -> [OutlineNode<Entry>] {
    outline.map(\.node)
}

nonisolated func tree(_ outline: [Outline]) -> OutlineTree<String> {
    OutlineTree(nodes(outline))
}
