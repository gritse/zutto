//
//  ListedMachineTryAgainTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// A tab the person has tried again tries a full round: a start the agent refused
/// spends none of its tries, and Reconnect counts them anew.
struct ListedMachineTryAgainTests {
    private typealias M = ListedMachineSamples

    /// A start the agent refused is a loss, with no try counted for it: when the
    /// person has the tab tried again and its holder does not listen yet, it tries
    /// again a moment later, as any tab does.
    @Test func aRefusedStartSpendsNoTries() throws {
        var state = M.both()
        let workspace = try #require(M.macWorkspace(state))
        let tab = try #require(workspace.selectedTab)
        var ended = CatalogSamples.session

        state.selection = workspace.id
        ended.state = .ended
        ended.endReason = .exited
        workspacesReduce(state: &state, action: .catalog(.told(M.mac, .session(CatalogEvent.sessionEndedWord, ended, revision: 4))))

        let asked = workspacesReduce(state: &state, action: .tabs(.tab(tab, .startAgain), in: workspace.id))
        let restart = try #require(CatalogWindowSamples.sent(asked, to: M.mac).first { $0.ask == CatalogRequest.restartWord })

        workspacesReduce(state: &state, action: .catalog(.replied(M.mac, .refused(id: restart.id, "no"))))

        let relay = M.macWorkspace(state)?.tabs[id: tab]?.relay

        #expect(relay?.phase == .lost(.unreachable))
        #expect(relay?.attachTries == 0)
    }

    /// The machine's Reconnect is the person's word: a tab that lost its session
    /// waits to be shown, whatever it had tried before.
    @Test func theMachinesReconnectCountsALostTabsTriesAnew() throws {
        var state = M.both()
        let workspace = try #require(M.macWorkspace(state))
        let tab = try #require(workspace.selectedTab)
        let session = try #require(workspace.tabs[id: tab]?.relay?.session)

        // Not on screen, so that it is not attached at once.
        state.selection = try #require(M.thisMacsWorkspace(state)).id
        state.workspaces[id: workspace.id]?.tabs[id: tab]?.relay = TabRelay(session: session, phase: .lost(.noAnswer), attachTries: 7)

        workspacesReduce(state: &state, action: .machine(.machine("Work"), .reconnect))

        let relay = M.macWorkspace(state)?.tabs[id: tab]?.relay

        #expect(relay?.phase == .unattached)
        #expect(relay?.attachTries == 0)
    }
}
