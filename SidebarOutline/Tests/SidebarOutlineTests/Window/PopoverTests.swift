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
        try await shown.wait { shown.model.popover == nil }

        // It does not come back with the row.
        shown.model.nodes = nodes(["a", "b"])
        try await shown.wait { shown.outline?.numberOfRows == 2 }
        #expect(shown.model.popover == nil)
    }

    @Test func aPopoverWhoseRowIsFoldedAwayFromOutsideIsNoLongerUp() async throws {
        let shown = PopoverOutline(["A" + ["a"], "b"])

        try await shown.openPopover(of: "a")
        shown.model.nodes = nodes(["A" - ["a"], "b"])
        try await shown.wait { shown.model.popover == nil }

        shown.model.nodes = nodes(["A" + ["a"], "b"])
        try await shown.wait { shown.outline?.numberOfRows == 3 }
        #expect(shown.model.popover == nil)
    }

    @Test func aPopoverOfARowThatComesWithItIsUp() async throws {
        let shown = PopoverOutline(["b"])

        shown.model.nodes = nodes(["b", "new"])
        shown.model.popover = "new"
        try await shown.wait { shown.outline?.numberOfRows == 2 }
        try await shown.wait { shown.contents == ["new"] }
        #expect(shown.model.popover == "new")
    }

    @Test func aPopoverAskedForWhereThereIsNoRowDoesNotWaitForOne() async throws {
        let shown = PopoverOutline(["A" - ["a"], "b"])

        try await shown.wait { shown.outline?.numberOfRows == 2 }
        shown.model.popover = "a"
        try await shown.wait { shown.model.popover == nil }
    }
}
