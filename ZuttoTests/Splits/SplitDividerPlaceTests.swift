//
//  SplitDividerPlaceTests.swift
//  ZuttoTests
//

import CoreGraphics
import Testing
@testable import Zutto
@testable import ZuttoRelay

/// Where the panes and a divider are in an area of points, and what a drag asks for.
struct SplitDividerPlaceTests {
    private static let area = CGSize(width: 801, height: 600)

    /// Two panes side by side at a ratio that falls between two points meet on a
    /// whole point, where the divider stands.
    @Test func panesAndTheirDividerMeetOnAWholePoint() {
        let left = ShownPane(id: tabID(1, 1), frame: CGRect(x: 0, y: 0, width: 0.333, height: 1), content: .detached, isDimmed: false, search: nil, imagePasteNote: nil)
        let right = ShownPane(id: tabID(1, 2), frame: CGRect(x: 0.333, y: 0, width: 0.667, height: 1), content: .detached, isDimmed: true, search: nil, imagePasteNote: nil)
        let divider = SplitDividerPlace(split: "", path: [], axis: .horizontal, rect: CGRect(x: 0, y: 0, width: 1, height: 1), ratio: 0.333)

        #expect(left.frame(in: Self.area) == CGRect(x: 0, y: 0, width: 267, height: 600))
        #expect(right.frame(in: Self.area) == CGRect(x: 267, y: 0, width: 534, height: 600))
        #expect(divider.center(in: Self.area) == CGPoint(x: 267, y: 300))
    }

    /// A lying divider of the lower half: its strip is as wide as the half, and a drag
    /// reads the ratio within the half.
    @Test func aLyingDividerReadsADragWithinItsNode() {
        let divider = SplitDividerPlace(split: "", path: [.second], axis: .vertical, rect: CGRect(x: 0.5, y: 0, width: 0.5, height: 1), ratio: 0.5)
        let area = CGSize(width: 800, height: 600)

        #expect(!divider.isStanding)
        #expect(divider.size(in: area, grip: 7) == CGSize(width: 400, height: 7))
        #expect(divider.length(in: area) == 400)
        #expect(divider.center(in: area) == CGPoint(x: 600, y: 300))
        #expect(divider.ratio(at: CGPoint(x: 600, y: 150), in: area) == 0.25)
    }
}
