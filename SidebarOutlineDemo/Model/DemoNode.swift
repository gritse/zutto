//
//  DemoNode.swift
//  SidebarOutlineDemo
//

/// An item of the demo with what is under it.
nonisolated struct DemoNode: Identifiable, Equatable, Sendable {
    var item: DemoItem
    var isExpanded = true
    var children: [DemoNode] = []

    var id: DemoItem.ID { item.id }

    /// The node written short, for the tests: `mac(w1 A(w2) B())`, a collapsed one with
    /// a `-` before its parenthesis.
    var summary: String {
        guard item.kind != .workspace else {
            return id
        }

        return id + (isExpanded ? "" : "-") + "(" + children.map(\.summary).joined(separator: " ") + ")"
    }
}

nonisolated extension Array where Element == DemoNode {
    /// Changes the node with that id, wherever it is.
    mutating func change(_ id: DemoItem.ID, _ change: (inout DemoNode) -> Void) {
        for index in indices {
            if self[index].id == id {
                change(&self[index])

                return
            }

            self[index].children.change(id, change)
        }
    }

    /// Takes the node with that id out, with what is under it.
    mutating func take(_ id: DemoItem.ID) -> DemoNode? {
        if let index = firstIndex(where: { $0.id == id }) {
            return remove(at: index)
        }

        for index in indices {
            if let node = self[index].children.take(id) {
                return node
            }
        }

        return nil
    }

    /// The lowest workspace.
    var lastWorkspace: DemoItem.ID? {
        for node in reversed() {
            if let id = node.item.kind == .workspace ? node.id : node.children.lastWorkspace {
                return id
            }
        }

        return nil
    }

    func node(_ id: DemoItem.ID) -> DemoNode? {
        for node in self {
            if let found = node.id == id ? node : node.children.node(id) {
                return found
            }
        }

        return nil
    }
}
