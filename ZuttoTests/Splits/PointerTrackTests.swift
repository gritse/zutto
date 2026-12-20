//
//  PointerTrackTests.swift
//  ZuttoTests
//

import CoreGraphics
import Testing
@testable import Zutto

/// The pointer focuses a pane only when it moves over it: a place said once, as when
/// a pane comes under a pointer that rests, or the same place said again, is no move.
struct PointerTrackTests {
    @Test func onlyASecondPlaceIsAMove() {
        var track = PointerTrack()
        let places = [CGPoint(x: 10, y: 20), CGPoint(x: 10, y: 20), CGPoint(x: 11, y: 20), CGPoint(x: 11, y: 20)]
        let moves = places.map { track.moved(to: $0) }

        #expect(moves == [false, false, true, false])
    }

    @Test func comingBackIsSaidOnceAgain() {
        var track = PointerTrack()

        _ = track.moved(to: CGPoint(x: 10, y: 20))
        track.left()

        let back = track.moved(to: CGPoint(x: 40, y: 20))
        let moved = track.moved(to: CGPoint(x: 41, y: 20))

        #expect(!back)
        #expect(moved)
    }
}
