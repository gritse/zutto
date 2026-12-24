//
//  WorkspacesCatalogEditsMirrorTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// What every edit of a catalog's workspaces and tabs has in common: the window is
/// what the mirror makes of the catalog with it, nothing is asked of an agent that
/// is not ready, and a refused one is settled by the agent's snapshot.
struct WorkspacesCatalogEditsMirrorTests {
    private static func mirrored() -> WorkspacesState {
        CatalogWindowSamples.mirrored(CatalogWindowSamples.twoWorkspaces())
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
        .tabs(.tab(tabID(1, 2), .rename("tests")), in: 1),
        .tabs(.tab(tabID(1, 1), .rename("")), in: 1),
        .tabs(.moveTabs([tabID(1, 2)], before: tabID(1, 1)), in: 1),
        .tabs(.moveTabs([tabID(1, 1)], before: nil), in: 1),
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
}
