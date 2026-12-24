//
//  CatalogArrangingWindowTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// Split tabs arranged in a window of this Mac's catalog: what each arrangement asks
/// of the agent, laid over the catalog and shown at once, and that one that changes
/// nothing asks nothing.
struct CatalogArrangingWindowTests {
    private typealias S = CatalogWindowSamples

    private static func id(_ number: Int) -> String {
        S.sessionID(number)
    }

    private static func pane(_ number: Int) -> CatalogSplitNode {
        .pane(session: id(number))
    }

    private static func send(_ action: TabAction, to tab: WorkspaceTab.ID, in state: inout WorkspacesState) -> [CatalogRequest] {
        S.sent(workspacesReduce(state: &state, action: .tabs(.tab(tab, action), in: tab.workspace)))
    }

    @Test func movingAPaneAsksForTheSplitsNewLayout() throws {
        var state = S.mirrored(S.sessions(3, splits: [[1, 2]]))
        let sent = Self.send(.movePane(.left), to: tabID(1, 2), in: &state)
        let split = try #require(state.workspaces[0].splits.first)

        #expect(sent.map(\.ask) == [CatalogRequest.splitWord])
        #expect(sent.first?.layout == .pair(Self.id(2), Self.id(1), direction: .right))
        #expect(split.layout == .pair(Self.id(2), Self.id(1), direction: .right))
    }

    @Test func aMoveThatChangesNothingAsksNothing() {
        var state = S.mirrored(S.sessions(3, splits: [[1, 2]]))

        #expect(Self.send(.movePane(.left), to: tabID(1, 1), in: &state).isEmpty)
        #expect(Self.send(.movePane(.left), to: tabID(1, 3), in: &state).isEmpty)
    }

    /// The pane is taken out of the split, then moved to right after the split's last
    /// other session, and focused.
    @Test func aPaneMovedToANewTabStandsRightAfterTheSplit() {
        var state = S.mirrored(S.sessions(4, splits: [[1, 2, 3]]))
        let sent = Self.send(.movePaneToNewTab, to: tabID(1, 2), in: &state)

        #expect(sent.map(\.ask) == [CatalogRequest.splitWord, CatalogRequest.moveWord])
        #expect(sent.first?.layout == .split(axis: .vertical, ratio: 0.5, first: Self.pane(1), second: Self.pane(3)))
        #expect(sent.last?.session == Self.id(2))
        #expect(sent.last?.index == 2)
        #expect(state.workspaces[0].entries.map(\.panes) == [[tabID(1, 1), tabID(1, 3)], [tabID(1, 2)], [tabID(1, 4)]])
        #expect(state.workspaces[0].selectedTab == tabID(1, 2))
    }

    /// A pane that is not focused, moved out, is focused and given the keyboard.
    @Test func aPaneMovedOutIsFocusedAndGivenTheKeyboard() {
        var state = S.mirrored(S.sessions(3, splits: [[1, 2, 3]]))
        let effects = workspacesReduce(state: &state, action: .tabs(.tab(tabID(1, 2), .movePaneToNewTab), in: 1))

        #expect(state.focusedTab == tabID(1, 2))
        #expect(effects.contains(.tabs(.focusTerminal(tabID(1, 2)))))
    }

    /// The split's last session moved out needs no `move`: it stands after the rest.
    @Test func theSplitsLastSessionMovedOutNeedsNoMove() {
        var state = S.mirrored(S.sessions(3, splits: [[1, 2, 3]]))

        #expect(Self.send(.movePaneToNewTab, to: tabID(1, 3), in: &state).map(\.ask) == [CatalogRequest.splitWord])
    }

    /// Of two panes, the split goes: one pane is no split.
    @Test func aPaneMovedOutOfAPairUndoesTheSplit() {
        var state = S.mirrored(S.sessions(2, splits: [[1, 2]]))
        let sent = Self.send(.movePaneToNewTab, to: tabID(1, 1), in: &state)

        #expect(sent.map(\.ask) == [CatalogRequest.splitWord, CatalogRequest.moveWord])
        #expect(sent.first?.layout == nil)
        #expect(state.workspaces[0].splits.isEmpty)
        #expect(state.workspaces[0].tabs.map(\.relay?.session?.name) == [Self.id(2), Self.id(1)])
    }

    @Test func unsplittingAsksForTheSplitToGo() {
        var state = S.mirrored(S.sessions(3, splits: [[1, 2, 3]]))
        let sent = Self.send(.unsplitAll, to: tabID(1, 2), in: &state)

        #expect(sent.map(\.ask) == [CatalogRequest.splitWord])
        #expect(sent.first?.layout == nil)
        #expect(state.workspaces[0].entries.count == 3)
    }

    /// Two tabs: a new split, the clicked tab on the left, the other's session moved
    /// right after it.
    @Test func twoTabsMergeIntoANewSplitAtTheFirstsPlace() {
        var state = S.mirrored(S.sessions(3))
        let sent = Self.send(.merge(with: tabID(1, 3)), to: tabID(1, 1), in: &state)

        #expect(sent.map(\.ask) == [CatalogRequest.splitWord, CatalogRequest.moveWord])
        #expect(sent.first?.layout == .pair(Self.id(1), Self.id(3), direction: .right))
        #expect(sent.last?.session == Self.id(3))
        #expect(sent.last?.index == 1)
        #expect(state.workspaces[0].entries.map(\.panes) == [[tabID(1, 1), tabID(1, 3)], [tabID(1, 2)]])
    }

