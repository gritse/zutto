//
//  BatchTests.swift
//  SidebarOutlineTests
//

import AppKit
import Testing
@testable import SidebarOutline

/// Several updates one after the other, as when another Zutto makes a folder and puts
/// many rows into it: each row then has its content and its arrow where they are in a list
/// that was made with the last of them.
struct BatchTests {
    /// A folder with more rows than are in sight.
    private static let long = "Long" + (0..<45).map { Outline(stringLiteral: "l\($0)") }

    /// The new folder is under the long one, out of sight, until that one goes into it too.
    @Test(arguments: [300.0, 700]) func rowsGoOneByOneIntoAFolderOutOfSight(height: CGFloat) async throws {
        let rows: [Outline] = ["w1", "A" + ["a1", "a2"], "w2", "B" + ["b1"], "w3", Self.long]
        let shown = ShownOutline([.group("mac", rows)], height: height)

        for count in 0...rows.count {
            shown.show([.group("mac", rows[count...] + ["New" + Array(rows[..<count])])])
        }

        try await expectPlacesOfANewList(shown, height: height)
    }

    /// With the change before still going on, or done.
    @Test(arguments: [false, true], [0, 1, 40]) func rowsGoIntoAFolderAboveThem(isLongExpanded: Bool, pause: Int) async throws {
        let long: Outline = isLongExpanded ? Self.long : "Long" - ["l0"]
        let rows: [Outline] = ["w1", "A" - ["a1", "a2"], "w2", "B" - ["b1"], "w3", "C" + [], "w4", long]
        let shown = ShownOutline([.group("mac", rows), .group("other", ["o"])], height: 600)

        for count in 0...rows.count {
            shown.show([.group("mac", ["New" + Array(rows[..<count])] + rows[count...]), .group("other", ["o"])])

            if pause > 0 {
                try await Task.sleep(for: .milliseconds(pause))
            }
        }

        try await expectPlacesOfANewList(shown, height: 600)
    }

    @Test(arguments: [1, 2, 3, 4] as [UInt64]) func randomBatches(seed: UInt64) async throws {
        var generator = Seeded(state: seed)
        let shown = ShownOutline([Self.long], height: 500)

        for _ in 0..<12 {
            for _ in 0..<Int.random(in: 1...6, using: &generator) {
                shown.show(Self.random(using: &generator))

                if Bool.random(using: &generator) {
                    try await Task.sleep(for: .milliseconds(1))
                }
            }

            shown.outline.scroll(NSPoint(x: 0, y: Int.random(in: 0...600, using: &generator)))
            try await expectPlacesOfANewList(shown, height: 500)
        }
    }

    /// A random tree with the long folder at the root or in one of its folders.
    private static func random(using generator: inout Seeded) -> [Outline] {
        var nodes = [OutlineNode<Entry>].random(using: &generator)
        let folder = nodes.indices.randomElement(using: &generator)

        if let folder, Bool.random(using: &generator) {
            nodes[folder].isExpanded = true
            nodes[folder].children.insert(long.node, at: 0)
        } else {
            nodes.insert(long.node, at: Int.random(in: 0...nodes.count, using: &generator))
        }

        return nodes.map(Outline.init(node:))
    }

    private func expectPlacesOfANewList(_ shown: ShownOutline, height: CGFloat) async throws {
        let new = ShownOutline(shown.nodes.map(Outline.init(node:)), height: height)

        new.outline.scroll(shown.outline.visibleRect.origin)
        new.window.layoutIfNeeded()
        // AppKit is done with the change at the next turn of the main thread.
        try await Task.sleep(for: .milliseconds(1))
        shown.window.layoutIfNeeded()

        #expect(shown.rows == new.rows)
        #expect(shown.places == new.places)
    }
}
