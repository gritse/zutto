//
//  TitleSplitTests.swift
//  ZuttoMobileTests
//

import CoreGraphics
import Testing
@testable import ZuttoMobile

/// The two bubbles a title is during a swipe.
@MainActor
struct TitleSplitTests {
    @Test func oneBubbleHasAllTheRoomBeforeAndAfter() {
        let before = TitleSplit(width: 200, progress: 0)
        let after = TitleSplit(width: 200, progress: -1)

        #expect(before.leaving == 200)
        #expect(before.arriving == 0)
        #expect(after.leaving == 0)
        #expect(after.arriving == 200)
    }

    @Test(arguments: [0.1, 0.3, 0.5, 0.9])
    func bubblesAndTheirGapFillTheRoomToEitherSide(progress: Double) {
        let split = TitleSplit(width: 200, progress: progress)

        #expect(abs(split.leaving + split.arriving + TitleSplit.gap - 200) < 0.001)
        #expect(split == TitleSplit(width: 200, progress: -progress))
    }

    /// Where a new tab would be made, its title can be read already.
    @Test func nameIsSeenWhereTheTabWouldBeMade() {
        let split = TitleSplit(width: 208, progress: -0.4)

        #expect(TitleSplit.opacity(in: split.arriving) > 0.9)
    }
}
