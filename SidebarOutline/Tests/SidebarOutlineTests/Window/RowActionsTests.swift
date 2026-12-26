//
//  RowActionsTests.swift
//  SidebarOutlineTests
//

import AppKit
import SwiftUI
import Testing
@testable import SidebarOutline

/// The buttons of rows that are no headers, which the outline shows by the same rule as a
/// header's (`HeaderTests`), on the rows that have any.
struct RowActionsTests {
    private static let folders: Set<String> = ["A", "C", "E", "N"]

    private static func shown(_ outline: [Outline], height: CGFloat = 700) -> ShownOutline {
        let shown = ShownOutline(outline, height: height)

        shown.offerActions(to: folders)

        return shown
    }

    @Test func aFolderShowsItsButtonsWhileThePointerIsOnIt() {
        let shown = Self.shown([.group("mac", ["w", "A" + ["a"], "C" - ["c"], "E" + ["N" + []]])])

        #expect(shown.showingActions.isEmpty)

        for id in ["A", "C", "E", "N"] {
            shown.point(at: id)
            #expect(shown.showingActions == [id])
        }

        for id in ["w", "a"] {
            shown.point(at: id)
            #expect(shown.showingActions.isEmpty)
        }

        shown.point(at: "A")
        shown.point(at: nil)
        #expect(shown.showingActions.isEmpty)
    }

    /// From one edge of the row to the other, where a click collapses and expands it too.
    @Test(arguments: [1, 20, 60, 200, 219] as [CGFloat])
    func theyShowAnywhereOnTheRow(x: CGFloat) {
        let shown = Self.shown([.group("mac", ["A" + ["a"]])])

        shown.point(at: "A", x: x)
        #expect(shown.showingActions == ["A"])
    }

    /// There is no gap between two rows, and never two rows that show theirs.
    @Test func oneOfTwoFoldersShowsThemAtEveryHeight() {
        let shown = Self.shown([.group("mac", ["E" + [], "N" + []])])
        let top = shown.outline.rect(ofRow: shown.row("E")).minY
        let bottom = shown.outline.rect(ofRow: shown.row("N")).maxY

        for y in stride(from: top, to: bottom, by: 0.5) {
            shown.outline.pointer = { shown.outline.convert(NSPoint(x: 60, y: y), to: nil) }
            shown.outline.pointerMoved(isOver: true)
            #expect(shown.showingActions == [y < shown.below("E") ? "E" : "N"], "\(y)")
        }
    }

    @Test func aFolderThatOffersNoneShowsNone() {
        let shown = Self.shown([.group("mac", ["A" + ["a"], "B" + []])])

        shown.point(at: "B")
        #expect(shown.showingActions.isEmpty)

        // Under a pointer that rests, as when its machine's agent goes and comes back.
        shown.point(at: "A")
        shown.offerActions(to: [])
        #expect(shown.showingActions.isEmpty)

        shown.offerActions(to: Self.folders)
        #expect(shown.showingActions == ["A"])
    }

    @Test func withoutActionsNoFolderShowsAny() {
        let shown = ShownOutline([.group("mac", ["A" + ["a"]])])

        shown.point(at: "A")
        #expect(shown.showingActions.isEmpty)
    }

    @Test func noRowGetsAnotherPlaceOrHeight() {
        for size in [SidebarRowSize.small, .medium, .large] {
            let shown = ShownOutline([.group("mac", ["w", "A" + ["a"], "C" - ["c"]])], size: size)

            shown.offerActions(to: Self.folders)

            let heights = shown.heights
            let places = shown.places

            for id in ["A", "C"] {
                shown.point(at: id)
                shown.window.layoutIfNeeded()
                shown.coordinator.sizeChanged(of: id)
                shown.coordinator.noteHeights()

                #expect(shown.showingActions == [id])
                #expect(shown.heights == heights)
                #expect(shown.places == places)
            }
        }
    }

    // MARK: Under a drag

    /// The pointer is on the folder when its drag begins, and does not move before AppKit
    /// says that the drag is over the outline.
    @Test func theyGoFromAFolderThatIsDragged() {
        let shown = Self.shown([.group("mac", ["A" + ["a"], "w"])])

        shown.point(at: "A")

        let drag = shown.drag("A")

        _ = shown.outline.draggingEntered(drag)
        #expect(shown.showingActions.isEmpty)

        // Let go of where it was.
        shown.outline.draggingExited(drag)
        shown.coordinator.dragEnded()
        #expect(shown.showingActions == ["A"])
    }

