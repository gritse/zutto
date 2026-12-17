//
//  ListedMachineAttachTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// A Mac's tabs attach by the socket its agent told, and no more of them stay attached
/// than its `sshd` takes sessions beside the agent's: the one shown longest ago lets go.
struct ListedMachineAttachTests {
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

    @Test func eachTabShownAttachesAndThePastCapLetsTheOldestGo() throws {
        var state = Self.macWithTabs(WorkspacesState.machineTabsAttachedAtMost + 1)
        let workspace = try #require(M.macWorkspace(state))
        let tabs = workspace.tabs.map(\.id)
        var attached: [WorkspaceTab.ID] = []
        var lastEffects: [WorkspacesEffect] = []

        state.selection = workspace.id

        for tab in tabs {
            lastEffects = workspacesReduce(state: &state, action: .tabs(.tab(tab, .select), in: workspace.id))

            if lastEffects.contains(where: { if case .tabs(.attachSession(tab, _, M.work)) = $0 { true } else { false } }) {
                attached.append(tab)
            }

            // The holder listens and paints the tab.
            workspacesReduce(state: &state, action: .tabs(.terminal(tab, .attached(title: nil, status: nil)), in: workspace.id))
        }

        let first = try #require(tabs.first)

        #expect(attached == tabs)
        #expect(lastEffects.contains(.tabs(.letGoOfSession(first))))
        #expect(state.workspaces[id: workspace.id]?.tabs[id: first]?.relay?.phase == .unattached)
        #expect(state.catalog.machines[M.mac]?.attachOrder.count == WorkspacesState.machineTabsAttachedAtMost)
    }

    /// The agent did not tell the session yet: no socket, which the tab loses as a
    /// session that could not be reached.
    @Test func aSessionTheAgentDidNotTellHasNoSocket() {
        let state = M.both()
        let unknown = SessionID(build: .tests, uuid: UUID())

        #expect(state.catalogSocket(of: unknown, on: M.work) == nil)
        #expect(state.catalogSocket(of: CatalogWindowSamples.session, on: M.work) == CatalogSamples.session.socket)
    }
}
