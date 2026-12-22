//
//  HeaderTests.swift
//  SidebarOutlineTests
//

import AppKit
import Testing
@testable import SidebarOutline

/// A header's arrow and buttons, which the outline shows while the pointer is on the header.
struct HeaderTests {
    @Test func theyShowWhileThePointerIsOnTheHeader() {
        let shown = ShownOutline([.group("mac", ["w"]), .group("attic", [])])

        #expect(shown.showingActions.isEmpty)

        shown.point(at: "mac")
        #expect(shown.showingActions == ["mac"])

        shown.point(at: "attic")
        #expect(shown.showingActions == ["attic"])

        shown.point(at: "w")
        #expect(shown.showingActions.isEmpty)

        shown.point(at: "mac")
        shown.point(at: nil)
        #expect(shown.showingActions.isEmpty)
    }

    /// As when another window is above the outline there.
    @Test func theyGoWhenThePointerIsNoLongerOverTheOutline() {
        let shown = ShownOutline([.group("mac", ["w"])])

        shown.point(at: "mac")
        shown.outline.pointerMoved(isOver: false)
        #expect(shown.showingActions.isEmpty)

        shown.outline.pointerMoved(isOver: true)
        #expect(shown.showingActions == ["mac"])
    }

    /// The test's window is never the active one, and here the outline asks by itself.
    @Test func theyShowInTheActiveWindowAlone() {
        let shown = ShownOutline([.group("mac", ["w"])])

        shown.outline.pointerMoved(isOver: true)
        #expect(shown.outline.pointer() == nil)
        #expect(shown.showingActions.isEmpty)
    }

    /// A header begins 10 points in from either edge of its row, as in a sidebar's `List`.
    @Test(arguments: [(9, false), (11, true), (209, true), (211, false)] as [(CGFloat, Bool)])
    func aHeaderIsNarrowerThanItsRow(x: CGFloat, shows: Bool) {
        let shown = ShownOutline([.group("mac", ["w"])])

        shown.point(at: "mac", x: x)
        #expect(shown.showingActions == (shows ? ["mac"] : []))
    }

    /// The arrow and the buttons are in the header, which makes room for them itself.
    @Test func aHeaderKeepsItsPlace() throws {
        let shown = ShownOutline([.group("mac", ["w"])])
        let cell = try #require(shown.coordinator.cells["mac"])
        let frame = cell.frame

        #expect(frame.minX == 14)
        #expect(frame.maxX == shown.outline.rect(ofRow: 0).maxX - 2)

        shown.point(at: "mac")
        shown.window.layoutIfNeeded()
        #expect(cell.frame == frame)
    }

    @Test func nothingShowsUnderADrag() {
        let shown = ShownOutline([.group("mac", ["w", "v"])])
        let drag = shown.drag("v")

        shown.hover(drag, x: 60, y: shown.middle("mac"))
        shown.point(at: "mac")
        #expect(shown.showingActions.isEmpty)

        // The pointer rests where the drag ended.
        shown.outline.draggingExited(drag)
        shown.coordinator.dragEnded()
        #expect(shown.showingActions == ["mac"])
    }

    @Test func nothingShowsUnderWhatIsDraggedFromElsewhere() {
        let shown = ShownOutline([.group("mac", ["w"])])
        let drag = FakeDrag(from: nil, type: ShownOutline.dragType)

        shown.point(at: "mac")
        _ = shown.outline.draggingEntered(drag)
        shown.outline.followPointer()
        #expect(shown.showingActions.isEmpty)

        shown.outline.draggingEnded(drag)
        #expect(shown.showingActions == ["mac"])
    }

    /// The pointer rests, and the header goes from under it or another one comes there.
    @Test func theyFollowTheRowsUnderAPointerThatRests() {
        let rows = (0..<40).map { Outline(stringLiteral: "w\($0)") }
        let shown = ShownOutline([.group("mac", rows), .group("attic", ["x"])], height: 300)

        shown.point(at: "mac")
        #expect(shown.showingActions == ["mac"])

        // Scrolled away, and back.
        shown.scroll(to: 200)
        #expect(shown.showingActions.isEmpty)

        shown.scroll(to: 0)
        #expect(shown.showingActions == ["mac"])

        // Another group comes above it.
        shown.show([.group("new", ["n"]), .group("mac", rows), .group("attic", ["x"])])
        #expect(shown.showingActions == ["new"])

        shown.show([.group("mac", rows), .group("attic", ["x"])])
        #expect(shown.showingActions == ["mac"])
    }

    /// AppKit makes a row's view anew when the row comes back into sight.
    @Test func aHeaderThatComesBackIntoSightUnderThePointerShowsThem() {
        let rows = (0..<60).map { Outline(stringLiteral: "w\($0)") }
        let shown = ShownOutline([.group("mac", rows)], height: 300)

        shown.point(at: "mac")
        shown.scroll(to: 1500)
        #expect(shown.showingActions.isEmpty)

        shown.scroll(to: 0)
        #expect(shown.showingActions == ["mac"])
    }

