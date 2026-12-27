//
//  ArrowDragTests.swift
//  ZuttoMobileTests
//

import CoreGraphics
import Testing
import ZuttoEngine
@testable import ZuttoMobile

/// A finger on the arrow pad.
@MainActor
struct ArrowDragTests {
    private func held() -> ArrowDrag {
        var drag = ArrowDrag()

        _ = drag.finishHold()

        return drag
    }

    /// The arrows pressed on a way up and down, by how far up the finger is at each step.
    private func pressed(_ way: [CGFloat], _ drag: inout ArrowDrag) -> [TerminalInput] {
        way.compactMap { drag.move(to: CGSize(width: 0, height: -$0)) }
    }

    @Test func fingerPressesNothingBeforeItWasHeld() {
        var drag = ArrowDrag()

        #expect(pressed([10, 30, 90, 40], &drag).isEmpty)

        // Where it is by then is still the middle.
        #expect(drag.finishHold() == nil)
        #expect(pressed([44], &drag).isEmpty)
        #expect(pressed([50], &drag) == [.up])
    }

    /// It is felt at once that the pad has the finger, which goes on at once then.
    @Test func fingerThatIsOutAlreadyPressesOnceItWasHeld() {
        var drag = ArrowDrag()

        #expect(pressed([30, 60, 70], &drag).isEmpty)
        #expect(drag.finishHold() == .up)
        #expect(pressed([72, 80], &drag).isEmpty)
    }

    @Test func leavingTheMiddlePressesOnceAndStayingThereNothingMore() {
        var drag = held()

        // A thumb that is only put down rolls a little.
        #expect(pressed([0, 10, 24, 40], &drag).isEmpty)
        #expect(pressed([50], &drag) == [.up])
        #expect(pressed([52, 56, 50, 60, 76, 72, 90], &drag).isEmpty)
        #expect(!drag.isRepeating)
    }

    @Test func backAndForthPressesEachTimeTheFingerGoesOut() {
        var drag = held()

        #expect(pressed([50, 76, 48, 76, 50, 80, 52, 78], &drag) == [.up, .up, .up, .up])
        #expect(!drag.isRepeating)
    }

    /// A finger never stands quite still.
    @Test func tremblingPressesNothing() {
        var drag = held()

        #expect(pressed([56, 68, 50, 66, 52, 70, 50], &drag) == [.up])
    }

    @Test func farOutTheArrowIsPressedOnAndOnUntilTheFingerComesBack() {
        var drag = held()

        #expect(pressed([50, 100, 142], &drag) == [.up])
        #expect(!drag.isRepeating)

        #expect(pressed([146], &drag).isEmpty)
        #expect(drag.isRepeating)

        // Not at the first step back.
        #expect(pressed([134, 124], &drag).isEmpty)
        #expect(drag.isRepeating)

        #expect(pressed([116], &drag).isEmpty)
        #expect(!drag.isRepeating)
        #expect(drag.arrow == .up)
    }

    /// The screen's edge is near there.
    @Test func toTheRightLessIsFar() {
        var drag = held()

        #expect(drag.move(to: CGSize(width: 50, height: 0)) == .right)
        #expect(!drag.isRepeating)

        #expect(drag.move(to: CGSize(width: 64, height: 0)) == nil)
        #expect(drag.isRepeating)

        #expect(drag.move(to: CGSize(width: 52, height: 0)) == nil)
        #expect(!drag.isRepeating)
    }

    @Test func toTheLeftALittleLessIsFar() {
        var drag = held()

        #expect(drag.move(to: CGSize(width: -50, height: 0)) == .left)
        #expect(drag.move(to: CGSize(width: -105, height: 0)) == nil)
        #expect(!drag.isRepeating)

        #expect(drag.move(to: CGSize(width: -112, height: 0)) == nil)
        #expect(drag.isRepeating)

        #expect(drag.move(to: CGSize(width: -90, height: 0)) == nil)
        #expect(!drag.isRepeating)
    }

    @Test func anotherSideIsAnotherArrow() {
        var drag = held()

        // Through the middle.
        #expect(pressed([50, 10, -10, -50], &drag) == [.up, .down])

        // And around it.
        #expect(drag.move(to: CGSize(width: 60, height: 50)) == nil)
        #expect(drag.move(to: CGSize(width: 80, height: 48)) == .right)
    }

    @Test func pressesOnAndOnAreSlowAtFirst() {
        #expect(ArrowDrag.pause(before: 0) == .milliseconds(280))
        #expect(ArrowDrag.pause(before: 3) < ArrowDrag.pause(before: 1))
        #expect(ArrowDrag.pause(before: 100) == .milliseconds(55))
    }
}
