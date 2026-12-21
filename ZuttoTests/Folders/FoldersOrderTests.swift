//
//  FoldersOrderTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The order of workspaces dragged among the rows they are of, a folder's or the loose
/// ones, asked by their place among those, with no folder. Into, out of and between
/// folders is `FoldersDragTests`'.
///
/// The window (`CatalogWindowSamples.foldersWindow()`): Work (1), Lab (2), and Infra
/// with Play (3) and Build (4), and the empty folder Empty.
struct FoldersOrderTests {
    private typealias S = CatalogWindowSamples

    /// Within a folder, a workspace's place is asked among the folder's.
    @Test func aWorkspaceDraggedWithinItsFolderIsAskedByItsPlaceThere() {
        var state = S.foldersWindow()
        let effects = workspacesReduce(state: &state, action: .moveWorkspaces([4], before: 3, in: SidebarRowsID(section: .thisMac, folder: S.infraID)))

        #expect(S.sent(effects) == [.move(id: 2, workspace: S.buildID, to: 0)])
        #expect(state.workspaces.map(\.id) == [1, 2, 4, 3])
    }

    @Test func aWorkspaceDraggedAmongTheLooseOnesIsAskedByItsPlaceThere() {
        var state = S.foldersWindow()
        let effects = workspacesReduce(state: &state, action: .moveWorkspaces([2], before: 1, in: SidebarRowsID(section: .thisMac)))

        #expect(S.sent(effects) == [.move(id: 2, workspace: S.labID, to: 0)])
        #expect(state.workspaces.map(\.id) == [2, 1, 3, 4])
    }

    /// The last loose place, just above the first folder, is the loose ones' end.
    @Test func aWorkspaceDraggedToTheEndOfTheLooseOnesIsLastThere() {
        var state = S.foldersWindow()
        let effects = workspacesReduce(state: &state, action: .moveWorkspaces([1], before: nil, in: SidebarRowsID(section: .thisMac)))

        #expect(S.sent(effects) == [.move(id: 2, workspace: CatalogSamples.workspaceID, to: 1)])
        #expect(state.workspaces.map(\.id) == [2, 1, 3, 4])
    }

    /// Nothing moves in front of a workspace that is not among the rows of the drop.
    @Test func aDropBeforeAWorkspaceOfOtherRowsMovesNothing() {
        var state = S.foldersWindow()

        expect(.moveWorkspaces([2], before: 3, in: SidebarRowsID(section: .thisMac)), on: &state)
    }
}
