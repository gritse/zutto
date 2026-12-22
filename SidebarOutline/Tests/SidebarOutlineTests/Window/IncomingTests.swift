//
//  IncomingTests.swift
//  SidebarOutlineTests
//

import AppKit
import Testing
import UniformTypeIdentifiers
@testable import SidebarOutline

/// Drops of what is dragged from elsewhere in the app, as tabs are.
struct IncomingTests {
    /// As SwiftUI writes it, in lower case.
    private static let type = NSPasteboard.PasteboardType("com.secfolder.zutto.test-tab")

    private let shown = ShownOutline([.group("mac", ["w1", "A" + ["a1"], "w2"])], selection: "w2")
    private let elsewhere = NSView()

    private final class Received {
        var drops: [String] = []
    }

    private let received = Received()

    init() {
        shown.coordinator.actions.incoming = OutlineIncoming(
            type: UTType(exportedAs: "com.secfolder.Zutto.Test-Tab"),
            isTaken: { ["w1", "a1"].contains($0) },
            perform: { [received] data, id in
                received.drops.append(data.map { String(decoding: $0, as: UTF8.self) }.joined(separator: " ") + " on " + id)
            }
        )
        shown.show()
    }

    private func drag() -> FakeDrag {
        FakeDrag(from: elsewhere, type: Self.type, data: Data("tab".utf8))
    }

    /// Also at the margins beside what the row shows, and at its edges.
    @Test(arguments: [2.0, 100, 215], [-15.0, 0, 15]) func itLandsAnywhereOnARowThatTakesIt(x: Double, y: Double) {
        let drag = drag()

        #expect(shown.hover(drag, x: x, y: shown.middle("a1") + y) == .move)
        #expect(shown.outline.rowView(atRow: shown.row("a1"), makeIfNecessary: false)?.isTargetForDropOperation == true)
        #expect(shown.drop(drag))
        #expect(received.drops == ["tab on a1"])
        #expect(!shown.said.contains("moved"))
    }

    @Test(arguments: ["mac", "A", "w2"]) func otherRowsTakeNothing(_ id: String) {
        let drag = drag()

        #expect(shown.hover(drag, x: 100, y: shown.middle(id)) == [])
        #expect(!shown.drop(drag))
        #expect(received.drops.isEmpty)
    }

    @Test func theEmptySpaceTakesNothing() {
        #expect(shown.hover(drag(), x: 100, y: shown.below("w2") + 40) == [])
    }

    /// Each only lands as what it is.
    @Test func aRowIsMovedAndNotDropped() {
        let drag = shown.drag("w2")

        #expect(shown.hover(drag, x: 100, y: shown.middle("a1") + 12) == .move)
        #expect(shown.coordinator.target == .between(parent: "A", before: nil))
        #expect(shown.drop(drag))
        #expect(shown.said == ["moved"])
        #expect(received.drops.isEmpty)
    }

    @Test func whatIsOfAnotherTypeTakesNothing() {
        let drag = FakeDrag(from: elsewhere, type: ShownOutline.dragType)

        #expect(shown.hover(drag, x: 100, y: shown.middle("a1")) == [])
        #expect(!shown.drop(drag))
    }

    @Test func whatOnlyCopiesIsCopied() {
        let drag = drag()

        drag.draggingSourceOperationMask = .copy
        #expect(shown.hover(drag, x: 100, y: shown.middle("a1")) == .copy)
    }

    @Test func theOutlineRegistersForTheTypeInEitherCase() {
        #expect(shown.outline.registeredDraggedTypes.contains(Self.type))
        #expect(shown.outline.registeredDraggedTypes.contains(ShownOutline.dragType))
    }

    /// Another Zutto may add a workspace at any time. The rows stay where the drag found them
    /// until it is dropped, and it lands on the one that was highlighted.
    @Test(arguments: ["above", "below"]) func rowsThatComeMeanwhileWaitForTheDrop(_ place: String) {
        let drag = drag()
        let before = shown.rows

        shown.hover(drag, x: 100, y: shown.middle("a1"))
        shown.show([.group("mac", place == "above" ? ["new", "w1", "A" + ["a1"], "w2"] : ["w1", "A" + ["a1"], "w2", "new"])])
        #expect(shown.rows == before)

        #expect(shown.drop(drag))
        #expect(received.drops == ["tab on a1"])
        #expect(shown.rows == shown.wantedRows)
    }

    @Test func theRowUnderTheDragMayBeGoneWhenItIsDropped() {
        let drag = drag()

        shown.hover(drag, x: 100, y: shown.middle("a1"))
        shown.show([.group("mac", ["w1", "A" + [], "w2"])])

        #expect(!shown.drop(drag))
        #expect(received.drops.isEmpty)
        #expect(shown.rows == shown.wantedRows)
    }

    @Test func whatWaitedIsShownWhenTheDragLeaves() {
        let drag = drag()

        shown.hover(drag, x: 100, y: shown.middle("w2"))
        shown.show([.group("mac", ["w1", "new"])])
        #expect(shown.rows != shown.wantedRows)

        shown.outline.draggingExited(drag)
        #expect(shown.rows == shown.wantedRows)

        shown.show([.group("mac", ["w1"])])
        #expect(shown.rows == shown.wantedRows)
    }

    /// Escape, or the button let go elsewhere: AppKit says that the drag ended, and nothing
    /// else of it.
    @Test func whatWaitedIsShownWhenTheDragEndsWithNoDrop() {
        let drag = drag()

        shown.hover(drag, x: 100, y: shown.middle("a1"))
        shown.show([.group("mac", ["w1", "new"])])
        #expect(shown.rows != shown.wantedRows)

        shown.outline.draggingEnded(drag)
        #expect(shown.rows == shown.wantedRows)
    }

    /// `OutlineView` does not call `super` there, and would have to if AppKit's outline had
    /// such a method.
    @Test func appKitsOutlineIsNotToldThatADragEnded() {
        #expect(!NSOutlineView.instancesRespond(to: #selector(NSDraggingDestination.draggingEnded(_:))))
    }
}
