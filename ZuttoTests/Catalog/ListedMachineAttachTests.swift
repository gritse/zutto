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

    /// A split's panes on screen stay attached: past the cap the tab shown longest ago
    /// that is not on screen lets go, never a pane of the split shown.
    @Test func aPaneOnScreenIsNeverLetGo() throws {
        var state = Self.macWithTabs(WorkspacesState.machineTabsAttachedAtMost + 1)
        var catalog = try #require(state.catalog.machines[M.mac]?.mirror)
        let first = CatalogSamples.sessionID
        let last = try #require(catalog.sessions.last?.id)

        catalog.splits = [CatalogSplit(id: "5C0D1E2F-3A4B-4C5D-8E6F-7A8B9C0D1E2F", layout: .pair(first, last, direction: .right))]
        catalog.revision = 5
        workspacesReduce(state: &state, action: .catalog(.told(M.mac, .snapshot(catalog))))

        let workspace = try #require(M.macWorkspace(state))
        var lastEffects: [WorkspacesEffect] = []

        state.selection = workspace.id

        for entry in workspace.entries.reversed() {
            let tab = workspace.activePane(of: entry)

            lastEffects = workspacesReduce(state: &state, action: .tabs(.tab(tab, .select), in: workspace.id))

            for pane in entry.panes {
                workspacesReduce(state: &state, action: .tabs(.terminal(pane, .attached(title: nil, status: nil)), in: workspace.id))
            }
        }

        let shown = state.shownTabs
        let letGo = lastEffects.compactMap { effect -> WorkspaceTab.ID? in
            if case .tabs(.letGoOfSession(let tab)) = effect { tab } else { nil }
        }

        #expect(shown.count == 2)
        #expect(!letGo.isEmpty)
        #expect(letGo.allSatisfy { !shown.contains($0) })
        #expect(shown.allSatisfy { state.workspaces[id: workspace.id]?.tabs[id: $0]?.relay?.phase.isConnected == true })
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
