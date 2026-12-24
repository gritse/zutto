//
//  SidebarRandomDropsTests.swift
//  ZuttoTests
//

import Foundation
import SidebarOutline
import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoProtocol
@testable import ZuttoRelay

/// Random drags in random sidebars, folders in folders too, from the rule's answer to the
/// sidebar after the drop: it is just as the line or the highlight showed, and nothing else
/// has moved. In every other seed a Mac in the list has a catalog of its own, with the ids
/// This Mac's has, so that the sidebar has groups, some of them collapsed.
struct SidebarRandomDropsTests {
    private typealias S = CatalogWindowSamples
    private typealias L = ListedMachineSamples
    private typealias Place = OutlinePlace<SidebarRowID>

    @Test(arguments: 0..<120)
    func aDropIsWhereItWasShown(seed: Int) {
        var random = Seeded(state: UInt64(seed))
        var landed = 0

        for _ in 0..<40 {
            var state = Self.window(hasGroups: !seed.isMultiple(of: 2), &random)
            let nodes = state.sidebarNodes
            let tree = OutlineTree(nodes)
            let rows = Self.rows(of: tree)
            let shown = rows.filter { row in !rows.contains { !tree.isExpanded($0) && tree.isInside(row, $0) } }
            let dragged = Array(shown.filter { !Self.isHeader($0) }.shuffled(using: &random).prefix([1, 1, 1, 2, 3].randomElement(using: &random) ?? 1))
            let drop = OutlineDrop(
                dragged: dragged,
                proposal: Self.place(in: tree, shown, &random),
                over: shown.randomElement(using: &random),
                isInUpperHalf: .random(using: &random)
            )
            let rule = state.sidebarDropRule

            guard let answer = rule.place(for: drop, in: tree) else {
                continue
            }

            let failure = Comment(rawValue: "seed \(seed): \(state.sidebarSections.map { WorkspacesState.outline($0.items) }), \(dragged) at \(drop.proposal), upper half \(drop.isInUpperHalf): \(answer)")

            landed += 1

            for half in [true, false] {
                #expect(rule.place(for: OutlineDrop(dragged: dragged, proposal: answer, over: drop.over, isInUpperHalf: half), in: tree) == answer, failure)
            }

            guard let place = SidebarPlace(answer) else {
                Issue.record(failure)
                continue
            }

            workspacesReduce(state: &state, action: .sidebarItemsMoved(dragged, to: place))

            #expect(Self.children(OutlineTree(state.sidebarNodes)) == Self.expected(dragged, at: answer, in: tree, rows), failure)
        }

        #expect(landed > 0)
    }

    /// What is under each row, and at the root, after the drop: the dragged ones taken out
    /// and put at the place, those that were there first.
    private static func expected(
        _ dragged: [SidebarRowID],
        at answer: Place,
        in tree: OutlineTree<SidebarRowID>,
        _ rows: [SidebarRowID]
    ) -> [SidebarRowID?: [SidebarRowID]] {
        let parent: SidebarRowID?
        let before: SidebarRowID?

        switch answer {
        case .on(let folder): (parent, before) = (folder, nil)
        case .between(let folder, let next): (parent, before) = (folder, next)
        }

        let listed = rows.filter(dragged.contains)
        let moving = listed.filter { tree.parent(of: $0) == parent } + listed.filter { tree.parent(of: $0) != parent }
        var children = children(tree).mapValues { $0.filter { !dragged.contains($0) } }
        var siblings = children[parent] ?? []

        siblings.insert(contentsOf: moving, at: before.flatMap(siblings.firstIndex) ?? siblings.endIndex)
        children[parent] = siblings

        return children.filter { !$0.value.isEmpty }
    }

    private static func children(_ tree: OutlineTree<SidebarRowID>) -> [SidebarRowID?: [SidebarRowID]] {
        let parents: [SidebarRowID?] = [nil] + rows(of: tree)
        let children = parents.map { ($0, tree.children(of: $0)) }

        return Dictionary(uniqueKeysWithValues: children.filter { !$0.1.isEmpty })
    }

    /// Every row, from the top down.
    private static func rows(of tree: OutlineTree<SidebarRowID>, under parent: SidebarRowID? = nil) -> [SidebarRowID] {
        tree.children(of: parent).flatMap { [$0] + rows(of: tree, under: $0) }
    }

    /// A place the pointer can be at: on a row that is shown, or among what is in one.
    private static func place(in tree: OutlineTree<SidebarRowID>, _ rows: [SidebarRowID], _ random: inout Seeded) -> Place {
        if Bool.random(using: &random), let row = rows.randomElement(using: &random) {
            return .on(row)
        }

        let parents = rows.filter { if case .workspace = $0 { false } else { true } }
        let parent = ([nil] + parents).randomElement(using: &random) ?? nil

        return .between(parent: parent, before: (tree.children(of: parent) + [nil]).randomElement(using: &random) ?? nil)
    }

    private static func isHeader(_ row: SidebarRowID) -> Bool {
        if case .section = row { true } else { false }
    }

    /// A window on a catalog of this Mac, and with groups on one of a Mac in the list, some
    /// folders and groups collapsed.
    private static func window(hasGroups: Bool, _ random: inout Seeded) -> WorkspacesState {
        var state = S.mirrored(catalog(&random))

        if hasGroups {
            state.remotes.machines = [L.work]
            state.catalog.machines[L.mac] = MachineCatalog(subscription: 1, asked: 1, seed: L.seed, build: .tests)
            workspacesReduce(state: &state, action: .catalog(.told(L.mac, .snapshot(catalog(&random)))))
            workspacesReduce(state: &state, action: .catalog(.replied(L.mac, .done(id: 1, revision: 3))))
            state.collapsedSections = Set(state.sidebarSections.map(\.id).filter { _ in Int.random(in: 0..<5, using: &random) == 0 })
        }

        state.collapsedFolders = Set(state.folders.map(\.id).filter { _ in Int.random(in: 0..<3, using: &random) == 0 })

        return state
    }

    /// Up to nine workspaces and folders, in any order and any of them in a folder.
    private static func catalog(_ random: inout Seeded) -> Catalog {
        var items: [CatalogItem] = []
        var folders: [String] = []

        for number in 1...Int.random(in: 2...9, using: &random) {
            let id = String(format: "7E0F1A2B-3C4D-4E5F-8A6B-%012d", number)
            let parent = Bool.random(using: &random) ? folders.randomElement(using: &random) : nil

            if Bool.random(using: &random) {
                items.append(.folder(CatalogFolder(id: id, name: "F\(number)", folder: parent)))
                folders.append(id)
            } else {
                items.append(.workspace(CatalogWorkspace(id: id, number: number, name: "\(number)", folder: parent)))
            }
        }

        var catalog = S.withFolders()

        catalog.sessions = []
        catalog.items = items.shuffled(using: &random)

        return catalog
    }
}
