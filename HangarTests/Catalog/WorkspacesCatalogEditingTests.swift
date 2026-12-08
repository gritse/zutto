//
//  WorkspacesCatalogEditingTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// What the person changes of a catalog's workspaces and tabs: each change is asked of
/// the agent and shown at once, as the mirror of the catalog with it shows it.
///
/// The window shows "Work" (1) with "build" (1, 1), in front, and "test" (1, 2), and
/// "Play" (2) with "shell" (2, 1).
struct WorkspacesCatalogEditingTests {
    private static let work = CatalogSamples.workspaceID
    private static let play = CatalogWindowSamples.otherWorkspaceID
    private static let build = CatalogSamples.sessionID
    private static let test = CatalogWindowSamples.testID
    static let star = WorkspaceIconChoice(symbol: "star")!

    private static func mirrored(_ catalog: Catalog = CatalogWindowSamples.twoWorkspaces()) -> WorkspacesState {
        CatalogWindowSamples.mirrored(catalog)
    }

    /// Expects one change to be asked, as request 2, and laid over the catalog.
    private static func asked(_ request: CatalogRequest, in state: inout WorkspacesState) {
        state.catalog.machines[.thisMac]?.asked = 2
        state.catalog.machines[.thisMac]?.pending = [2: request]
    }

    @Test func renamingAWorkspaceAsksTheAgentAndShowsTheNameAtOnce() {
        var state = Self.mirrored()
        let rename = CatalogRequest.rename(id: 2, workspace: Self.work, to: "Elsewhere")

        expect(.workspace(1, .rename("  Elsewhere ")), on: &state, effects: [.catalog(.send(.thisMac, rename))]) {
            Self.asked(rename, in: &$0)
            $0.workspaces[0].name = "Elsewhere"
        }
    }

    @Test func anEmptyNameAsksForNone() {
        var state = Self.mirrored()
        let rename = CatalogRequest.rename(id: 2, workspace: Self.work, to: nil)

        expect(.workspace(1, .rename(" ")), on: &state, effects: [.catalog(.send(.thisMac, rename))]) {
            Self.asked(rename, in: &$0)
            $0.workspaces[0].name = nil
        }
    }

    /// The agent refuses a name over 256 bytes: the window cuts it there, between
    /// characters.
    @Test func aLongNameIsCutToWhatTheAgentTakes() {
        var state = Self.mirrored()
        let name = String(repeating: "é", count: 129) + "x"
        let cut = String(repeating: "é", count: 128)
        let rename = CatalogRequest.rename(id: 2, workspace: Self.work, to: cut)

        expect(.workspace(1, .rename(name)), on: &state, effects: [.catalog(.send(.thisMac, rename))]) {
            Self.asked(rename, in: &$0)
            $0.workspaces[0].name = cut
        }
    }

    @Test func pickingAnIconSetsTheIconAlone() {
        var state = Self.mirrored()
        let set = CatalogRequest.set(id: 2, workspace: Self.work, icon: "star")

        expect(.workspace(1, .iconPicked(Self.star)), on: &state, effects: [.catalog(.send(.thisMac, set))]) {
            Self.asked(set, in: &$0)
            $0.workspaces[0].icon = Self.star
        }
    }

    @Test func pickingNoColourClearsTheColour() {
        var state = Self.mirrored()
        let set = CatalogRequest.set(id: 2, workspace: Self.work, clear: ["color"])

        expect(.workspace(1, .colorPicked(nil)), on: &state, effects: [.catalog(.send(.thisMac, set))]) {
            Self.asked(set, in: &$0)
            $0.workspaces[0].color = nil
        }
    }

    @Test func resettingTheIconClearsTheIconAndTheColour() {
        var state = Self.mirrored()
        let set = CatalogRequest.set(id: 2, workspace: Self.work, clear: ["icon", "color"])

        expect(.workspace(1, .iconReset), on: &state, effects: [.catalog(.send(.thisMac, set))]) {
            Self.asked(set, in: &$0)
            $0.workspaces[0].icon = nil
            $0.workspaces[0].color = nil
        }
    }

