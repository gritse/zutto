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
        shown.model.popover = "new"
        try await wait { shown.outline?.numberOfRows == 2 }
        try await wait { shown.hasPopover }
        #expect(shown.model.popover == "new")
    }

    @Test func aPopoverAskedForWhereThereIsNoRowDoesNotWaitForOne() async throws {
        let shown = PopoverOutline(["A" - ["a"], "b"])

        try await wait { shown.outline?.numberOfRows == 2 }
        shown.model.popover = "a"
        try await wait { shown.model.popover == nil }

        // Asked for again with the row, as a rename does that expands the folder.
        shown.model.nodes = nodes(["A" + ["a"], "b"])
        shown.model.popover = "a"
        try await wait { shown.hasPopover }
        #expect(shown.model.popover == "a")
    }
}
