//
//  PointerTrackTests.swift
//  ZuttoTests
//

import CoreGraphics
import Testing
@testable import Zutto

/// The pointer focuses a pane only when it moves over it: the same place said again,
/// as when a menu closes over a pointer that rests, is no move.
struct PointerTrackTests {
    @Test func theSamePlaceAgainIsNoMove() {
        var track = PointerTrack()

        #expect(track.moved(to: CGPoint(x: 10, y: 20)))
        #expect(!track.moved(to: CGPoint(x: 10, y: 20)))
        #expect(track.moved(to: CGPoint(x: 11, y: 20)))
        #expect(!track.moved(to: CGPoint(x: 11, y: 20)))
    }
}
