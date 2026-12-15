//
//  UpdateSettingsTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto

/// Which channels the updater is allowed, and which looks for a new version may go ahead.
struct UpdateSettingsTests {
    @Test func stableAllowsTheDefaultChannelAlone() {
        #expect(UpdateSettings(channel: .stable).allowedChannels == [])
    }

    @Test func betaAllowsTheBetaChannelToo() {
        #expect(UpdateSettings(channel: .beta).allowedChannels == ["beta"])
    }

    @Test func checkingAutomaticallyAllowsBothKindsOfCheck() {
        let settings = UpdateSettings(checksAutomatically: true)

        #expect(settings.allows(.byHand))
        #expect(settings.allows(.scheduled))
    }

    @Test func offRefusesAScheduledCheckAndTakesOneByHand() {
        let settings = UpdateSettings(checksAutomatically: false)

        #expect(settings.allows(.byHand))
        #expect(!settings.allows(.scheduled))
    }
}
