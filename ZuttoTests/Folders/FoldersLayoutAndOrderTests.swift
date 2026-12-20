//
//  FoldersLayoutAndOrderTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// Which folders are collapsed, kept in the layout by the catalog's ids; and the order
/// of workspaces dragged among the rows they are of, a folder's or the loose ones,
/// asked by their place among those, while a drop among other rows moves nothing.
///
/// The window: Work (1, selected), Lab (2), and Infra with Play (3) and Build (4).
struct FoldersLayoutAndOrderTests {
    private typealias S = CatalogWindowSamples

    private static let infra = WorkspaceFolder.ID(machine: .thisMac, folder: S.infraID)
    private static let empty = WorkspaceFolder.ID(machine: .thisMac, folder: S.emptyFolderID)

    private static func window() -> WorkspacesState {
        var state = S.mirrored(S.withFolders())

        workspacesReduce(state: &state, action: .selectWorkspace(1))

        return state
    }

    // MARK: The layout

    @Test func theLayoutKeepsTheCollapsedFoldersByTheCatalogsIds() {
        var state = Self.window()

        state.collapsedFolders = [Self.infra, Self.empty]

        let view = state.savedView(of: .thisMac)

        #expect(view.collapsedFolders == [S.infraID, S.emptyFolderID].sorted())
        #expect(state.catalogViews.first?.collapsedFolders == view.collapsedFolders)
    }

    @Test func noCollapsedFolderIsLeftOutOfTheLayout() {
        let view = Self.window().savedView(of: .thisMac)

        #expect(view.collapsedFolders == nil)
        #expect(SavedCatalogView(collapsedFolders: [S.infraID]).isEmpty == false)
        #expect(SavedCatalogView().isEmpty)
    }

    /// A layout without the key, as an older Zutto wrote it, has none collapsed.
    @Test func aLayoutWithoutCollapsedFoldersIsRead() throws {
        let text = #"{"selection":"\#(CatalogSamples.workspaceID)"}"#
        let view = try JSONDecoder().decode(SavedCatalogView.self, from: Data(text.utf8))

        #expect(view == SavedCatalogView(selection: CatalogSamples.workspaceID))
    }

    /// A collapse is saved, as any change to the layout is.
    @Test func collapsingAFolderSavesTheLayout() {
        var state = Self.window()
        let effects = workspacesReduce(state: &state, action: .folder(Self.infra, .setExpanded(false)))

        #expect(state.layoutPhase.isSaving)
        #expect(state.layout.catalogs?.first?.collapsedFolders == [S.infraID])
        #expect(effects.contains(.layout(.scheduleSave)))
    }

    // MARK: The order

    /// Within a folder, a workspace's place is asked among the folder's.
    @Test func aWorkspaceDraggedWithinItsFolderIsAskedByItsPlaceThere() {
        var state = Self.window()
        let effects = workspacesReduce(state: &state, action: .moveWorkspaces([4], before: 3, in: SidebarRowsID(section: .thisMac, folder: S.infraID)))

        #expect(S.sent(effects) == [.move(id: 2, workspace: S.buildID, to: 0)])
        #expect(state.workspaces.map(\.id) == [1, 2, 4, 3])
    }

    @Test func aWorkspaceDraggedAmongTheLooseOnesIsAskedByItsPlaceThere() {
        var state = Self.window()
        let effects = workspacesReduce(state: &state, action: .moveWorkspaces([2], before: 1, in: SidebarRowsID(section: .thisMac)))

        #expect(S.sent(effects) == [.move(id: 2, workspace: S.labID, to: 0)])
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
        var state = Self.window()

        expect(.moveWorkspaces(ids, before: target, in: SidebarRowsID(section: .thisMac, folder: folder)), on: &state)
    }
}
