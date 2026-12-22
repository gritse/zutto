//
//  PopoverTests.swift
//  SidebarOutlineTests
//

import AppKit
import SwiftUI
import Testing
@testable import SidebarOutline

/// Which row's popover is up, when its row goes.
struct PopoverTests {
    @Test func aPopoverWhoseRowIsRemovedIsNoLongerUp() async throws {
        let shown = PopoverOutline(["a", "b"])

        try await shown.openPopover(of: "a")
        shown.model.nodes = nodes(["b"])
        try await wait { shown.model.popover == nil }

        // It does not come back with the row.
        shown.model.nodes = nodes(["a", "b"])
        try await wait { shown.outline?.numberOfRows == 2 }
        #expect(!shown.hasPopover)
    }

    @Test func aPopoverWhoseRowIsFoldedAwayFromOutsideIsNoLongerUp() async throws {
        let shown = PopoverOutline(["A" + ["a"], "b"])

        try await shown.openPopover(of: "a")
        shown.model.nodes = nodes(["A" - ["a"], "b"])
        try await wait { shown.model.popover == nil }

        shown.model.nodes = nodes(["A" + ["a"], "b"])
        try await wait { shown.outline?.numberOfRows == 3 }
        #expect(!shown.hasPopover)
    }

    @Test func aPopoverOfARowThatComesWithItIsUp() async throws {
        let shown = PopoverOutline(["b"])

        shown.model.nodes = nodes(["b", "new"])
        shown.model.popover = PopoverOutline.Popover(id: "new")
        try await wait { shown.outline?.numberOfRows == 2 }
        try await wait { shown.hasPopover }
        #expect(shown.model.popover?.id == "new")
    }

    @Test func aPopoverAskedForWhereThereIsNoRowDoesNotWaitForOne() async throws {
        let shown = PopoverOutline(["A" - ["a"], "b"])

        try await wait { shown.outline?.numberOfRows == 2 }
        shown.model.popover = PopoverOutline.Popover(id: "a")
        try await wait { shown.model.popover == nil }

        // Asked for again with the row, as a rename does that expands the folder.
        shown.model.nodes = nodes(["A" + ["a"], "b"])
        shown.model.popover = PopoverOutline.Popover(id: "a")
        try await wait { shown.hasPopover }
        #expect(shown.model.popover?.id == "a")
    }

    /// Where a `.popover` on the whole row, and one on the icon, are in a `List`.
    @Test(arguments: [false, true]) func aPopoverPointsAtTheRowOrAtTheIcon(_ isAtIcon: Bool) async throws {
        let today = PopoverOutline.window(of: TodayPopoverList(isAtIcon: isAtIcon))
        let shown = PopoverOutline(["a", "b"])

        try await shown.openPopover(of: "b", atIcon: isAtIcon)
        try await wait { today.childWindows?.isEmpty == false }

        let ours = try #require(shown.popoverFrame)
        let theirs = try #require(today.childWindows?.first?.frame)

        today.close()

        // The arrow is in the middle of the leading edge.
        #expect(abs(ours.minX - theirs.minX) <= 1)
        #expect(abs(ours.midY - theirs.midY) <= 1)
    }

    @Test func anotherPopoverOfTheSameRowTakesThePlaceOfTheFirst() async throws {
        let shown = PopoverOutline(["a", "b"])

        try await shown.openPopover(of: "b")

        let first = try #require(shown.popoverFrame)

        shown.model.popover = PopoverOutline.Popover(id: "b icon", item: "b", isAtIcon: true)
        try await wait { shown.popoverFrame.map { $0.minX < first.minX } == true }
        #expect(shown.model.popover?.id == "b icon")
    }
}
