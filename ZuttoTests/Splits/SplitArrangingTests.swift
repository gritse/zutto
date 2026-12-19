//
//  SplitArrangingTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoRelay

/// The tree functions the window arranges a split's layout with, and which pane
/// borders another on a side.
struct SplitArrangingTests {
    private static func pane(_ session: String) -> CatalogSplitNode {
        .pane(session: session)
    }

    /// `A | B`.
    private static let pair = CatalogSplitNode.split(axis: .horizontal, ratio: 0.5, first: pane("A"), second: pane("B"))

    /// `A | B` above `C | D`.
    private static let grid = CatalogSplitNode.split(
        axis: .vertical,
        ratio: 0.5,
        first: .split(axis: .horizontal, ratio: 0.5, first: pane("A"), second: pane("B")),
        second: .split(axis: .horizontal, ratio: 0.5, first: pane("C"), second: pane("D"))
    )

    /// `A` on the left, `B` above `C` on the right, `B` the smaller.
    private static let uneven = CatalogSplitNode.split(
        axis: .horizontal,
        ratio: 0.5,
        first: pane("A"),
        second: .split(axis: .vertical, ratio: 0.3, first: pane("B"), second: pane("C"))
    )

    @Test(arguments: [
        (PaneDirection.right, CatalogSplitNode.split(axis: .horizontal, ratio: 0.5, first: .pane(session: "A"), second: .pane(session: "N"))),
        (.left, .split(axis: .horizontal, ratio: 0.5, first: .pane(session: "N"), second: .pane(session: "A"))),
        (.down, .split(axis: .vertical, ratio: 0.5, first: .pane(session: "A"), second: .pane(session: "N"))),
        (.up, .split(axis: .vertical, ratio: 0.5, first: .pane(session: "N"), second: .pane(session: "A"))),
    ])
    func aNewPaneGoesOnTheSideAsked(direction: PaneDirection, expected: CatalogSplitNode) {
        let layout = Self.pair.inserting("N", beside: "A", direction: direction)

        #expect(layout == .split(axis: .horizontal, ratio: 0.5, first: expected, second: Self.pane("B")))
    }

    @Test func twoPanesSwapPlaces() {
        #expect(Self.grid.swapping("A", "D").paneFrames().map(\.session) == ["D", "B", "C", "A"])
    }

    @Test func aPaneTakenOutLeavesItsSiblingInItsPlace() {
        #expect(Self.uneven.removing("B") == .split(axis: .horizontal, ratio: 0.5, first: Self.pane("A"), second: Self.pane("C")))
        #expect(Self.pair.removing("A") == Self.pane("B"))
        #expect(Self.pane("A").removing("A") == nil)
    }

    @Test func twoLayoutsJoinSideBySide() {
        #expect(CatalogSplitNode.joining(Self.pair, with: Self.pane("C"), toward: .right) == .split(axis: .horizontal, ratio: 0.5, first: Self.pair, second: Self.pane("C")))
    }

