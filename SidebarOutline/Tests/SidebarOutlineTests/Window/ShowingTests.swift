//
//  ShowingTests.swift
//  SidebarOutlineTests
//

import AppKit
import Testing
@testable import SidebarOutline

/// What the outline shows after it is handed other nodes.
struct ShowingTests {
    @Test func theRowsAreTheNodes() {
        let shown = ShownOutline([.group("mac", ["w1", "A" + ["a1"], "C" - ["c1"], "E" + []]), .group("bare", [])])

        #expect(shown.rows == ["0 mac", "1 w1", "1 A", "2 a1", "1 C", "1 E", "0 bare"])
        #expect(shown.said.isEmpty)
    }

    /// Thousands of changes from one random tree to another, each read back from AppKit.
    @Test(arguments: [false, true]) func randomTreesShowOneAfterTheOther(isAnimated: Bool) {
        var generator = Seeded(state: 7)
        let shown = ShownOutline([])

        for _ in 0..<(isAnimated ? 40 : 200) {
            let nodes = [OutlineNode<Entry>].random(using: &generator)

            shown.show(nodes.map(Outline.init(node:)), selection: .some(nodes.randomElement(using: &generator)?.item.id), isAnimated: isAnimated)

            #expect(shown.rows == shown.wantedRows)
            #expect(shown.selectedRow == shown.selection)
        }

        #expect(shown.said.isEmpty)
    }

    @Test func aRowKeepsItsViewWhereverItMoves() {
        let shown = ShownOutline(["w", "A" + ["a1", "a2"], "B" + ["b1"], "C" - ["c1"]])
        let cell = shown.coordinator.cells["a1"]

        shown.show(["w", "A" + ["a2", "a1"], "B" + ["b1"], "C" - ["c1"]])
        shown.show(["w", "A" + ["a2"], "B" + ["b1", "a1"], "C" - ["c1"]])
        shown.show(["a1", "w", "A" + ["a2"], "B" + ["b1"], "C" - ["c1"]])

        #expect(shown.coordinator.cells["a1"] === cell)
        #expect(shown.outline.view(atColumn: 0, row: 0, makeIfNecessary: false) === cell)
    }

    @Test func aRowThatGoesLosesItsView() {
        let shown = ShownOutline(["a", "b"])

        shown.show(["b"])
        #expect(Set(shown.coordinator.cells.keys) == ["b"])
        #expect(Set(shown.coordinator.boxes.keys) == ["b"])
    }

    @Test func aChangeAboveKeepsTheScrolledRowsInPlace() {
        let many = (0..<60).map { Outline(stringLiteral: "w\($0)") }
        let shown = ShownOutline(many, height: 300)

        shown.outline.scroll(NSPoint(x: 0, y: 700))
        shown.window.layoutIfNeeded()

        let place = shown.outline.visibleRect.minY

        shown.show(many.dropLast(), selection: nil)
        #expect(shown.outline.visibleRect.minY == place)
    }
}
