//
//  ThisMacAgentVersionTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// This Mac's agent of another version: said in this Mac's words, and an older one
/// met while this Mac's daemon is still being looked at, as before the older copy
/// hands the catalog over at the first launch after an update, is no trouble yet.
struct ThisMacAgentVersionTests {
    @Test func anAgentOfAnotherVersionIsSaidInThisMacsWords() {
        #expect(CatalogNote.unreachable(.olderVersion).text == "Zutto Agent on this Mac could not be reached: an older Zutto's agent still keeps this Mac's sessions and has not handed them over yet. This Mac's sessions may still run.")
        #expect(CatalogNote.unreachable(.otherVersion).text == "Zutto Agent on this Mac could not be reached: a newer Zutto's agent keeps this Mac's sessions: update this Zutto. This Mac's sessions may still run.")
    }

    /// While the daemon's standing is not known the window says it connects; once
    /// the daemon runs the agent is tried again, and a daemon that cannot be used
    /// leaves the note with Retry.
    @Test func anOlderAgentWhileTheDaemonIsLookedAtIsSaidAsConnecting() {
        var state = CatalogWindowSamples.connected()

        _ = workspacesReduce(state: &state, action: .catalog(.unreachable(.thisMac, .olderVersion)))

        #expect(state.daemon == .unknown)
        #expect(state.catalogNote == .connecting)

        var unusable = state

        _ = workspacesReduce(state: &unusable, action: .daemon(.standingChanged(.unusable(.noAnswer))))

        #expect(unusable.catalogNote == .unreachable(.olderVersion))

        let effects = workspacesReduce(state: &state, action: .daemon(.standingChanged(.daemon)))

        #expect(effects.contains(.catalog(.connect(.thisMac))))
        #expect(state.catalogNote == .connecting)
    }

    /// Other troubles, and an older agent once the daemon is known, are said at once.
    @Test func otherTroublesAreSaidWhileTheDaemonIsLookedAt() {
        var state = CatalogWindowSamples.connected()

        _ = workspacesReduce(state: &state, action: .catalog(.unreachable(.thisMac, .otherVersion)))

        #expect(state.catalogNote == .unreachable(.otherVersion))

        var known = CatalogWindowSamples.connected()

        known.daemon = .daemon
        _ = workspacesReduce(state: &known, action: .catalog(.unreachable(.thisMac, .olderVersion)))

        #expect(known.catalogNote == .unreachable(.olderVersion))
    }
}
