//
//  SendPlaceTests.swift
//  ZuttoMobileTests
//

import Testing
@testable import ZuttoMobile

/// Send and the button of a notice take each other's place: which taps are meant for the one that is there.
@MainActor
struct SendPlaceTests {
    @Test func aTapRightAfterTheChangeWasMeantForTheOther() {
        let now = ContinuousClock.now
        var place = SendPlace()

        #expect(place.takesTap(at: now))

        place.change(at: now)

        #expect(!place.takesTap(at: now))
        #expect(!place.takesTap(at: now + .milliseconds(499)))
        #expect(place.takesTap(at: now + MessageDraft.tapDelay))

        // And back.
        place.change(at: now + .seconds(2))

        #expect(!place.takesTap(at: now + .milliseconds(2300)))
        #expect(place.takesTap(at: now + .milliseconds(2500)))
    }
}