    /// A tab merged with a split takes the split's id, the split on its right.
    @Test func aTabMergedWithASplitTakesTheSplitsID() {
        var state = S.mirrored(S.sessions(3, splits: [[2, 3]]))
        let split = state.workspaces[0].splits[0]
        let sent = Self.send(.merge(with: tabID(1, 2)), to: tabID(1, 1), in: &state)

        #expect(sent.map(\.ask) == [CatalogRequest.splitWord])
        #expect(sent.first?.split == split.id)
        #expect(sent.first?.layout == .split(axis: .horizontal, ratio: 0.5, first: Self.pane(1), second: split.layout))
    }

    /// A split clicked and a tab chosen: the split keeps its id, the tab's session is
    /// moved right after it.
    @Test func aSplitMergedWithATabKeepsItsID() {
        var state = S.mirrored(S.sessions(4, splits: [[1, 2]]))
        let split = state.workspaces[0].splits[0]
        let sent = Self.send(.merge(with: tabID(1, 4)), to: tabID(1, 1), in: &state)

        #expect(sent.map(\.ask) == [CatalogRequest.splitWord, CatalogRequest.moveWord])
        #expect(sent.first?.split == split.id)
        #expect(sent.first?.layout == .split(axis: .horizontal, ratio: 0.5, first: split.layout, second: Self.pane(4)))
        #expect(sent.last?.session == Self.id(4))
        #expect(sent.last?.index == 2)
    }

    /// The chosen tab stands before the clicked one: the clicked one keeps its place,
    /// as the chosen one's session is moved after it.
    @Test func theClickedTabKeepsItsPlaceWhenTheChosenOneStandsBefore() {
        var state = S.mirrored(S.sessions(3))
        let sent = Self.send(.merge(with: tabID(1, 1)), to: tabID(1, 3), in: &state)

        #expect(sent.map(\.ask) == [CatalogRequest.splitWord, CatalogRequest.moveWord])
        #expect(sent.first?.layout == .pair(Self.id(3), Self.id(1), direction: .right))
        #expect(sent.last?.session == Self.id(1))
        #expect(sent.last?.index == 2)
        #expect(state.workspaces[0].entries.map(\.panes) == [[tabID(1, 2)], [tabID(1, 3), tabID(1, 1)]])
    }

    /// Two splits: the other one goes first, as a session is a pane of one split.
    @Test func twoSplitsMergeIntoTheFirsts() {
        var state = S.mirrored(S.sessions(4, splits: [[1, 2], [3, 4]]))
        let first = state.workspaces[0].splits[0]
        let second = state.workspaces[0].splits[1]
        let sent = Self.send(.merge(with: tabID(1, 3)), to: tabID(1, 1), in: &state)

        #expect(sent.map(\.ask) == [CatalogRequest.splitWord, CatalogRequest.splitWord])
        #expect(sent.first?.split == second.id)
        #expect(sent.first?.layout == nil)
        #expect(sent.last?.split == first.id)
        #expect(sent.last?.layout == .split(axis: .horizontal, ratio: 0.5, first: first.layout, second: second.layout))
        #expect(state.workspaces[0].entries.count == 1)
    }

    /// More panes than a split takes are not merged, and not offered.
    @Test func tabsThatWouldHaveTooManyPanesAreNotMerged() {
        var state = S.mirrored(S.sessions(9, splits: [[1, 2, 3, 4, 5], [6, 7, 8, 9]]))

        #expect(Self.send(.merge(with: tabID(1, 6)), to: tabID(1, 1), in: &state).isEmpty)
        #expect(state.tabStrip?.first?.mergeTargets.isEmpty == true)
    }

    /// The strip's menu of a split: the other entries to merge with, by their labels,
    /// and Unsplit All.
    @Test func theStripOffersMergingAndUnsplitting() throws {
        let state = S.mirrored(S.sessions(3, splits: [[1, 2]]))
        let entries = try #require(state.tabStrip)

        #expect(entries.map(\.offersArranging) == [true, true])
        #expect(entries.map(\.canUnsplit) == [true, false])
        #expect(entries[0].mergeTargets == [tabID(1, 3)])
        #expect(entries[1].mergeTargets == [tabID(1, 1)])
        #expect(state.tabStripMergeTargets.map(\.label) == ["1. " + entries[0].menuLabel, "2. " + entries[1].menuLabel])
        #expect(entries[1].mergeTargets(among: state.tabStripMergeTargets).map(\.id) == [tabID(1, 1)])
    }

    /// Before the agent answers nothing is offered or asked.
    @Test func nothingIsArrangedBeforeTheAgentAnswers() {
        var state = S.mirrored(S.sessions(3, splits: [[1, 2]]))

        state.catalog.machines[.thisMac]?.phase = .connecting

        #expect(!state.allows(.unsplit(tabID(1, 1))))
        #expect(state.paneMenu(for: tabID(1, 1)) == PaneMenu(isInASplit: true))
        #expect(state.tabStrip?.first?.offersArranging == false)
    }
}
