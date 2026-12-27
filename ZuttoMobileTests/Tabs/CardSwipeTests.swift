//
//  CardSwipeTests.swift
//  ZuttoMobileTests
//

import CoreGraphics
import Testing
@testable import ZuttoMobile

/// Which swipe closes a card.
@MainActor
struct CardSwipeTests {
    @Test(arguments: [
        (distance: -100.0, speed: 0.0, closes: true),
        (distance: -40.0, speed: 0.0, closes: false),
        (distance: -40.0, speed: -900.0, closes: true),
        // The finger went back before it lifted.
        (distance: -100.0, speed: 400.0, closes: false),
        (distance: 0.0, speed: -900.0, closes: false),
    ])
    func swipeClosesOnlyWhenItGoesFarOrFast(distance: Double, speed: Double, closes: Bool) {
        #expect(CardSwipe.closes(distance: distance, speed: speed, width: 180) == closes)
    }
}
