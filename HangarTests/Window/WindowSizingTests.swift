//
//  WindowSizingTests.swift
//  HangarTests
//

import CoreGraphics
import Testing
@testable import Hangar

/// Where a window given a size of its own goes, and how small it can be.
struct WindowSizingTests {
    private static let visible = CGRect(x: 0, y: 30, width: 1024, height: 708)

    @Test func windowThatFitsKeepsItsTopLeftCorner() {
        let current = CGRect(x: 100, y: 200, width: 700, height: 420)

        let frame = WindowSizing.frame(size: CGSize(width: 800, height: 500), keepingTopLeftOf: current, in: Self.visible)

        #expect(frame == CGRect(x: 100, y: 120, width: 800, height: 500))
    }

    @Test func windowThatWouldLeaveTheScreenIsPulledOntoIt() {
        let current = CGRect(x: 600, y: 100, width: 300, height: 200)

        let frame = WindowSizing.frame(size: CGSize(width: 800, height: 500), keepingTopLeftOf: current, in: Self.visible)

        #expect(frame == CGRect(x: 224, y: 30, width: 800, height: 500))
    }

    @Test func windowLargerThanTheScreenIsMadeAsLargeAsItsVisibleFrame() {
        let current = CGRect(x: 100, y: 200, width: 700, height: 420)

        let frame = WindowSizing.frame(size: CGSize(width: 3000, height: 2000), keepingTopLeftOf: current, in: Self.visible)

        #expect(frame == Self.visible)
    }

    @Test func windowAboveTheVisibleFrameComesDownUnderIt() {
        let current = CGRect(x: -50, y: 500, width: 700, height: 420)

        let frame = WindowSizing.frame(size: CGSize(width: 600, height: 400), keepingTopLeftOf: current, in: Self.visible)

        #expect(frame == CGRect(x: 0, y: 338, width: 600, height: 400))
    }

    @Test func sizeSmallerThanTheMinimumIsMadeThatLarge() {
        #expect(WindowSizing.atLeastMinimum(CGSize(width: 300, height: 900), titleBar: 0) == CGSize(width: 480, height: 900))
        #expect(WindowSizing.atLeastMinimum(CGSize(width: 1200, height: 100), titleBar: 0) == CGSize(width: 1200, height: 320))
    }

    /// The minimum is of the content under the title bar, as the root view's is.
    @Test func minimumLeavesOutTheTitleBar() {
        #expect(WindowSizing.atLeastMinimum(CGSize(width: 300, height: 100), titleBar: 32) == CGSize(width: 480, height: 352))
    }

    @Test func sizeIsRoundedUpToWholePoints() {
        #expect(WindowSizing.atLeastMinimum(CGSize(width: 800.2, height: 500.5), titleBar: 32) == CGSize(width: 801, height: 501))
    }

    @Test func defaultFitsAboveTheMinimum() {
        let size = WindowSizing.atLeastMinimum(WindowSizing.defaultSceneSize, titleBar: WindowSizing.titleBarHeight)

        #expect(size == WindowSizing.defaultSceneSize)
    }
}
