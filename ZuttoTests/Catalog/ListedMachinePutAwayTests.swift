//
//  ListedMachinePutAwayTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The window puts a tab away, back to waiting to be shown, only while the tab is
/// attached or attaching: one that waits for its machine, or says that its session is
/// lost, is never put away, by the limit of attached tabs or by its session's move.
/// The rule itself takes any tab (`SessionAttachment.putAway`).
struct ListedMachinePutAwayTests {
    private typealias M = ListedMachineSamples

    /// The Mac's catalog with one workspace of this many sessions, mirrored.
    private static func macWithTabs(_ count: Int) -> WorkspacesState {
        var state = M.both()
        var catalog = CatalogSamples.catalog(revision: 3)

        for number in 1..<count {
            var session = CatalogSamples.session

            session.id = String(format: "8F3A1C02-77E4-4B19-9A2B-%012d", number)
            session.socket = "/tmp/" + session.id
            catalog.sessions.append(session)
        }

        catalog.revision = 4
        workspacesReduce(state: &state, action: .catalog(.told(M.mac, .snapshot(catalog))))

        return state
    }

    @Test(arguments: [TabRelayPhase.reconnecting(hasView: true), .reconnecting(hasView: false), .lost(.connectionLost), .lost(.replaced)])
    func theLimitOfAttachedTabsNeverPutsAwayATabThatWaitsOrIsLost(phase: TabRelayPhase) throws {
        let most = WorkspacesState.machineTabsAttachedAtMost
        var state = Self.macWithTabs(most + 2)
        let workspace = try #require(M.macWorkspace(state))
        let tabs = workspace.tabs.map(\.id)
        let first = try #require(tabs.first)

        state.selection = workspace.id

        func show(_ tab: WorkspaceTab.ID) -> [WorkspacesEffect] {
            let effects = workspacesReduce(state: &state, action: .tabs(.tab(tab, .select), in: workspace.id))

            workspacesReduce(state: &state, action: .tabs(.terminal(tab, .attached(title: nil, status: nil)), in: workspace.id))

            return effects
        }

        for tab in tabs.prefix(most) {
            _ = show(tab)
        }

        // The tab shown longest ago does not count as attached any more.
        state.workspaces[id: workspace.id]?.tabs[id: first]?.relay?.phase = phase

        let ninth = show(tabs[most])
        let tenth = show(tabs[most + 1])

        #expect(!ninth.contains { if case .tabs(.letGoOfSession) = $0 { true } else { false } })
        #expect(tenth.contains(.tabs(.letGoOfSession(tabs[1]))))
        #expect(!tenth.contains(.tabs(.letGoOfSession(first))))
        #expect(state.workspaces[id: workspace.id]?.tabs[id: first]?.relay?.phase == phase)
        #expect(state.workspaces[id: workspace.id]?.tabs[id: tabs[1]]?.relay?.phase == .unattached)
    }

    @Test(arguments: [TabRelayPhase.reconnecting(hasView: true), .reconnecting(hasView: false), .lost(.connectionLost), .lost(.replaced)])
    func aTabThatWaitsOrIsLostKeepsItsPhaseWhenItsSessionMoves(phase: TabRelayPhase) throws {
        var catalog = CatalogWindowSamples.twoWorkspaces()
        var state = CatalogWindowSamples.mirrored(catalog)

        func tab(of session: String) -> WorkspaceTab? {
            state.allTabs.first { $0.relay?.session?.name == session }
        }

        let old = try #require(tab(of: CatalogWindowSamples.testID))

        state.workspaces[id: old.id.workspace]?.tabs[id: old.id]?.relay?.phase = phase

        let index = try #require(catalog.sessions.firstIndex { $0.id == CatalogWindowSamples.testID })

        catalog.sessions[index].workspace = CatalogWindowSamples.otherWorkspaceID
        catalog.revision += 1

        let effects = workspacesReduce(state: &state, action: .catalog(.told(.thisMac, .snapshot(catalog))))
        let moved = try #require(tab(of: CatalogWindowSamples.testID))

        #expect(moved.id.workspace != old.id.workspace)
        #expect(effects.contains(.tabs(.moveSession(old.id, to: moved.id))))
        #expect(!effects.contains(.tabs(.letGoOfSession(old.id))))
        #expect(moved.relay?.phase == phase)
    }
}
