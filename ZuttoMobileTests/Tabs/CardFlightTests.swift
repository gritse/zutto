//
//  CardFlightTests.swift
//  ZuttoMobileTests
//

import CoreGraphics
import Testing
@testable import ZuttoMobile

/// A card that is swiped away, and its tab.
@MainActor
struct CardFlightTests {
    @Test func aCardFollowsTheFingerToTheLeftAlone() {
        let flight = CardFlight()

        flight.move(to: -40)
        #expect(flight.offset == -40)

        flight.move(to: 30)
        #expect(flight.offset == 0)
    }

    /// Where SwiftUI never said that the card was gone, its tab stayed open.
    @Test func aTabIsClosedWithoutTheEndOfTheAnimation() async {
        var closed = 0
        var ends: [() -> Void] = []
        let flight = CardFlight(animate: EndingAnimation { _, change, end in
            change()
            ends.append(end)
        })

        flight.leave(width: 100) { closed += 1 }

        #expect(flight.offset == -150)
        #expect(closed == 0)
        #expect(await eventually { closed == 1 })

        // Its machine may have refused: the card is there again.
        #expect(await eventually { flight.offset == 0 })

        // The end that comes late closes nothing.
        ends[0]()
        #expect(closed == 1)
    }
}
