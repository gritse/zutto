//
//  HeaderTests.swift
//  SidebarOutlineTests
//

import AppKit
import Testing
@testable import SidebarOutline

/// A header's buttons, which come and go with AppKit's arrow.
struct HeaderTests {
    @Test func theButtonsShowWithTheArrow() throws {
        let shown = ShownOutline([.group("mac", ["w"]), .group("attic", [])])
        let arrow = try #require(arrow(of: "mac", in: shown))

        #expect(shown.coordinator.cells["mac"]?.look.showsActions == false)

        arrow.isHidden = false
        #expect(shown.coordinator.cells["mac"]?.look.showsActions == true)
        #expect(shown.coordinator.cells["attic"]?.look.showsActions == false)

        arrow.isHidden = true
        #expect(shown.coordinator.cells["mac"]?.look.showsActions == false)
    }

    /// AppKit makes the room itself as the pointer comes, and forgets it when the rows change.
    @Test func theButtonsStayBesideTheArrowWhenTheRowsChange() async throws {
        let shown = ShownOutline([.group("mac", ["w"])])
        let arrow = try #require(arrow(of: "mac", in: shown))
        let cell = try #require(shown.coordinator.cells["mac"])
        let width = cell.frame.maxX

        arrow.isHidden = false
        shown.show([.group("mac", ["w", "new"])])
        try await wait { cell.frame.maxX == arrow.frame.minX }

        arrow.isHidden = true
        shown.show([.group("mac", ["w"])])
        try await wait { cell.frame.maxX == width }
    }

    /// AppKit may take the arrow out and put it back, or another.
    @Test func anArrowThatIsPutBackIsWatchedOnce() throws {
        let shown = ShownOutline([.group("mac", ["w"])])
        let arrow = try #require(arrow(of: "mac", in: shown))
        let row = try #require(arrow.superview)

        arrow.isHidden = false
        arrow.removeFromSuperview()
        #expect(shown.coordinator.cells["mac"]?.look.showsActions == false)

        row.addSubview(arrow)
        #expect(shown.coordinator.cells["mac"]?.look.showsActions == true)
        #expect(arrow.subviews.count { $0 is OutlineArrowWatch } == 1)
    }

    @Test func aFoldersArrowBringsNoButtons() {
        let shown = ShownOutline([.group("mac", ["A" + ["a"]])])

        #expect(shown.coordinator.cells["A"]?.look.showsActions == false)
    }

    private func arrow(of id: String, in shown: ShownOutline) -> NSView? {
        shown.outline.rowView(atRow: shown.row(id), makeIfNecessary: true)?.subviews.first {
            $0.identifier == NSOutlineView.showHideButtonIdentifier
        }
    }
}
