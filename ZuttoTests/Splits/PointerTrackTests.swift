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
        let places = [CGPoint(x: 10, y: 20), CGPoint(x: 10, y: 20), CGPoint(x: 11, y: 20), CGPoint(x: 11, y: 20)]
        let moves = places.map { track.moved(to: $0) }

        #expect(moves == [true, false, true, false])
    }
}
