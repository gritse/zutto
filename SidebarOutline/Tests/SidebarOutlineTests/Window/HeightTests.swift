//
//  HeightTests.swift
//  SidebarOutlineTests
//

import AppKit
import SwiftUI
import Testing
@testable import SidebarOutline

/// The rows' heights, which are their views' own, and follow the sidebar's icon size while
/// the outline is shown.
struct HeightTests {
    private static let tree: [Outline] = [
        .group("mac", ["w1", "A" + ["a1", "a2"], "w2", "C" - ["c1"]]),
        .group("attic", ["x1"]),
    ]

    @Test func aRowIsAsHighAsItsViewWants() throws {
        let shown = ShownOutline(Self.tree)

        #expect(!shown.outline.usesAutomaticRowHeights)

        for row in 0..<shown.outline.numberOfRows {
            let id = try #require(shown.coordinator.id(of: shown.outline.item(atRow: row)))
            let cell = try #require(shown.coordinator.cells[id])

            #expect(shown.outline.rect(ofRow: row).height == cell.hosted.fittingSize.height, "\(id)")
            #expect(cell.frame.height == cell.hosted.fittingSize.height, "\(id)")
        }
    }

    /// Every row is where it is in an outline first shown at that size.
    @Test func theRowsFollowTheIconSize() async throws {
        let shown = ShownOutline(Self.tree)

        for size in [SidebarRowSize.small, .large, .medium] {
            let new = ShownOutline(Self.tree, size: size)

            shown.coordinator.rowSize = size
            try await wait { shown.heights == new.heights }
            shown.window.layoutIfNeeded()

            #expect(shown.heights[1] == OutlineRowMetrics(size).leastHeight)
            #expect(shown.places == new.places)
            #expect(shown.outline.frame.height == new.outline.frame.height)
        }
    }

    /// Also a row that had no place when the size changed.
    @Test func aRowInACollapsedFolderFollowsTheIconSize() async throws {
        let shown = ShownOutline(Self.tree)
        let new = ShownOutline([.group("mac", ["w1", "A" + ["a1", "a2"], "w2", "C" + ["c1"]]), .group("attic", ["x1"])], size: .large)

        // Its view was made, and is kept.
        shown.show([.group("mac", ["w1", "A" + ["a1", "a2"], "w2", "C" + ["c1"]]), .group("attic", ["x1"])])
        shown.show(Self.tree)

        shown.coordinator.rowSize = .large
        try await wait { shown.heights[1] == OutlineRowMetrics(.large).leastHeight }

        shown.show([.group("mac", ["w1", "A" + ["a1", "a2"], "w2", "C" + ["c1"]]), .group("attic", ["x1"])])
        try await wait { shown.heights == new.heights }
        shown.window.layoutIfNeeded()
        #expect(shown.places == new.places)
    }

    /// Most of them out of sight.
    @Test func everyRowOfALongListFollowsTheIconSize() async throws {
        let rows = (0..<200).map { Outline(stringLiteral: "w\($0)") }
        let shown = ShownOutline([.group("mac", rows)], height: 300)
        let new = ShownOutline([.group("mac", rows)], height: 300, size: .small)

        shown.coordinator.rowSize = .small
        try await wait { shown.outline.frame.height == new.outline.frame.height }
        #expect(shown.heights == new.heights)
    }

    /// The headers below move with the rows, also under a pointer that rests.
    @Test func aHeaderThatMovesUnderThePointerShowsItsButtons() async throws {
        let shown = ShownOutline(Self.tree)
        let new = ShownOutline(Self.tree, size: .large)
        let attic = new.middle("attic")

        shown.outline.pointer = { shown.outline.convert(NSPoint(x: 60, y: attic), to: nil) }
        shown.outline.pointerMoved(isOver: true)
        #expect(shown.showingActions.isEmpty)

        shown.coordinator.rowSize = .large
        try await wait { shown.showingActions == ["attic"] }
    }

    /// A view says that it may want another size far more often than it does.
    @Test func aRowThatWantsTheSameHeightIsLeftAlone() async throws {
        let shown = ShownOutline(Self.tree)
        let heights = shown.heights

        for id in ["w1", "A", "mac"] {
            shown.coordinator.sizeChanged(of: id)
        }

        try await wait { shown.coordinator.resized.isEmpty }
        #expect(shown.heights == heights)
    }
}