    /// A group above is collapsed and expanded, which moves the headers below it.
    @Test func theyFollowAGroupThatIsCollapsed() throws {
        let shown = ShownOutline([.group("mac", ["w1", "w2", "w3"]), .group("attic", ["x"])])
        let attic = shown.middle("attic")

        shown.point(at: "attic")
        shown.show([.group("mac", ["w1", "w2", "w3"], isExpanded: false), .group("attic", ["x"])])
        #expect(shown.showingActions.isEmpty)
        #expect(shown.middle("attic") < attic)

        shown.show([.group("mac", ["w1", "w2", "w3"]), .group("attic", ["x"])])
        #expect(shown.showingActions == ["attic"])
    }

    /// The outline is told of the pointer by itself, not by AppKit's areas for its rows.
    @Test func thePointerIsWatched() {
        let shown = ShownOutline([.group("mac", ["w"])])
        let areas = shown.outline.trackingAreas.filter { $0.owner is OutlinePointerWatch }

        #expect(areas.count == 1)
        #expect(areas.first?.options.isSuperset(of: [.mouseEnteredAndExited, .mouseMoved, .inVisibleRect]) == true)
    }

    /// AppKit shows and hides its own arrow by where it takes the pointer to be. It is
    /// handed one that shows nothing and takes no click, and nothing follows it.
    @Test func appKitsOwnArrowIsNothing() throws {
        let shown = ShownOutline([.group("mac", ["w"]), .group("attic", ["x"])])
        let rowView = try #require(shown.outline.rowView(atRow: shown.row("mac"), makeIfNecessary: true))
        let arrows = rowView.subviews.filter { $0.identifier == NSOutlineView.showHideButtonIdentifier }
        let arrow = try #require(arrows.first as? OutlineNoArrow)
        let cell = try #require(shown.coordinator.cells["mac"])
        let frame = cell.frame

        #expect(arrows.count == 1)
        #expect(arrow.isTransparent)
        #expect(arrow.hitTest(NSPoint(x: arrow.frame.midX, y: arrow.frame.midY)) == nil)
        #expect(!arrow.isAccessibilityElement())

        shown.point(at: "attic")
        arrow.isHidden = false
        shown.window.layoutIfNeeded()
        #expect(shown.showingActions == ["attic"])
        #expect(cell.frame == frame)

        shown.point(at: "mac")
        arrow.isHidden = true
        shown.window.layoutIfNeeded()
        #expect(shown.showingActions == ["mac"])
        #expect(cell.frame == frame)
    }

    @Test func aFolderShowsNoButtons() {
        let shown = ShownOutline([.group("mac", ["A" + ["a"]])])

        shown.point(at: "A")
        #expect(shown.showingActions.isEmpty)
    }

    /// As a click on the header's own arrow does.
    @Test func theArrowCollapsesAndExpandsItsGroup() async throws {
        let shown = ShownOutline([.group("mac", ["A" + ["a"], "w"]), .group("attic", ["x"])])
        let mac = try #require(shown.coordinator.box("mac"))

        shown.coordinator.toggleSliding(mac, withChildren: false)
        try await wait { shown.said == ["collapsed mac"] }
        shown.show()
        #expect(shown.rows == ["0 mac", "0 attic", "1 x"])

        shown.coordinator.toggleSliding(mac, withChildren: false)
        try await wait { shown.said == ["collapsed mac", "expanded mac"] }
        shown.show()
        #expect(shown.rows == ["0 mac", "1 A", "2 a", "1 w", "0 attic", "1 x"])
    }

    /// As a click with ⌥ on it does, with the rows sliding each time: what slides them is
    /// another object than the outline, which once was written into as if it were one.
    @Test func theArrowFoldsEverythingInItsGroupAgainAndAgain() async throws {
        let rows: [Outline] = ["w1", "A" + ["a1", "a2"], "C" - ["c1"], "E" + [], "N" + ["N1" - ["n1"], "N2" + [], "n2"]]
        let shown = ShownOutline([.group("mac", rows), .group("attic", ["x1", "X" + ["x2"]])])
        let mac = try #require(shown.coordinator.box("mac"))

        for _ in 0..<4 {
            shown.coordinator.toggleSliding(mac, withChildren: true)
            try await wait { shown.said.last == "collapsed mac" }
            shown.show()
            #expect(shown.rows == ["0 mac", "0 attic", "1 x1", "1 X", "2 x2"])
            #expect(shown.nodes[0].children.allSatisfy { !$0.isExpanded })

            shown.coordinator.toggleSliding(mac, withChildren: true)
            try await wait { shown.said.contains("expanded N1") && shown.said.last?.hasPrefix("expanded") == true }
            try await Task.sleep(for: .milliseconds(300))
            shown.show()
            #expect(shown.rows == shown.wantedRows)
            #expect(shown.nodes[0].children.filter { $0.isExpandable && !$0.isExpanded }.isEmpty)
            shown.show([.group("mac", rows), .group("attic", ["x1", "X" + ["x2"]])])
        }
    }
}
