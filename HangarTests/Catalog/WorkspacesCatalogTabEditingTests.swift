//
//  WorkspacesCatalogTabEditingTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// What the person changes of a catalog's tabs: a name, and the order of a strip.
///
/// The window shows "Work" (1) with "build" (1, 1), in front, and "test" (1, 2), and
/// "Play" (2) with "shell" (2, 1).
struct WorkspacesCatalogTabEditingTests {
    private static let work = CatalogSamples.workspaceID
    private static let test = CatalogWindowSamples.testID

    /// The window, with the tab in front attached to its session.
    private static func mirrored(_ catalog: Catalog = CatalogWindowSamples.twoWorkspaces()) -> WorkspacesState {
        var state = CatalogWindowSamples.mirrored(catalog)

        workspacesReduce(state: &state, action: .tabs(.terminal(tabID(1, 1), .attached(title: nil, status: nil)), in: 1))

        return state
    }

    @Test func renamingATabAsksTheAgentAndShowsTheNameAtOnce() {
        var state = Self.mirrored()
        let rename = CatalogRequest.rename(id: 2, workspace: Self.work, session: Self.test, to: "tests")

        expect(.tabs(.tab(tabID(1, 2), .rename("tests ")), in: 1), on: &state, effects: [.catalog(.send(.thisMac, rename))]) {
            CatalogWindowSamples.asked(rename, in: &$0)
            $0.workspaces[0].tabs[1].name = "tests"
        }
    }

    /// A tab's name is cut as a workspace's is: between characters, a family of four
    /// across the limit too.
    @Test func aLongTabNameIsCutToWhatTheAgentTakes() {
        var state = Self.mirrored()
        let kept = String(repeating: "b", count: 240)
        let rename = CatalogRequest.rename(id: 2, workspace: Self.work, session: Self.test, to: kept)

        expect(.tabs(.tab(tabID(1, 2), .rename(kept + "👩‍👩‍👧‍👦")), in: 1), on: &state, effects: [.catalog(.send(.thisMac, rename))]) {
            CatalogWindowSamples.asked(rename, in: &$0)
            $0.workspaces[0].tabs[1].name = kept
        }
    }

    @Test func aTabRenamedToWhatItIsIsNotAsked() {
        var state = Self.mirrored()

        expect(.tabs(.tab(tabID(1, 2), .rename("test")), in: 1), on: &state)
        expect(.tabs(.moveTabs([tabID(1, 1)], before: tabID(1, 2)), in: 1), on: &state)
        expect(.tabs(.moveTabs([tabID(1, 1), tabID(1, 2)], before: nil), in: 1), on: &state)
    }

    @Test func reorderingTabsAsksAMove() {
        var state = Self.mirrored()
        let move = CatalogRequest.move(id: 2, workspace: Self.work, session: Self.test, to: 0)

        expect(.tabs(.moveTabs([tabID(1, 2)], before: tabID(1, 1)), in: 1), on: &state, effects: [.catalog(.send(.thisMac, move))]) {
            CatalogWindowSamples.asked(move, in: &$0)
            $0.workspaces[0].tabs.reverse()
        }
    }

    /// A block of tabs moved down and up a strip of five ends where the strip would
    /// put it, in the window and in the agent's catalog, which applies the requests.
    @Test(arguments: [
        ([1, 2], 5 as Int?, ["c", "d", "a", "b", "e"]),
        ([4, 5], 2 as Int?, ["a", "d", "e", "b", "c"]),
        ([2, 4], nil as Int?, ["a", "c", "e", "b", "d"]),
    ] as [([Int], Int?, [String])])
    func aBlockOfTabsMovesWhereTheStripWouldPutIt(_ moving: [Int], _ target: Int?, _ order: [String]) {
        var catalog = CatalogWindowSamples.twoWorkspaces()
        let names = ["a", "b", "c", "d", "e"]

        catalog.sessions.removeAll { $0.workspace == Self.work }

        for (place, name) in names.enumerated() {
            var session = CatalogSamples.session
            let uuid = "8F3A1C02-77E4-4B19-9A2B-3C4D5E6F70A\(place)"

            session.id = uuid
            session.name = name
            session.socket = CatalogSamples.socketFolder + "/" + uuid
            catalog.sessions.append(session)
        }

        var state = CatalogWindowSamples.mirrored(catalog)
        let effects = workspacesReduce(state: &state, action: .tabs(.moveTabs(moving.map { tabID(1, $0) }, before: target.map { tabID(1, $0) }), in: 1))
        var agent = catalog

        for request in CatalogWindowSamples.sent(effects) {
            _ = agent.apply(request, socketFolder: CatalogSamples.socketFolder)
        }

        #expect(state.workspaces[0].tabs.compactMap(\.name) == order)
        #expect(agent.sessions(in: Self.work).compactMap(\.name) == order)
    }
}
