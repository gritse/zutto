//
//  ThrottleTests.swift
//  HangarTests
//

import Testing
@testable import HangarKit

/// These tests pass the time in, so they wait for nothing.
struct ThrottleTests {
    private let start = ContinuousClock.now

    @Test func firstRequestGoesAhead() {
        var throttle = Throttle<String>(interval: .seconds(2))

        let allowed = throttle.allows("a", at: start)

        #expect(allowed)
    }

    @Test func requestInsideTheStretchIsRefused() {
        var throttle = Throttle<String>(interval: .seconds(2))

        _ = throttle.allows("a", at: start)

        let allowed = throttle.allows("a", at: start + .seconds(1))

        #expect(!allowed)
    }

    @Test func requestAfterTheStretchGoesAhead() {
        var throttle = Throttle<String>(interval: .seconds(2))

        _ = throttle.allows("a", at: start)

        let allowed = throttle.allows("a", at: start + .seconds(2))

        #expect(allowed)
    }

    @Test func refusedRequestDoesNotMakeTheStretchLonger() {
        var throttle = Throttle<String>(interval: .seconds(2))

        _ = throttle.allows("a", at: start)
        _ = throttle.allows("a", at: start + .seconds(1))

        let allowed = throttle.allows("a", at: start + .seconds(2))

        #expect(allowed)
    }

    @Test func otherKeyIsNotHeldBack() {
        var throttle = Throttle<String>(interval: .seconds(2))

        _ = throttle.allows("a", at: start)

        let allowed = throttle.allows("b", at: start)

        #expect(allowed)
    }

    @Test func forgottenKeyGoesAheadAtOnce() {
        var throttle = Throttle<String>(interval: .seconds(2))

        _ = throttle.allows("a", at: start)
        throttle.forget("a")

        let allowed = throttle.allows("a", at: start + .seconds(1))

        #expect(allowed)
    }
}
