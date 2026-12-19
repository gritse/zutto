//
//  SplitClosingTests.swift
//  ZuttoTests
//

import CoreGraphics
import Foundation
import Testing
@testable import Zutto
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// A pane closed from the window: the close is asked of the agent, laid over the
/// catalog and mirrored at once, so the rest of the split takes the room with no hole,
/// and the focus goes to another pane of it.
struct SplitClosingTests {
    private typealias S = CatalogWindowSamples

    private static let sessions = (1...3).map { String(format: "8F3A1C02-77E4-4B19-9A2B-%012d", $0) }
    private static let split = "5C0D1E2F-3A4B-4C5D-8E6F-7A8B9C0D1E2F"

    /// "Work" with three sessions: the first above, the other two side by side below.
    private static func catalog() -> Catalog {
        var catalog = CatalogSamples.catalog(revision: 3)

        catalog.sessions = sessions.map { id in
            var session = CatalogSamples.session

            session.id = id
            session.socket = CatalogSamples.socketFolder + "/" + id
            session.claude = nil

            return session
        }

        catalog.splits = [CatalogSplit(id: split, layout: .split(
            axis: .vertical,
            ratio: 0.5,
            first: .pane(session: sessions[0]),
            second: .pair(sessions[1], sessions[2], direction: .right)
        ))]

        return catalog
    }

    @Test func aPaneClosedFromTheWindowLeavesNoHole() {
        var state = S.mirrored(Self.catalog())

        for number in 1...3 {
            workspacesReduce(state: &state, action: .tabs(.terminal(tabID(1, number), .attached(title: nil, status: nil)), in: 1))
        }

        // The focus was on the pane beside it before.
        workspacesReduce(state: &state, action: .tabs(.tab(tabID(1, 2), .focusRequested), in: 1))
        workspacesReduce(state: &state, action: .tabs(.tab(tabID(1, 3), .focusRequested), in: 1))

        var effects = workspacesReduce(state: &state, action: .tabs(.tab(tabID(1, 3), .closeRequested), in: 1))

        // Nothing runs in it, which the window may look at first.
        if state.workspaces[0].tabs[id: tabID(1, 3)] != nil {
            effects += workspacesReduce(state: &state, action: .closing(.runningProcessesChecked(target: .tab(tabID(1, 3)), processNames: [])))
        }

        #expect(S.sent(effects).map(\.ask) == [CatalogRequest.closeWord])
        #expect(state.workspaces[0].splits == [CatalogSplit(id: Self.split, layout: .pair(Self.sessions[0], Self.sessions[1], direction: .down))])
        #expect(state.workspaces[0].selectedTab == tabID(1, 2))
        #expect(state.shownPanes?.panes.map(\.frame) == [CGRect(x: 0, y: 0, width: 1, height: 0.5), CGRect(x: 0, y: 0.5, width: 1, height: 0.5)])
    }

    /// Before the mirror, a split's pane whose tab is gone leaves no hole either.
    @Test func aLeafWithoutATabTakesNoRoom() {
        var workspace = Workspace.sample(tabs: [1, 2, 3], selected: 1, splits: [[1, 2, 3]])

        workspace.tabs.removeAll { $0.id == tabID(1, 3) }

        var state = WorkspacesState.sample(ids: [], selection: nil)

        state.workspaces = [workspace]
        state.selection = 1

        #expect(state.shownPanes?.panes.map(\.frame) == [CGRect(x: 0, y: 0, width: 1, height: 0.5), CGRect(x: 0, y: 0.5, width: 1, height: 0.5)])
    }

    /// The strip's close button closes every pane with no tab kept; ⌘W closes the
    /// focused one, the focus going to another pane of the split.
    @Test func closingAnEntryClosesEveryPaneAndClosingAPaneFocusesItsSibling() {
        var workspace = Workspace.sample(tabs: [1, 2, 3, 4], selected: 2, splits: [[2, 3]])

        workspace.recentTabs.note(tabID(1, 4)) { _ in true }
        workspace.recentTabs.note(tabID(1, 2)) { _ in true }

        var all = workspace

        _ = closeTabs([tabID(1, 2), tabID(1, 3)], keeping: nil, in: &all)

        #expect(all.tabs.map(\.id) == [tabID(1, 1), tabID(1, 4)])
        #expect(all.selectedTab == tabID(1, 4))

        _ = closeTabs([tabID(1, 2)], keeping: nil, in: &workspace)

        #expect(workspace.selectedTab == tabID(1, 3))
    }

    /// Close Pane on a pane that runs something asks about the pane.
    @Test func theQuestionForOnePaneIsAboutAPane() {
        var state = S.mirrored(Self.catalog())

        workspacesReduce(state: &state, action: .closing(.runningProcessesChecked(target: .tab(tabID(1, 2)), processNames: ["sleep"])))

        #expect(state.closing.confirmation?.isAboutAPane == true)
        #expect(state.closing.confirmation?.title == "Close This Pane?")
        #expect(state.closing.confirmation?.message == "Closing this pane will end what is running in it: sleep.")
    }

    @Test func theQuestionForOneSplitIsAboutOneTab() {
        let confirmation = CloseConfirmation(target: .tabs([tabID(1, 2), tabID(1, 3)], keeping: nil), processNames: ["sleep"])

        #expect(confirmation.title == "Close This Tab?")
    }
}
