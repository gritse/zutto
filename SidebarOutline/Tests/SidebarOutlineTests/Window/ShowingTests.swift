//
//  ShowingTests.swift
//  SidebarOutlineTests
//

import AppKit
import Testing
@testable import SidebarOutline

/// What the outline shows after it is handed other nodes.
struct ShowingTests {
    /// The line above a bar is there while there are more rows further down.
    @Test func theLineAboveABar() {
        let short = ShownOutline(["a", "b"], height: 200)
        let long = ShownOutline((0..<20).map { Outline(stringLiteral: "row \($0)") }, height: 200)

        #expect(long.coordinator.scrollView.line.isHidden)

        short.coordinator.scrollView.hasBarBelow = true
        long.coordinator.scrollView.hasBarBelow = true

        #expect(short.coordinator.scrollView.line.isHidden)
        #expect(!long.coordinator.scrollView.line.isHidden)

        long.outline.scrollRowToVisible(19)
        long.outline.scroll(NSPoint(x: 0, y: long.outline.frame.maxY))
        #expect(long.coordinator.scrollView.line.isHidden)
    }

    @Test func theRowsAreTheNodes() {
        let shown = ShownOutline([.group("mac", ["w1", "A" + ["a1"], "C" - ["c1"], "E" + []]), .group("bare", [])])

        #expect(shown.rows == ["0 mac", "1 w1", "1 A", "2 a1", "1 C", "1 E", "0 bare"])
        #expect(shown.said.isEmpty)
    }

    /// Hundreds of changes from one random tree to another, each read back from AppKit.
    @Test func randomTreesShowOneAfterTheOther() {
        var generator = Seeded(state: 7)
        let shown = ShownOutline([])

        for _ in 0..<300 {
            let nodes = [OutlineNode<Entry>].random(using: &generator)

            shown.show(nodes.map(Outline.init(node:)), selection: .some(nodes.randomElement(using: &generator)?.item.id))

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

    /// AppKit measures the outline anew when the icon size changes in System Settings.
    @Test func theRowsStayIndentedAsTheyWereWhenTheIconSizeChanges() {
        let shown = ShownOutline([.group("mac", ["w", "A" + ["a", "B" + ["b"]]])])
        let places = shown.places

        for size in [NSTableView.RowSizeStyle.small, .large, .default] {
            shown.outline.rowSizeStyle = size
            #expect(shown.outline.indentationPerLevel == 12)
        }

        shown.show()
        #expect(shown.places == places)
    }

    @Test func aRowThatGoesLosesItsView() {
        let shown = ShownOutline(["a", "b"])

        shown.show(["b"])
        #expect(Set(shown.coordinator.cells.keys) == ["b"])
        #expect(Set(shown.coordinator.boxes.keys) == ["b"])
    }

    /// As in SwiftUI's list: the list stays scrolled as far as it was, so what is seen of it
    /// moves by the height of the row that came or went.
    @Test func aChangeAboveLeavesTheListScrolledAsFar() {
        let many = (0..<60).map { Outline(stringLiteral: "w\($0)") }
        let shown = ShownOutline(many, height: 300)

        shown.outline.scroll(NSPoint(x: 0, y: 700))
        shown.window.layoutIfNeeded()

        let scrolled = shown.outline.visibleRect.minY
        let place = shown.middle("w25")
        let height = shown.outline.rect(ofRow: 0).height

        shown.show(["new"] + many)
        #expect(shown.outline.visibleRect.minY == scrolled)
        #expect(shown.middle("w25") == place + height)

        shown.show(Array(many.dropFirst()))
        #expect(shown.outline.visibleRect.minY == scrolled)
        #expect(shown.middle("w25") == place - height)
    }

    /// The first of two items with one id is the one shown, and the only one.
    @Test func anIdThatComesTwiceIsShownOnce() {
        let shown = ShownOutline(["A" - ["a"], "b", "A" + ["c"]])

        #expect(shown.rows == ["0 A", "0 b"])
        #expect(shown.coordinator.box("A")?.node.children.map(\.item.id) == ["a"])
    }
}
