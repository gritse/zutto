//
//  TabsRecentSelectionTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// A tab that closes while selected gives the selection back to the tab selected
/// before it, in the old view and in a catalog's workspace.
struct TabsRecentSelectionTests {
    /// One workspace of the old view with tabs 1 to 4, where 4, 1 and 2 were selected
    /// in that order.
    private func makeStateWithTabsSelected() -> WorkspacesState {
        var state = WorkspacesState(workspaces: [.sample(tabs: [1, 2, 3, 4], selected: 3)], selection: 1, createdCount: 1)

        for number in [4, 1, 2] {
            workspacesReduce(state: &state, action: .tabs(.tab(tabID(number), .select), in: 1))
        }

        return state
    }

    private func close(_ tab: WorkspaceTab.ID, in state: inout WorkspacesState) {
        workspacesReduce(state: &state, action: .closing(.runningProcessesChecked(target: .tab(tab), processNames: [])))
    }

    @Test func closingTheSelectedTabSelectsTheOneSelectedBefore() {
        var state = makeStateWithTabsSelected()

        close(tabID(2), in: &state)

        #expect(state.workspaces[0].selectedTab == tabID(1))

        close(tabID(1), in: &state)

        #expect(state.workspaces[0].selectedTab == tabID(4))
    }

    @Test func closingATabThatIsNotSelectedKeepsTheSelection() {
        var state = makeStateWithTabsSelected()

        close(tabID(4), in: &state)

        #expect(state.workspaces[0].selectedTab == tabID(2))
    }

    @Test func theSelectionSkipsATabThatClosed() {
        var state = makeStateWithTabsSelected()

        close(tabID(1), in: &state)
        close(tabID(2), in: &state)

        #expect(state.workspaces[0].selectedTab == tabID(4))
    }

    @Test func withoutATabSelectedBeforeTheNeighbourIsSelected() {
        var state = WorkspacesState(workspaces: [.sample(tabs: [1, 2, 3], selected: 2)], selection: 1, createdCount: 1)

        close(tabID(2), in: &state)

        #expect(state.workspaces[0].selectedTab == tabID(3))
    }

    // MARK: A catalog's workspace

    private static let thirdID = "8F3A1C02-77E4-4B19-9A2B-3C4D5E6F7084"

    /// This Mac's catalog with "build", "test" and "third" in "Work" (1), and "shell"
    /// in "Play" (2), where "test" and then "third" were selected, "test" attached or
    /// as selecting it left it.
    private func makeCatalogWindow(attached: Bool = false) -> WorkspacesState {
        var catalog = CatalogWindowSamples.twoWorkspaces()

        catalog.sessions.append(session(Self.thirdID, named: "third", in: CatalogSamples.workspaceID))

        var state = CatalogWindowSamples.mirrored(catalog)

        if attached {
            state.workspaces[0].tabs[1].relay?.phase = .attached
        }

        for number in [2, 3] {
            workspacesReduce(state: &state, action: .tabs(.tab(tabID(number), .select), in: 1))
        }

        return state
    }

    private func session(_ id: String, named name: String, in workspace: String) -> CatalogSession {
        var session = CatalogSamples.session

        session.id = id
        session.name = name
        session.workspace = workspace
        session.socket = CatalogSamples.socketFolder + "/" + id
        session.claude = nil

        return session
    }

    private func tell(_ event: CatalogEvent, in state: inout WorkspacesState) {
        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, event)))
    }

    /// Closed in another Hangar, through the agent.
    @Test func aCatalogTabClosedElsewhereSelectsTheOneSelectedBefore() {
        var state = makeCatalogWindow()
        let third = session(Self.thirdID, named: "third", in: CatalogSamples.workspaceID)

        tell(.session(CatalogEvent.sessionClosedWord, third, revision: 4), in: &state)

        #expect(state.workspaces[0].tabs.map(\.name) == ["build", "test"])
        #expect(state.workspaces[0].selectedTab == tabID(2))
    }

    /// "test" moves to "Play" and comes back at the front under new ids; closing
    /// "third" then returns to it, not to "build", which takes its place in the strip.
    /// An attached tab's move is told by `moveSession`; one that is not, by the mirror.
    @Test(arguments: [true, false])
    func aMovedCatalogTabKeepsItsPlaceInTheHistory(attached: Bool) {
        var state = makeCatalogWindow(attached: attached)
        var test = session(CatalogWindowSamples.testID, named: "test", in: CatalogWindowSamples.otherWorkspaceID)
        let third = session(Self.thirdID, named: "third", in: CatalogSamples.workspaceID)

        tell(.session(CatalogEvent.sessionMovedWord, test, at: 0, revision: 4), in: &state)

        test.workspace = CatalogSamples.workspaceID
        tell(.session(CatalogEvent.sessionMovedWord, test, at: 0, revision: 5), in: &state)

        #expect(state.workspaces[0].tabs.map(\.name) == ["test", "build", "third"])

        let returned = state.workspaces[0].tabs[0].id

        tell(.session(CatalogEvent.sessionClosedWord, third, revision: 6), in: &state)

        #expect(state.workspaces[0].selectedTab == returned)
    }
}
