//
//  ThisMacAgentVersionTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// This Mac's agent of another version: said in this Mac's words, with Retry, and an
/// older one, as before the older copy hands the catalog over at the first launch
/// after an update, tried again once this Mac's daemon runs.
struct ThisMacAgentVersionTests {
    @Test func anAgentOfAnotherVersionIsSaidInThisMacsWords() {
        #expect(CatalogNote.unreachable(.olderVersion).text == "Zutto Agent on this Mac could not be reached: an older Zutto's agent still keeps this Mac's sessions and has not handed them over yet. This Mac's sessions may still run.")
        #expect(CatalogNote.unreachable(.otherVersion).text == "Zutto Agent on this Mac could not be reached: a newer Zutto's agent keeps this Mac's sessions: update this Zutto. This Mac's sessions may still run.")
    }

    /// An older agent is said with Retry, also while the daemon is looked at, as
    /// before the older copy hands the catalog over: the note goes by itself once
    /// the daemon runs, as the agent is tried again.
    @Test func anOlderAgentIsSaidWithRetryAndTriedAgainOnceTheDaemonRuns() {
        var state = CatalogWindowSamples.connected()

        _ = workspacesReduce(state: &state, action: .catalog(.unreachable(.thisMac, .olderVersion)))

        #expect(state.daemon == .unknown)
        #expect(state.catalogNote == .unreachable(.olderVersion))
        #expect(state.catalogNote?.offersRetry == true)

        let effects = workspacesReduce(state: &state, action: .daemon(.standingChanged(.daemon)))

        #expect(effects.contains(.catalog(.connect(.thisMac))))
        #expect(state.catalogNote == .connecting)
    }
}
