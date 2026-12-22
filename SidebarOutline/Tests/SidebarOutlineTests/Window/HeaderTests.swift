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

        shown.point(at: "mac")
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

        shown.point(at: "mac")
        arrow.isHidden = false
        shown.show([.group("mac", ["w", "new"])])
        try await wait { cell.frame.maxX == arrow.frame.minX }

        arrow.isHidden = true
        shown.show([.group("mac", ["w"])])
        try await wait { cell.frame.maxX == width }
    }

    /// AppKit shows the arrow for a pointer that has gone by then, or is beside the arrow, and
    /// would leave it there.
    @Test func anArrowShownForNoPointerIsHidden() async throws {
        let shown = ShownOutline([.group("mac", ["w"])])
        let arrow = try #require(arrow(of: "mac", in: shown))
        let cell = try #require(shown.coordinator.cells["mac"])
        let width = cell.frame.maxX
        let beside = shown.outline.convert(NSPoint(x: arrow.frame.maxX, y: 0), from: arrow.superview).x + 2

        for (id, x) in [(nil, 0), ("w", 60), ("mac", beside)] as [(String?, CGFloat)] {
            shown.point(at: id, x: x)
            arrow.isHidden = false

            #expect(arrow.isHidden)
            #expect(!cell.look.showsActions)

            shown.window.layoutIfNeeded()
            #expect(cell.frame.maxX == width)
        }

        // And it is shown again when the pointer comes.
        shown.point(at: "mac", x: beside - 4)
        arrow.isHidden = false
        #expect(!arrow.isHidden)
        try await wait { cell.frame.maxX == arrow.frame.minX }
    }

    /// AppKit still takes the pointer to be on the header then, and shows nothing.
    @Test func anArrowThatWasHiddenIsShownAtTheNextVisit() async throws {
        let shown = ShownOutline([.group("mac", ["w"]), .group("attic", ["x"])])
        let arrow = try #require(arrow(of: "attic", in: shown))
        let cell = try #require(shown.coordinator.cells["attic"])
        let width = cell.frame.maxX

        shown.point(at: "w")
        arrow.isHidden = false
        #expect(arrow.isHidden)

        for _ in 0..<2 {
            shown.point(at: "attic")
            shown.outline.pointerMoved(isOver: true)
            #expect(!arrow.isHidden)
            #expect(cell.look.showsActions)
            #expect(shown.coordinator.cells["mac"]?.look.showsActions == false)
            try await wait { cell.frame.maxX == arrow.frame.minX }

            // To a window above the outline, at the same place.
            shown.outline.pointerMoved(isOver: false)
            #expect(arrow.isHidden)
            #expect(!cell.look.showsActions)
            try await wait { cell.frame.maxX == width }
        }
    }

    @Test func aDragOverAHeaderBringsNoArrow() throws {
        let shown = ShownOutline([.group("mac", ["w", "v"])])
        let arrow = try #require(arrow(of: "mac", in: shown))
        let drag = shown.drag("v")

        shown.hover(drag, x: 60, y: shown.middle("mac"))
        shown.point(at: "mac")
        shown.outline.pointerMoved(isOver: true)
        #expect(arrow.isHidden)

        shown.outline.draggingExited(drag)
        shown.coordinator.dragEnded()
        #expect(!arrow.isHidden)
    }

    /// The outline is told of the pointer by itself, not by AppKit's areas for its rows.
    @Test func thePointerIsWatched() {
        let shown = ShownOutline([.group("mac", ["w"])])
        let areas = shown.outline.trackingAreas.filter { $0.owner is OutlinePointerWatch }

        #expect(areas.count == 1)
        #expect(areas.first?.options.isSuperset(of: [.mouseEnteredAndExited, .mouseMoved, .inVisibleRect]) == true)
    }

    /// The header goes from under the pointer, or a drag takes the pointer away.
    @Test func anArrowGoesWithThePointer() throws {
        let rows = (0..<40).map { Outline(stringLiteral: "w\($0)") }
        let shown = ShownOutline([.group("mac", rows)], height: 300)
        let look = try #require(shown.coordinator.cells["mac"]?.look)

        let ways: [(String, () -> Void)] = [
            ("scrolled", { shown.scroll(to: 30) }),
            ("changed", {
                shown.point(at: nil)
                shown.show([.group("mac", rows + ["new"])])
            }),
            ("dragged", {
                let drag = shown.drag("w1")

                shown.point(at: "w3")
                shown.hover(drag, x: 60, y: shown.middle("w3"))
                shown.outline.draggingExited(drag)
                shown.coordinator.dragEnded()
            }),
            ("visited", {
                shown.point(at: nil)
                shown.outline.draggingEnded(FakeDrag(from: nil, type: ShownOutline.dragType))
            }),
        ]

        for (name, leave) in ways {
            shown.scroll(to: 0)
            shown.point(at: "mac")

            // The row may have been out of sight, and is another then.
            let arrow = try #require(arrow(of: "mac", in: shown))

            arrow.isHidden = false
            #expect(look.showsActions, "\(name)")

            leave()
            #expect(arrow.isHidden, "\(name)")
            #expect(!look.showsActions, "\(name)")
        }
    }

    /// AppKit may take the arrow out and put it back, or another, shown or not.
    @Test func anArrowThatIsPutBackIsWatchedOnce() throws {
        let shown = ShownOutline([.group("mac", ["w"])])
        let arrow = try #require(arrow(of: "mac", in: shown))
        let row = try #require(arrow.superview)

        shown.point(at: "mac")
        arrow.isHidden = false
        arrow.removeFromSuperview()
        #expect(shown.coordinator.cells["mac"]?.look.showsActions == false)

        shown.point(at: "w")
        row.addSubview(arrow)
        #expect(arrow.isHidden)
        #expect(shown.coordinator.cells["mac"]?.look.showsActions == false)

        shown.point(at: "mac")
        arrow.removeFromSuperview()
        arrow.isHidden = false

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
