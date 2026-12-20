//
//  LayoutCollapsedFoldersTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// Which folders are collapsed, kept in the layout by the catalog's ids, sorted, and
/// left out when none is, so that an older Zutto skips the key; a collapse is saved
/// as any change to the layout is.
struct LayoutCollapsedFoldersTests {
    private typealias S = CatalogWindowSamples

    @Test func theLayoutKeepsTheCollapsedFoldersByTheCatalogsIds() {
        var state = S.foldersWindow()

        state.collapsedFolders = [S.infra, S.emptyFolder]

        let view = state.savedView(of: .thisMac)

        #expect(view.collapsedFolders == [S.infraID, S.emptyFolderID].sorted())
        #expect(state.catalogViews.first?.collapsedFolders == view.collapsedFolders)
    }

    @Test func noCollapsedFolderIsLeftOutOfTheLayout() {
        let view = S.foldersWindow().savedView(of: .thisMac)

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

    @Test func collapsingAFolderSavesTheLayout() {
        var state = S.foldersWindow()
        let effects = workspacesReduce(state: &state, action: .folder(S.infra, .setExpanded(false)))

        #expect(state.layoutPhase.isSaving)
        #expect(state.layout.catalogs?.first?.collapsedFolders == [S.infraID])
        #expect(effects.contains(.layout(.scheduleSave)))
    }
}
