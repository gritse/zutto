//
//  RandomTree.swift
//  SidebarOutlineTests
//

@testable import SidebarOutline

nonisolated extension Array where Element == OutlineNode<Entry> {
    /// Some of twelve items, each at the root or under one that is there before it, so up
    /// to twelve levels deep, in any order.
    static func random(using generator: inout Seeded) -> [OutlineNode<Entry>] {
        let names = "abcdefghijkl".map(String.init).shuffled(using: &generator)
        let shown = names.prefix(Int.random(in: 0...names.count, using: &generator))
        var children: [String: [String]] = [:]
        var placed: [String] = [""]

        for name in shown {
            // The root more often than another one.
            let parent = Bool.random(using: &generator) ? "" : placed.randomElement(using: &generator) ?? ""
            let index = Int.random(in: 0...children[parent, default: []].count, using: &generator)

            children[parent, default: []].insert(name, at: index)
            placed.append(name)
        }

        var expanded: Set<String> = []

        for name in shown where Bool.random(using: &generator) {
            expanded.insert(name)
        }

        func nodes(under parent: String) -> [OutlineNode<Entry>] {
            children[parent, default: []].map { name in
                OutlineNode(
                    Entry(id: name),
                    isExpandable: true,
                    isExpanded: expanded.contains(name),
                    children: nodes(under: name)
                )
            }
        }

        return nodes(under: "")
    }
}
