//
//  IncomingTests.swift
//  SidebarOutlineTests
//

import AppKit
import Testing
@testable import SidebarOutline

/// Drops of what is dragged from elsewhere in the app, as tabs are.
struct IncomingTests {
    private static let type = NSPasteboard.PasteboardType("test.tab")

    private let shown = ShownOutline([.group("mac", ["w1", "A" + ["a1"], "w2"])], selection: "w2")
    private let elsewhere = NSView()

    private final class Received {
        var drops: [String] = []
    }

    private let received = Received()

    init() {
        shown.coordinator.actions.incoming = OutlineIncoming(
            type: Self.type,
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
}