    /// A symbol from a newer Hangar shows the default icon here, and a colour picked
    /// here keeps it in the catalog.
    @Test func anUnknownSymbolSurvivesAColourChange() {
        var catalog = CatalogWindowSamples.twoWorkspaces()

        catalog.workspaces[0].icon = "symbol.of.a.newer.hangar"

        var state = Self.mirrored(catalog)

        #expect(state.workspaces[0].icon == nil)

        let set = CatalogRequest.set(id: 2, workspace: Self.work, color: "red")

        expect(.workspace(1, .colorPicked(.red)), on: &state, effects: [.catalog(.send(.thisMac, set))]) {
            Self.asked(set, in: &$0)
            $0.workspaces[0].color = .red
        }

        #expect(state.catalog.machines[.thisMac]?.view?.workspaces[0].icon == "symbol.of.a.newer.hangar")
    }

    @Test func reorderingWorkspacesAsksAMove() {
        var state = Self.mirrored()
        let move = CatalogRequest.move(id: 2, workspace: Self.play, to: 0)
        let work = state.workspaces[0]
        let play = state.workspaces[1]

        expect(.moveWorkspaces([2], before: 1), on: &state, effects: [.catalog(.send(.thisMac, move))]) {
            Self.asked(move, in: &$0)
            $0.workspaces = [play, work]
        }
    }

    @Test func renamingATabAsksTheAgentAndShowsTheNameAtOnce() {
        var state = Self.mirrored()
        let rename = CatalogRequest.rename(id: 2, workspace: Self.work, session: Self.test, to: "tests")

        expect(.tabs(.tab(tabID(1, 2), .rename("tests ")), in: 1), on: &state, effects: [.catalog(.send(.thisMac, rename))]) {
            Self.asked(rename, in: &$0)
            $0.workspaces[0].tabs[1].name = "tests"
        }
    }

    @Test func reorderingTabsAsksAMove() {
        var state = Self.mirrored()
        let move = CatalogRequest.move(id: 2, workspace: Self.work, session: Self.test, to: 0)

        expect(.tabs(.moveTabs([tabID(1, 2)], before: tabID(1, 1)), in: 1), on: &state, effects: [.catalog(.send(.thisMac, move))]) {
            Self.asked(move, in: &$0)
            $0.workspaces[0].tabs.reverse()
        }
    }

    /// A tab dropped on another workspace's row goes to the end of its strip with its
    /// session, under a new id there, as the mirror moves a session another Hangar
    /// moved. The workspace it left shows its neighbour, attached as the tab in front.
    @Test func aTabDroppedOnAnotherWorkspaceMovesWithItsSession() {
        var state = Self.mirrored()
        let move = CatalogRequest.move(id: 2, workspace: Self.play, session: Self.build, to: 1)

        let effects = workspacesReduce(state: &state, action: .workspace(2, .tabsDropped([tabID(1, 1)])))

        #expect(effects.prefix(2) == [.catalog(.send(.thisMac, move)), .tabs(.moveSession(tabID(1, 1), to: tabID(2, 2)))])
        #expect(state.workspaces[0].tabs.map(\.id) == [tabID(1, 2)])
        #expect(state.workspaces[0].selectedTab == tabID(1, 2))
        #expect(state.workspaces[1].tabs.map(\.name) == ["shell", "build"])
        #expect(state.workspaces[1].selectedTab == tabID(2, 1))
        #expect(state.selection == 1)
    }

