//
//  FoldersOrderTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The order of workspaces dragged among the rows they are of, a folder's or the loose
/// ones, asked by their place among those, while a drop among other rows moves
/// nothing.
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

    /// A drop among the rows of another folder, or among the loose ones from a folder,
    /// moves nothing: that is no way into or out of a folder.
    @Test(arguments: [
        ([2], 3 as Int?, S.infraID as String?),
        ([3], 1, nil),
        ([3], nil, nil),
        ([1], nil, S.emptyFolderID),
    ])
    func aWorkspaceDroppedAmongOtherRowsMovesNothing(ids: [Int], target: Int?, folder: String?) {
        var state = S.foldersWindow()

        expect(.moveWorkspaces(ids, before: target, in: SidebarRowsID(section: .thisMac, folder: folder)), on: &state)
    }
}
