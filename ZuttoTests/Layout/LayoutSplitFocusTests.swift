//
//  LayoutSplitFocusTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The pane a split tab had focused is kept between launches, by its session, so that
/// the split tab chosen after a launch focuses it again, not its first pane.
struct LayoutSplitFocusTests {
    private typealias S = CatalogWindowSamples

    private static let catalog = S.sessions(3, splits: [[1, 2]])

    @Test func theFocusedPaneOfASplitThatIsNotSelectedIsKept() throws {
        var state = S.mirrored(Self.catalog)

        workspacesReduce(state: &state, action: .tabs(.tab(tabID(1, 2), .focusRequested), in: 1))
        workspacesReduce(state: &state, action: .tabs(.tab(tabID(1, 3), .select), in: 1))

        let view = state.savedView(of: .thisMac)

        #expect(view.activePanes == [S.sessionID(2)])

        var launched = S.connected()

        launched.savedCatalogViews = [view]
        workspacesReduce(state: &launched, action: .catalog(.told(.thisMac, .snapshot(Self.catalog))))

        let entry = try #require(launched.workspaces.first?.entries.first)

        #expect(launched.workspaces.first?.selectedTab == tabID(1, 3))
        #expect(launched.workspaces.first?.activePane(of: entry) == tabID(1, 2))

        // Apart from the history: closing the selected tab goes to its neighbour.
        #expect(launched.workspaces.first?.recentTabs.ids.contains(tabID(1, 2)) == false)
        #expect(launched.workspaces.first?.keptActivePanes == [tabID(1, 2)])
    }

    /// A workspace with no split keeps no pane.
    @Test func noSplitKeepsNothing() {
        let state = S.mirrored(S.sessions(2))

        #expect(state.savedView(of: .thisMac).activePanes == nil)
    }
}
