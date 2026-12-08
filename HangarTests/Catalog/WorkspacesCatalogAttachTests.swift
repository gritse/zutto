//
//  WorkspacesCatalogAttachTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// When a catalog's tabs connect to their sessions, and what this Mac's other tabs are
/// while the window takes this Mac's workspaces from the catalog.
struct WorkspacesCatalogAttachTests {
    private static let session = CatalogWindowSamples.session

    @Test func anEndedSessionInFrontIsStartedAgainAndAttachedOnceItsHolderListens() {
        var catalog = CatalogSamples.catalog(revision: 3)

        catalog.sessions[0].state = .ended

        var state = CatalogWindowSamples.connected()

        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, .snapshot(catalog))))

        // Not attached while the agent has not answered `subscribe`: it starts nothing.
        #expect(state.workspaces[0].tabs[0].relay?.phase == .unattached)

        let effects = workspacesReduce(state: &state, action: .catalog(.replied(.thisMac, .done(id: 1, revision: 3))))
        let restart = CatalogRequest.restart(id: 2, session: CatalogSamples.sessionID)

        #expect(effects.contains(.catalog(.send(.thisMac, restart))))
        #expect(state.workspaces[0].tabs[0].relay?.phase == .rejoining)

        let attached = workspacesReduce(state: &state, action: .catalog(.replied(.thisMac, .done(id: 2, revision: 4))))

        #expect(attached.contains(.tabs(.rejoinSession(tabID(1, 1), Self.session, on: .thisMac))))
    }

    /// A restart the agent refuses leaves the tab saying it has no session, and it is
    /// not asked again by itself.
    @Test func aRefusedStartLosesTheTab() {
        var catalog = CatalogSamples.catalog(revision: 3)

        catalog.sessions[0].state = .ended

        var state = CatalogWindowSamples.mirrored(catalog)

        let effects = workspacesReduce(state: &state, action: .catalog(.replied(.thisMac, .notApplicable(id: 2, "no room"))))

        #expect(state.workspaces[0].tabs[0].relay?.phase == .lost(.unreachable))
        #expect(!effects.contains { if case .catalog(.send(_, let request)) = $0 { request.ask == CatalogRequest.restartWord } else { false } })
    }

    /// Only the tab in front is attached: another workspace's selected tab waits.
    @Test func onlyTheTabInFrontIsAttached() {
        let second = CatalogWorkspace(id: "0C1D2E3F-4A5B-4C6D-8E9F-A0B1C2D3E4F6", number: 4)
        var other = CatalogSamples.session

        other.id = "8F3A1C02-77E4-4B19-9A2B-3C4D5E6F7090"
        other.workspace = second.id

        var catalog = CatalogSamples.catalog(revision: 3)

        catalog.workspaces.append(second)
        catalog.sessions.append(other)

        var state = CatalogWindowSamples.mirrored(catalog)

        #expect(state.workspaces[1].tabs[0].relay?.phase == .unattached)

        let effects = workspacesReduce(state: &state, action: .selectWorkspace(2))

        #expect(effects.contains { if case .tabs(.rejoinSession(tabID(2, 1), _, _)) = $0 { true } else { false } })
        #expect(state.workspaces[0].tabs[0].relay?.phase == .rejoining)
    }

    /// A holder that does not listen yet is tried again a moment later, a limited
    /// number of times; then the tab says it lost its session.
    @Test(arguments: [0, TabRelay.attachTriesAtMost])
    func aHolderThatDoesNotListenIsTriedAgainALimitedNumberOfTimes(tries: Int) {
        var workspace = Workspace(id: 1, number: 1, machine: nil, catalog: CatalogRef(workspace: CatalogSamples.workspaceID))

        workspace.tabs = [WorkspaceTab(id: tabID(1, 1), relay: TabRelay(session: Self.session, phase: .rejoining, attachTries: tries))]
        workspace.selectedTab = tabID(1, 1)

        let result = tabsReduce(workspace: &workspace, config: Config(), action: .terminal(tabID(1, 1), .sessionLost(.unreachable)))

        if tries < TabRelay.attachTriesAtMost {
            #expect(result.effects == [.letGoOfSession(tabID(1, 1)), .reattachLater(tabID(1, 1))])
            #expect(workspace.tabs[0].relay?.attachTries == tries + 1)
        } else {
            #expect(result.effects == [.attachTerminal(tabID(1, 1))])
            #expect(workspace.tabs[0].relay?.phase == .lost(.unreachable))
        }
    }

    /// The workspace to log in to a machine from is this Mac's, outside the catalog:
    /// its tabs are shells of their own, never a session through `start`.
    @Test func aTabOfThisMacOutsideTheCatalogIsAShellOfItsOwn() {
        var state = CatalogWindowSamples.mirrored()

        state.config = Config(values: ["experimental-relay": ["true"]])
        state.workspaces.append(Workspace(id: 9, number: 2, machine: nil))

        let effects = workspacesReduce(state: &state, action: .tabs(.newTabDirectoryChecked(nil), in: 9))

        #expect(effects.contains(.tabs(.startSession(tabID(9, 1), .direct, on: .thisMac))))
        #expect(state.layout.workspaces.isEmpty)
    }

    /// The layout's workspaces of other machines come back; this Mac's are the
    /// catalog's.
    @Test func theLayoutBringsBackOtherMachinesWorkspacesAlone() {
        var state = WorkspacesState()

        state.config = Config(values: ["experimental-relay": ["true"]])
        workspacesReduce(state: &state, action: .windowAppeared)

        let layout = SavedLayout(
            version: SavedLayout.currentVersion,
            workspaces: [
                Workspace.sample(id: 1, tabs: [1]).saved(withDirectories: true),
                Workspace.sample(id: 2, tabs: [1], machine: "Playground").saved(withDirectories: true),
            ],
            selection: 1,
            createdCount: 2
        )

        workspacesReduce(state: &state, action: .layout(.loaded(layout)))

        #expect(state.workspaces.map(\.machine) == ["Playground"])
        #expect(state.selection == nil)
    }

    /// What runs in a tab not attached yet is not known here: closing it asks.
    @Test func closingAWorkspaceWithATabNotShownYetAsksFirst() {
        var state = CatalogWindowSamples.mirrored()

        state.workspaces[0].tabs[0].relay?.phase = .unattached

        let effects = workspacesReduce(state: &state, action: .workspace(1, .closeRequested))

        #expect(effects.contains(.closing(.checkRunningProcesses(.workspace(1), tabs: [tabID(1, 1)], unseen: [tabID(1, 1)]))))
    }

    /// Nothing of a catalog closes while its agent was not reached: the note says so.
    @Test func nothingOfACatalogClosesWhileItsAgentIsNotReached() {
        var state = CatalogWindowSamples.mirrored()

        workspacesReduce(state: &state, action: .catalog(.unreachable(.thisMac, .connectionEnded)))

        let before = state
        let effects = workspacesReduce(state: &state, action: .closing(.runningProcessesChecked(target: .workspace(1), processNames: [])))

        #expect(state.workspaces == before.workspaces)
        #expect(!effects.contains { if case .catalog = $0 { true } else { false } })
    }
}
