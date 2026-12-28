//
//  SendPlaceTests.swift
//  ZuttoMobileTests
//

import Testing
@testable import ZuttoMobile

/// Send and the button of a notice take each other's place: which taps are meant for the one that is there.
@MainActor
struct SendPlaceTests {
    private static let send = SendPlace.Look(action: nil, takesInput: true)
    private static let sendTooEarly = SendPlace.Look(action: nil, takesInput: false)
    private static let startAgain = SendPlace.Look(action: .startAgain, takesInput: false)
    private static let tryAgain = SendPlace.Look(action: .tryAgain, takesInput: false)

    private let now = ContinuousClock.now

    @Test func aTapRightAfterTheChangeWasMeantForTheOther() {
        var place = SendPlace()

        #expect(place.takesTap(at: now))

        place.change(from: Self.send, to: Self.tryAgain, at: now)

        #expect(!place.takesTap(at: now))
        #expect(!place.takesTap(at: now + .milliseconds(499)))
        #expect(place.takesTap(at: now + MessageDraft.tapDelay))

        // And back.
        place.change(from: Self.tryAgain, to: Self.send, at: now + .seconds(2))

        #expect(!place.takesTap(at: now + .milliseconds(2300)))
        #expect(place.takesTap(at: now + .milliseconds(2500)))
    }

    /// A tab that starts slowly: Send is there at once, and can be used only later, right under the second tap.
    @Test func aTapRightAfterSendCanBeUsedWasMeantForTheButtonBefore() {
        var place = SendPlace()

        place.change(from: Self.startAgain, to: Self.sendTooEarly, at: now)
        place.change(from: Self.sendTooEarly, to: Self.send, at: now + .seconds(3))

        #expect(!place.takesTap(at: now + .milliseconds(3200)))
        #expect(place.takesTap(at: now + .milliseconds(3500)))
    }

    /// Send that cannot be used any more takes no tap anyway, and what comes in its place counts by itself.
    @Test func onlyWhatCanBeTappedAnewIsAChange() {
        var place = SendPlace()

        place.change(from: Self.send, to: Self.sendTooEarly, at: now)
        #expect(place.takesTap(at: now))

        place.change(from: Self.startAgain, to: Self.tryAgain, at: now)
        #expect(!place.takesTap(at: now))
    }
}