    /// The plan's examples: in `A | B`, Move Left on B gives `B | A`; Move Down on B
    /// gives A above B.
    @Test func aPaneSwapsWithItsNeighbourOrGoesAlongTheWholeSide() {
        #expect(Self.pair.moving("B", toward: .left) == .split(axis: .horizontal, ratio: 0.5, first: Self.pane("B"), second: Self.pane("A")))
        #expect(Self.pair.moving("B", toward: .down) == .split(axis: .vertical, ratio: 0.5, first: Self.pane("A"), second: Self.pane("B")))
        #expect(Self.grid.moving("C", toward: .left) == .split(
            axis: .horizontal,
            ratio: 0.5,
            first: Self.pane("C"),
            second: .split(axis: .vertical, ratio: 0.5, first: Self.pair, second: Self.pane("D"))
        ))
    }

    /// A pane deep in the layout that touches a side of the tab and spans it whole stays
    /// on all four sides; one that touches it but does not span it is moved.
    @Test func aNestedPaneAlongTheWholeSideStays() {
        let right = CatalogSplitNode.split(axis: .horizontal, ratio: 0.5, first: Self.pane("X"), second: Self.pair)
        let left = CatalogSplitNode.split(axis: .horizontal, ratio: 0.5, first: Self.pair, second: Self.pane("C"))
        let column = CatalogSplitNode.split(axis: .vertical, ratio: 0.5, first: Self.pane("B"), second: Self.pane("C"))
        let down = CatalogSplitNode.split(axis: .vertical, ratio: 0.5, first: Self.pane("A"), second: column)
        let up = CatalogSplitNode.split(axis: .vertical, ratio: 0.5, first: column, second: Self.pane("A"))

        #expect(right.moving("B", toward: .right) == right)
        #expect(left.moving("A", toward: .left) == left)
        #expect(down.moving("C", toward: .down) == down)
        #expect(up.moving("B", toward: .up) == up)
        #expect(Self.grid.moving("B", toward: .right) != Self.grid)
        #expect(Self.grid.moving("C", toward: .down) != Self.grid)
    }

    /// A pane that is the whole side already stays, whatever the ratio.
    @Test func aPaneAlongTheWholeSideStays() {
        let narrow = CatalogSplitNode.split(axis: .horizontal, ratio: 0.3, first: Self.pane("A"), second: Self.pane("B"))

        #expect(narrow.moving("A", toward: .left) == narrow)
        #expect(Self.uneven.moving("A", toward: .left) == Self.uneven)
        #expect(Self.pair.moving("X", toward: .left) == Self.pair)
    }

    /// From A, the pane on the right with the longest shared edge is its partner, and
    /// a ratio other than half stays through a swap and through a take-out.
    @Test func aMoveKeepsTheRatiosItDoesNotChange() {
        let layout = CatalogSplitNode.split(
            axis: .horizontal,
            ratio: 0.3,
            first: Self.pane("A"),
            second: .split(axis: .vertical, ratio: 0.3, first: Self.pane("B"), second: Self.pane("C"))
        )

        #expect(layout.moving("A", toward: .right) == .split(
            axis: .horizontal,
            ratio: 0.3,
            first: Self.pane("C"),
            second: .split(axis: .vertical, ratio: 0.3, first: Self.pane("B"), second: Self.pane("A"))
        ))
        #expect(layout.moving("B", toward: .right) == .split(
            axis: .horizontal,
            ratio: 0.5,
            first: .split(axis: .horizontal, ratio: 0.3, first: Self.pane("A"), second: Self.pane("C")),
            second: Self.pane("B")
        ))
    }

    @Test func neighboursInAGrid() {
        #expect(Self.grid.neighbour(of: "A", toward: .right) == "B")
        #expect(Self.grid.neighbour(of: "A", toward: .down) == "C")
        #expect(Self.grid.neighbour(of: "D", toward: .up) == "B")
        #expect(Self.grid.neighbour(of: "D", toward: .left) == "C")
        #expect(Self.grid.neighbour(of: "A", toward: .left) == nil)
        #expect(Self.grid.neighbour(of: "A", toward: .up) == nil)
    }

    /// The longest shared edge wins: from A, C on the right shares more than B.
    @Test func theLongestSharedEdgeWins() {
        #expect(Self.uneven.neighbour(of: "A", toward: .right) == "C")
        #expect(Self.uneven.neighbour(of: "B", toward: .left) == "A")
        #expect(Self.uneven.neighbour(of: "C", toward: .up) == "B")
    }

    /// Of two that share as much, the first in the layout's order.
    @Test func aTieGoesToTheFirstInTheLayoutsOrder() {
        let even = CatalogSplitNode.split(
            axis: .horizontal,
            ratio: 0.5,
            first: Self.pane("A"),
            second: .split(axis: .vertical, ratio: 0.5, first: Self.pane("B"), second: Self.pane("C"))
        )

        #expect(even.neighbour(of: "A", toward: .right) == "B")
    }
}
