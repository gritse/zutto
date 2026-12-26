//
//  PointerAfterDragTests.swift
//  ZuttoTests
//

import AppKit
import SwiftTerm
import Testing
@testable import Zutto

/// After a drag the app may take the I-beam for its current pointer while macOS shows the
/// arrow. A terminal sets only a pointer that is not the current one, so the current one
/// is made the arrow first.
@MainActor
struct PointerAfterDragTests {
    private static let start = ContinuousClock.now

    /// The pointer that is current once a terminal was asked for its own, when the I-beam
    /// was before.
    private static func current(after pointer: inout PointerAfterDrag, at now: ContinuousClock.Instant) -> NSCursor {
        NSCursor.iBeam.set()
        pointer.pointerAsked(at: now)

        defer {
            NSCursor.arrow.set()
        }

        return .current
    }

    @Test func withoutADragThePointerIsLeftAlone() {
        var pointer = PointerAfterDrag()

        #expect(Self.current(after: &pointer, at: Self.start) == .iBeam)
    }

    /// macOS's arrow may still come after the first times.
    @Test func thePointerIsSetAnewUntilOnceAfterMacOSIsDone() {
        var pointer = PointerAfterDrag()

        pointer.dragEnded(at: Self.start)

        #expect(Self.current(after: &pointer, at: Self.start) == .arrow)
        #expect(Self.current(after: &pointer, at: Self.start + .milliseconds(12)) == .arrow)
        #expect(Self.current(after: &pointer, at: Self.start + .seconds(3)) == .arrow)
        #expect(Self.current(after: &pointer, at: Self.start + .seconds(4)) == .iBeam)
    }

    /// Both views tell of a drag's end, also of one that was refused or ended elsewhere,
    /// and the pointer they answer is SwiftTerm's.
    @Test(arguments: [true, false])
    func aViewSetsItsPointerAnewAfterADrag(isRelayed: Bool) {
        let view: any TabTerminal = isRelayed ? RelayedTerminalView(frame: .zero) : ZuttoTerminalView(frame: .zero)
        let drag = FakeDrag([])

        defer {
            drag.end()
            NSCursor.arrow.set()
        }

        NSCursor.iBeam.set()

        #expect(view.pointerCursor(modifiers: []) == .iBeam)
        #expect(NSCursor.current == .iBeam)

        view.draggingEnded(drag)

        #expect(view.pointerCursor(modifiers: []) == .iBeam)
        #expect(NSCursor.current == .arrow)
    }
}