    @Test func aFolderThatADropWouldLandInShowsNone() {
        let shown = Self.shown([.group("mac", ["A" + ["a"], "w"])])
        let drag = shown.drag("w")

        shown.hover(drag, x: 60, y: shown.middle("A"))
        shown.point(at: "A")
        #expect(shown.lit == ["A"])
        #expect(shown.showingActions.isEmpty)
    }

    @Test func nothingShowsUnderWhatIsDraggedFromElsewhere() {
        let shown = Self.shown([.group("mac", ["A" + ["a"]])])
        let drag = FakeDrag(from: nil, type: ShownOutline.dragType)

        shown.point(at: "A")
        _ = shown.outline.draggingEntered(drag)
        #expect(shown.showingActions.isEmpty)

        shown.outline.draggingEnded(drag)
        #expect(shown.showingActions == ["A"])
    }

    /// The drag's picture is made while the pointer is on the row.
    @Test func whatIsDraggedIsTheRowWithoutThem() throws {
        let shown = Self.shown([.group("mac", ["A" + ["a"]])])
        let without = try shown.dragPicture(of: "A")

        shown.point(at: "A")
        shown.window.layoutIfNeeded()
        #expect(try shown.picture(of: "A") != without)
        #expect(try shown.dragPicture(of: "A") == without)
        #expect(shown.showingActions == ["A"])
    }

    /// The badge gives way to the buttons alone: it is in the drag's picture.
    @Test func whatIsDraggedHasItsBadge() throws {
        let shown = Self.shown([.group("mac", [("C" - ["c"]).badge("3")])])
        let plain = Self.shown([.group("mac", ["C" - ["c"]])])

        shown.point(at: "C")
        shown.window.layoutIfNeeded()
        #expect(shown.showingActions == ["C"])
        #expect(try shown.dragPicture(of: "C") != plain.dragPicture(of: "C"))

        let picture = try shown.dragPicture(of: "C")

        shown.point(at: nil)
        shown.window.layoutIfNeeded()
        #expect(try shown.picture(of: "C") == picture)
    }

    @Test func aRowThatOffersNoneKeepsItsBadge() throws {
        let shown = Self.shown([.group("mac", [("B" - ["b"]).badge("3"), "w"])])
        let before = try shown.picture(of: "B")

        shown.point(at: "B")
        shown.window.layoutIfNeeded()
        #expect(try shown.picture(of: "B") == before)

        // The picture does show the badge.
        shown.show([.group("mac", ["B" - ["b"], "w"])])
        #expect(try shown.picture(of: "B") != before)
    }

    // MARK: A pointer that rests

    @Test func theyFollowTheRowsUnderAPointerThatRests() {
        let rows = (0..<40).map { Outline(stringLiteral: "w\($0)") }
        let shown = Self.shown([.group("mac", ["A" + ["a"], "E" + []] + rows)], height: 300)

        shown.point(at: "E")
        #expect(shown.showingActions == ["E"])

        // Scrolled, by a row and a half and back.
        shown.scroll(to: 48)
        #expect(shown.showingActions.isEmpty)

        shown.scroll(to: 0)
        #expect(shown.showingActions == ["E"])

        // A workspace is made in the folder above it.
        shown.show([.group("mac", ["A" + ["a", "b"], "E" + []] + rows)])
        #expect(shown.showingActions.isEmpty)

        // The folder above it is collapsed.
        shown.show([.group("mac", ["A" - ["a", "b"], "N" + [], "E" + []] + rows)])
        #expect(shown.showingActions == ["E"])
    }

    /// AppKit makes a row's view anew when the row comes back into sight.
    @Test func aFolderThatComesBackIntoSightUnderThePointerShowsThem() {
        let rows = (0..<60).map { Outline(stringLiteral: "w\($0)") }
        let shown = Self.shown([.group("mac", ["A" + rows])], height: 300)

        shown.point(at: "A")
        shown.scroll(to: 1500)
        #expect(shown.showingActions.isEmpty)

        shown.scroll(to: 0)
        #expect(shown.showingActions == ["A"])
    }
}
