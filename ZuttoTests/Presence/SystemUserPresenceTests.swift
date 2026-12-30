//
//  SystemUserPresenceTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto

/// What the system says of the Mac the tests run on.
@MainActor
struct SystemUserPresenceTests {
    @Test func timeSinceTheLastInputIsATimeAndGoesOn() async throws {
        let presence = SystemUserPresence()
        let first = presence.read()

        try await presence.wait(for: .milliseconds(300))

        let second = presence.read()

        #expect(first.sinceInput >= .zero)
        #expect(second.awake - first.awake >= .milliseconds(250))
        #expect(second.asleep - first.asleep < .seconds(1))

        // Unless somebody touched the Mac meanwhile, which is somebody there.
        if second.sinceInput >= .milliseconds(300) {
            #expect(second.sinceInput - first.sinceInput >= .milliseconds(200))
        }
    }
}
