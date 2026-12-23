//
//  CatalogSplitWindowTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// A catalog's splits in the window: mirrored, every pane on screen attached, the
/// focus left to another pane of the split when the focused one goes, a new pane asked
/// of the agent, and a split dropped on another workspace moved whole.
struct CatalogSplitWindowTests {
    private typealias S = CatalogWindowSamples

    private static let first = CatalogSamples.sessionID
    private static let second = "8F3A1C02-77E4-4B19-9A2B-3C4D5E6F7091"
    private static let third = "8F3A1C02-77E4-4B19-9A2B-3C4D5E6F7092"
    private static let split = "5C0D1E2F-3A4B-4C5D-8E6F-7A8B9C0D1E2F"

    /// "Work" with three sessions, the first two side by side, and "Play" empty.
    private static func catalog() -> Catalog {
        var catalog = CatalogSamples.catalog(revision: 3)

        catalog.items.append(.workspace(CatalogWorkspace(id: S.otherWorkspaceID, number: 4, name: "Play")))

        for id in [second, third] {
            var session = CatalogSamples.session

            session.id = id
            session.socket = CatalogSamples.socketFolder + "/" + id
            session.claude = nil
            catalog.sessions.append(session)
        }

        catalog.splits = [CatalogSplit(id: split, layout: .pair(first, second, direction: .right))]

        return catalog
    }

    @Test func aSplitIsMirroredAndEveryPaneOnScreenAttaches() {
        let state = S.mirrored(Self.catalog())
        let workspace = state.workspaces[0]

        #expect(workspace.splits == Self.catalog().splits)
        #expect(workspace.entries.map(\.panes) == [[tabID(1, 1), tabID(1, 2)], [tabID(1, 3)]])
        #expect(state.shownTabs == [tabID(1, 1), tabID(1, 2)])
        #expect(workspace.tabs.map { $0.relay?.phase } == [.rejoining, .rejoining, .unattached])
    }

    /// The pane focused before it, of another entry, comes after the split's own.
    @Test func theFocusedPaneClosedLeavesTheFocusToItsSplit() {
        var state = S.mirrored(Self.catalog())

        workspacesReduce(state: &state, action: .tabs(.tab(tabID(1, 3), .select), in: 1))
        workspacesReduce(state: &state, action: .tabs(.tab(tabID(1, 1), .select), in: 1))

        #expect(state.workspaces[0].selectedTab == tabID(1, 1))

        var closed = Self.catalog().session(Self.first) ?? CatalogSamples.session

        closed.id = Self.first
        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, .session(CatalogEvent.sessionClosedWord, closed, revision: 4))))

        #expect(state.workspaces[0].selectedTab == tabID(1, 2))
        #expect(state.workspaces[0].splits.isEmpty)
    }

    @Test func aNewPaneIsASessionAfterTheEntrysLastAndTheSplitItGrows() {
        var state = S.mirrored(Self.catalog())

        workspacesReduce(state: &state, action: .tabs(.tab(tabID(1, 2), .select), in: 1))

        let effects = workspacesReduce(state: &state, action: .tabs(.tab(tabID(1, 2), .split(.down)), in: 1))
        let sent = S.sent(effects)

        #expect(sent.map(\.ask) == [CatalogRequest.createWord, CatalogRequest.splitWord])
        #expect(sent.first?.index == 2)
        #expect(sent.first?.workspace == CatalogSamples.workspaceID)

        guard let new = sent.first?.session else {
            Issue.record("no session was asked for")

            return
        }

        #expect(sent.last?.split == Self.split)
        #expect(sent.last?.layout == Self.catalog().splits[0].layout.inserting(new, beside: Self.second, direction: .down))
        #expect(state.workspaces[0].session(of: state.workspaces[0].selectedTab ?? tabID(1, 1)) == new)
        #expect(state.shownTabs.count == 3)
    }

    /// A tab of its own split makes a new split, under an id of the window's.
    @Test func aTabOfItsOwnMakesANewSplit() {
        var state = S.mirrored(Self.catalog())

        workspacesReduce(state: &state, action: .tabs(.tab(tabID(1, 3), .select), in: 1))

        let sent = S.sent(workspacesReduce(state: &state, action: .tabs(.tab(tabID(1, 3), .split(.right)), in: 1)))

        #expect(sent.first?.index == 3)
        #expect(sent.last?.split != nil && sent.last?.split != Self.split)
        #expect(sent.last?.layout == sent.first?.session.map { .pair(Self.third, $0, direction: .right) })
        #expect(state.workspaces[0].splits.count == 2)
    }

    /// One `move`, of its earliest session; the agent takes the rest along.
    @Test func aSplitDroppedOnAnotherWorkspaceIsOneMove() {
        var state = S.mirrored(Self.catalog())

        let effects = workspacesReduce(state: &state, action: .workspace(2, .tabsDropped([tabID(1, 2)])))
        let moves = S.sent(effects).filter { $0.ask == CatalogRequest.moveWord }

        #expect(moves.map(\.session) == [Self.first])
        #expect(moves.first?.workspace == S.otherWorkspaceID)
        #expect(state.workspaces[id: 2]?.splits.map(\.id) == [Self.split])
        #expect(state.workspaces[id: 2]?.tabs.count == 2)
    }

    /// The pane a split tab had focused when the layout was saved goes with it to the
    /// other workspace, under its new id.
    @Test func aKeptPaneGoesWithItsSplit() throws {
        var state = S.mirrored(Self.catalog())

        state.workspaces[0].keptActivePanes = [tabID(1, 2)]
        workspacesReduce(state: &state, action: .workspace(2, .tabsDropped([tabID(1, 2)])))

        let moved = try #require(state.workspaces[id: 2]?.tab(ofSession: Self.second))

        #expect(state.workspaces[0].keptActivePanes.isEmpty)
        #expect(state.workspaces[id: 2]?.keptActivePanes == [moved])
    }

    /// The divider's ratio is asked for as the split's whole layout.
    @Test func aDividerDraggedAsksForTheLayoutOnce() {
        var state = S.mirrored(Self.catalog())

        workspacesReduce(state: &state, action: .splitResized(split: Self.split, path: [], ratio: 0.3))

        #expect(S.sent(workspacesReduce(state: &state, action: .splitResized(split: Self.split, path: [], ratio: 0.25))).isEmpty)
        #expect(state.splitResize?.ratio == 0.25)

        let sent = S.sent(workspacesReduce(state: &state, action: .splitResizeEnded))

        #expect(sent == [.split(id: sent.first?.id ?? 0, split: Self.split, layout: Self.catalog().splits[0].layout.settingRatio(0.25, at: []))])
        #expect(state.workspaces[0].splits[0].layout.settingRatio(0.25, at: []) == state.workspaces[0].splits[0].layout)
    }
}
