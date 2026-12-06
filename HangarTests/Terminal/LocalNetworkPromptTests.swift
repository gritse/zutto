//
//  LocalNetworkPromptTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import HangarKit

/// What has macOS ask about the local network looks for services once, also across
/// launches, and the app that hosts the tests never does. Nothing here looks for a
/// service: the looking is handed in.
@MainActor
struct LocalNetworkPromptTests {
    /// User defaults of the test's own, removed afterwards.
    private func withDefaults(_ body: (UserDefaults) throws -> Void) throws {
        let name = "com.secfolder.HangarTests.local-network-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))

        defer {
            defaults.removePersistentDomain(forName: name)
        }

        try body(defaults)
    }

    @Test func systemIsMadeToAskOnceHoweverOftenItIsAskedFor() throws {
        try withDefaults { defaults in
            var browses = 0
            let prompt = BonjourLocalNetworkPrompt(defaults: defaults) { browses += 1 }

            prompt.askOnce()
            prompt.askOnce()
            prompt.askOnce()

            #expect(browses == 1)
        }
    }

    /// That the system was made to ask is kept between launches.
    @Test func systemIsNotMadeToAskAgainAtALaterLaunch() throws {
        try withDefaults { defaults in
            var browses = 0

            BonjourLocalNetworkPrompt(defaults: defaults) { browses += 1 }.askOnce()
            BonjourLocalNetworkPrompt(defaults: defaults) { browses += 1 }.askOnce()

            #expect(browses == 1)
            #expect(defaults.bool(forKey: BonjourLocalNetworkPrompt.askedKey))
        }
    }

    /// A launch that hosts the unit tests must raise no question of the system's.
    @Test func appThatHostsTheTestsAsksTheSystemNothing() {
        #expect(AppDelegate.makeLocalNetworkPrompt() is FakeLocalNetworkPrompt)
    }
}
