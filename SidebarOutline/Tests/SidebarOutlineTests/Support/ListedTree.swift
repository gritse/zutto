//
//  ListedTree.swift
//  SidebarOutlineTests
//

@testable import SidebarOutline

/// The simplest tree there is, which the steps of a diff are tried on: each parent's
/// children in an array, the root's under "". It checks what an outline would trip over:
/// an index past the end, an item that is not there or there already.
nonisolated struct ListedTree: Equatable {
    var children: [String: [String]] = [:]

    init(_ tree: OutlineTree<String>) {
        for parent in [nil] + tree.everything.map(Optional.some) where !tree.children(of: parent).isEmpty {
            children[parent ?? ""] = tree.children(of: parent)
        }
    }

    /// Takes one step, or says what is wrong with it.
    mutating func take(_ step: OutlineStep<String>) -> String? {
        switch step {
        case .remove(let id):
            guard pull(id) else {
                return "\(id) is not there to remove"
            }

            forget(id)

            return nil

        case .insert(let id, let index, let parent):
            guard !holds(id) else {
                return "\(id) is there already"
            }

            return put(id, at: index, under: parent)

        case .move(let id, let index, let parent):
            guard pull(id) else {
                return "\(id) is not there to move"
            }

            return put(id, at: index, under: parent)
        }
    }

    private func holds(_ id: String) -> Bool {
        children.values.contains { $0.contains(id) }
    }

    private mutating func pull(_ id: String) -> Bool {
        guard let parent = children.first(where: { $0.value.contains(id) })?.key else {
            return false
        }

        children[parent]?.removeAll { $0 == id }

        if children[parent]?.isEmpty == true {
            children[parent] = nil
        }

        return true
    }

    private mutating func put(_ id: String, at index: Int, under parent: String?) -> String? {
        if let parent, !holds(parent) {
            return "\(parent), to put \(id) under, is not in the outline"
        }

        var siblings = children[parent ?? ""] ?? []

        guard index <= siblings.count else {
            return "\(id) at \(index) of \(siblings.count)"
        }

        siblings.insert(id, at: index)
        children[parent ?? ""] = siblings

        return nil
    }

    private mutating func forget(_ id: String) {
        for child in children.removeValue(forKey: id) ?? [] {
            forget(child)
        }
    }
}