    /// A workspace left without tabs closes as when its last tab closes: the agent
    /// is asked to close it after the move.
    @Test func aWorkspaceLeftEmptyByADropIsClosed() {
        var state = Self.mirrored()
        let effects = workspacesReduce(state: &state, action: .workspace(1, .tabsDropped([tabID(2, 1)])))

        let sent = effects.compactMap { effect -> CatalogRequest? in
            if case .catalog(.send(_, let request)) = effect { request } else { nil }
        }

        #expect(sent == [
            .move(id: 2, workspace: Self.work, session: CatalogWindowSamples.shellID, to: 2),
            .close(id: 3, workspace: Self.play),
        ])
        #expect(state.workspaces.map(\.id) == [1])
        #expect(state.workspaces[0].tabs.map(\.name) == ["build", "test", "shell"])
    }

    /// Nothing is asked of an agent that is not reached: the window keeps showing
    /// the catalog.
    @Test func nothingChangesWhileTheAgentIsNotReady() {
        var state = Self.mirrored()

        state.catalog.machines[.thisMac]?.phase = .connecting

        expect(.workspace(1, .rename("Elsewhere")), on: &state)
        expect(.tabs(.tab(tabID(1, 2), .rename("tests")), in: 1), on: &state)
        expect(.tabs(.moveTabs([tabID(1, 2)], before: tabID(1, 1)), in: 1), on: &state)
        expect(.moveWorkspaces([2], before: 1), on: &state)
        expect(.workspace(2, .tabsDropped([tabID(1, 1)])), on: &state)
    }

    /// A refused change is dropped, and the snapshot of the subscription it leads to
    /// settles what the window shows.
    @Test func aRefusedChangeSettlesToTheAgentsCatalog() {
        var state = Self.mirrored()

        workspacesReduce(state: &state, action: .workspace(1, .rename("Elsewhere")))

        let refused = workspacesReduce(state: &state, action: .catalog(.replied(.thisMac, .refused(id: 2, "no"))))

        #expect(refused.contains(.catalog(.send(.thisMac, .subscribe(id: 3, since: 0)))))

        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, .snapshot(CatalogWindowSamples.twoWorkspaces()))))

        #expect(state.catalog.machines[.thisMac]?.pending.isEmpty == true)
        #expect(state.workspaces[0].name == "Work")
    }

    /// Each edit leaves the window as the mirror of the catalog with it: mirroring
    /// again changes nothing.
    @Test(arguments: [
        WorkspacesAction.workspace(1, .rename("Elsewhere")),
        .workspace(1, .rename("")),
        .workspace(1, .iconPicked(WorkspaceIconChoice(symbol: "star")!)),
        .workspace(1, .colorPicked(.red)),
        .workspace(1, .colorPicked(nil)),
        .workspace(1, .iconReset),
        .moveWorkspaces([2], before: 1),
        .moveWorkspaces([1], before: nil),
        .moveWorkspaces([1, 2], before: nil),
        .tabs(.tab(tabID(1, 2), .rename("tests")), in: 1),
        .tabs(.tab(tabID(1, 1), .rename("")), in: 1),
        .tabs(.moveTabs([tabID(1, 2)], before: tabID(1, 1)), in: 1),
        .tabs(.moveTabs([tabID(1, 1)], before: nil), in: 1),
        .tabs(.moveTabs([tabID(1, 1), tabID(1, 2)], before: tabID(1, 2)), in: 1),
        .workspace(2, .tabsDropped([tabID(1, 1)])),
        .workspace(2, .tabsDropped([tabID(1, 2), tabID(1, 1)])),
        .workspace(1, .tabsDropped([tabID(2, 1)])),
    ])
    func mirroringAfterAnEditChangesNothing(_ edit: WorkspacesAction) {
        var state = Self.mirrored()

        workspacesReduce(state: &state, action: edit)

        let before = state

        #expect(state.mirrorCatalog(of: .thisMac) == [])
        #expect(state == before)
        #expect(state.catalog.machines[.thisMac]?.pending.isEmpty == false)
    }

    /// The moves asked for put the ids where `Array.move(ids:before:)` puts them.
    @Test(arguments: [
        (["b"], "a" as String?),
        (["a"], nil),
        (["a", "b"], "d"),
        (["b", "a"], "c"),
        (["a", "c"], "b"),
        (["d", "a"], "a"),
        (["c"], "c"),
        (["e"], "a"),
    ] as [([String], String?)])
    func movesEndAsTheStripWould(_ moving: [String], _ anchor: String?) {
        let order = ["a", "b", "c", "d"]
        var expected = order.map(Letter.init)
        var asked = order

        expected.move(ids: moving, before: anchor)

        for move in WorkspacesState.moves(of: moving, before: anchor, in: order) {
            asked.removeAll { $0 == move.id }
            asked.insert(move.id, at: min(move.index, asked.count))
        }

        #expect(asked == expected.map(\.id))
    }

    private struct Letter: Identifiable {
        let id: String
    }
}
