//
//  RemoteMacEditingTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// What is asked of a Mac's agent, and nothing while it is not reached; a tab another
/// Hangar took, taken back with a button and by nothing else.
struct RemoteMacEditingTests {
    private typealias M = RemoteMacSamples

    // MARK: Edits

    @Test func renamingAMacsWorkspaceAsksItsAgent() throws {
        var state = M.both()
        let workspace = try #require(M.macWorkspace(state))
        let rename = CatalogRequest.rename(id: 2, workspace: CatalogSamples.workspaceID, to: "Elsewhere")

        let effects = workspacesReduce(state: &state, action: .workspace(workspace.id, .rename("Elsewhere")))

        #expect(effects == [.catalog(.send(M.mac, rename))])
        #expect(M.macWorkspace(state)?.name == "Elsewhere")
        #expect(M.thisMacsWorkspace(state)?.name == "Work")
    }

    @Test func nothingOfAMacIsChangedOrClosedWhileItsAgentIsNotReached() throws {
        var state = M.both()
        let workspace = try #require(M.macWorkspace(state))

        state.catalog.machines[M.mac]?.phase = .unreachable(.connectionEnded)

        let before = state
        let renamed = workspacesReduce(state: &state, action: .workspace(workspace.id, .rename("Elsewhere")))
        let added = workspacesReduce(state: &state, action: .machine(.machine("Work"), .newWorkspace))

        #expect(renamed.isEmpty)
        #expect(added.isEmpty)
        #expect(state.workspaces == before.workspaces)
    }

    @Test func aNewWorkspaceOnTheMacIsAskedOfItsAgent() {
        var state = M.both()

        let effects = workspacesReduce(state: &state, action: .machine(.machine("Work"), .newWorkspace))
        let sent = CatalogWindowSamples.sent(effects)

        let machines = effects.compactMap { effect -> CatalogMachine? in
            if case .catalog(.send(let machine, _)) = effect { machine } else { nil }
        }

        #expect(sent.map(\.ask) == [CatalogRequest.createWord, CatalogRequest.createWord])
        #expect(machines == [M.mac, M.mac])
        #expect(state.workspaces.filter { $0.machine == "Work" }.count == 2)
    }

    // MARK: Take back

    @Test func aTabAnotherHangarTookIsTakenBackWithTheButton() throws {
        var state = M.both()
        let workspace = try #require(M.macWorkspace(state))
        let tab = try #require(workspace.selectedTab)
        state.selection = workspace.id
        state.workspaces[id: workspace.id]?.tabs[id: tab]?.relay?.phase = .lost(.replaced)

        #expect(state.selectedWorkspace?.selectedTabTakenByAnotherHangar == tab)

        let effects = workspacesReduce(state: &state, action: .tabs(.tab(tab, .reconnect), in: workspace.id))

        #expect(effects.contains(.tabs(.letGoOfSession(tab))))
        #expect(effects.contains(.tabs(.attachSession(tab, socket: CatalogSamples.session.socket, on: M.work))))
        #expect(state.selectedWorkspace?.tabs[id: tab]?.relay?.phase == .rejoining)
        #expect(state.selectedWorkspace?.selectedTabTakenByAnotherHangar == nil)
    }

    /// Decision 4: a taken tab is not taken back by being shown again.
    @Test func aTabAnotherHangarTookIsNotTakenBackByItself() throws {
        var state = M.both()
        let workspace = try #require(M.macWorkspace(state))
        let tab = try #require(workspace.selectedTab)

        state.workspaces[id: workspace.id]?.tabs[id: tab]?.relay?.phase = .lost(.replaced)

        let effects = workspacesReduce(state: &state, action: .selectWorkspace(workspace.id))

        #expect(!effects.contains { if case .tabs(.attachSession) = $0 { true } else { false } })
        #expect(state.selectedWorkspace?.selectedTabTakenByAnotherHangar == tab)
    }

    /// Reconnect on the header tries the agent and the tabs again, and leaves a tab
    /// another Hangar took alone: only its button takes it back.
    @Test func reconnectOnTheHeaderLeavesATakenTabAlone() throws {
        var state = M.both()
        let workspace = try #require(M.macWorkspace(state))
        let tab = try #require(workspace.selectedTab)

        state.selection = workspace.id
        state.workspaces[id: workspace.id]?.tabs[id: tab]?.relay?.phase = .lost(.replaced)

        let effects = workspacesReduce(state: &state, action: .machine(.machine("Work"), .reconnect))

        #expect(effects.isEmpty)
        #expect(state.selectedWorkspace?.selectedTabTakenByAnotherHangar == tab)
    }
}
