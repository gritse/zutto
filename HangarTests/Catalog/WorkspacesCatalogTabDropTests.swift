//
//  WorkspacesCatalogTabDropTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// A catalog's tab dropped on another workspace's row.
///
/// The window shows "Work" (1) with "build" (1, 1), in front, and "test" (1, 2), and
/// "Play" (2) with "shell" (2, 1).
struct WorkspacesCatalogTabDropTests {
    private static let work = CatalogSamples.workspaceID
    private static let play = CatalogWindowSamples.otherWorkspaceID
    private static let build = CatalogSamples.sessionID

    /// The window, with the tab in front attached to its session.
    private static func mirrored() -> WorkspacesState {
        var state = CatalogWindowSamples.mirrored(CatalogWindowSamples.twoWorkspaces())

        workspacesReduce(state: &state, action: .tabs(.terminal(tabID(1, 1), .attached(title: nil, status: nil)), in: 1))

        return state
    }

    /// A tab dropped on another workspace's row goes to the end of its strip with its
    /// session, under a new id there, as the mirror moves a session another Hangar
    /// moved, and its find bar closes. The workspace it left shows its neighbour.
    @Test func aTabDroppedOnAnotherWorkspaceMovesWithItsSession() {
        var state = Self.mirrored()

        state.workspaces[0].tabs[0].search = TabSearch(text: "error")

        let move = CatalogRequest.move(id: 2, workspace: Self.play, session: Self.build, to: 1)
        let effects = workspacesReduce(state: &state, action: .workspace(2, .tabsDropped([tabID(1, 1)])))

        #expect(effects.prefix(3) == [
            .catalog(.send(.thisMac, move)),
            .tabs(.search(.clear, in: tabID(1, 1))),
            .tabs(.moveSession(tabID(1, 1), to: tabID(2, 2))),
        ])
        #expect(state.workspaces[0].tabs.map(\.id) == [tabID(1, 2)])
        #expect(state.workspaces[0].selectedTab == tabID(1, 2))
        #expect(state.workspaces[1].tabs.map(\.name) == ["shell", "build"])
        #expect(state.workspaces[1].tabs[1].search == nil)
        #expect(state.workspaces[1].selectedTab == tabID(2, 1))
        #expect(state.selection == 1)
    }

    /// A tab still attaching, which waits for a moment to try again under its old
    /// id, lets go and is attached anew under its new one, when it is shown.
    @Test func aTabStillAttachingStartsOverWhereItWasDropped() {
        var state = CatalogWindowSamples.mirrored(CatalogWindowSamples.twoWorkspaces())

        #expect(state.workspaces[0].tabs[0].relay?.phase == .rejoining)

        let effects = workspacesReduce(state: &state, action: .workspace(2, .tabsDropped([tabID(1, 1)])))

        #expect(effects.contains(.tabs(.letGoOfSession(tabID(1, 1)))))
        #expect(!effects.contains { if case .tabs(.moveSession) = $0 { true } else { false } })
        #expect(state.workspaces[1].tabs[1].relay?.phase == .unattached)
        #expect(state.workspaces[1].tabs[1].relay?.attachTries == 0)
    }

    /// A workspace left without tabs closes as when its last tab closes: the agent
    /// is asked to close it after the move, only if it still has no session then.
    @Test func aWorkspaceLeftEmptyByADropIsClosedIfStillEmpty() {
        var state = Self.mirrored()
        let effects = workspacesReduce(state: &state, action: .workspace(1, .tabsDropped([tabID(2, 1)])))

        #expect(CatalogWindowSamples.sent(effects) == [
            .move(id: 2, workspace: Self.work, session: CatalogWindowSamples.shellID, to: 2),
            .close(id: 3, workspace: Self.play, onlyIfEmpty: true),
        ])
        #expect(state.workspaces.map(\.id) == [1])
        #expect(state.workspaces[0].tabs.map(\.name) == ["build", "test", "shell"])
    }

    /// With `workspace-close-on-last-tab = false` it stays, empty. (The target is in
    /// sight too, so the emptied one is never the only one in sight.)
    @Test func aWorkspaceLeftEmptyStaysWhenTheSettingSaysSo() {
        var state = Self.mirrored()

        state.config = Config(values: ["experimental-relay": ["true"], "workspace-close-on-last-tab": ["false"]])

        let effects = workspacesReduce(state: &state, action: .workspace(1, .tabsDropped([tabID(2, 1)])))

        #expect(CatalogWindowSamples.sent(effects) == [.move(id: 2, workspace: Self.work, session: CatalogWindowSamples.shellID, to: 2)])
        #expect(state.workspaces.map(\.id) == [1, 2])
        #expect(state.workspaces[1].tabs.isEmpty)
    }

    /// A tab of a workspace outside the catalog, as "Log In…" makes, is not dropped
    /// into the catalog's, nor one of the catalog's into it.
    @Test func aTabIsNotDroppedAcrossTheCatalogsEdge() {
        var state = Self.mirrored()
        var outside = Workspace(id: 3, number: 9, machine: nil)

        addTab(to: &outside, directory: nil, behindRelay: false)
        state.createdCount = 3
        state.workspaces.append(outside)

        expect(.workspace(1, .tabsDropped([tabID(3, 1)])), on: &state)
        expect(.workspace(3, .tabsDropped([tabID(1, 2)])), on: &state)
    }
}
