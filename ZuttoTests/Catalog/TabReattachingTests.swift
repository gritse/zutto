//
//  TabReattachingTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoRelayTestSupport

/// The driver of the tabs that attach again a moment later, on a fake clock.
@MainActor
struct TabReattachingTests {
    @Test func aTabIsDueToAttachAgainAfterItsWait() async {
        let timing = FakeRetryTiming()
        let reattaching = TabReattaching(timing: timing)
        var due: [WorkspaceTab.ID] = []

        reattaching.onDue = { due.append($0) }
        reattaching.reattachLater(tabID(1, 2))
        await waitUntil(timeout: .seconds(30)) { timing.waiting == 1 }

        timing.elapse(.milliseconds(250))
        await waitUntil(timeout: .seconds(30)) { !due.isEmpty }

        #expect(timing.waits == [.milliseconds(250)])
        #expect(reattaching.count == 0)
        #expect(due == [tabID(1, 2)])
    }
}
