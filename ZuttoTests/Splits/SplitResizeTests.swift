//
//  SplitResizeTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// A divider dragged: kept in the window, forgotten when its split goes or its panes
/// change, and asked once, from the catalog's own layout, only when it changes it.
struct SplitResizeTests {
    private typealias S = CatalogWindowSamples

    private static let second = "8F3A1C02-77E4-4B19-9A2B-3C4D5E6F7091"
    private static let split = "5C0D1E2F-3A4B-4C5D-8E6F-7A8B9C0D1E2F"

    private static func catalog() -> Catalog {
        var catalog = CatalogSamples.catalog(revision: 3)
        var session = CatalogSamples.session

        session.id = second
        session.socket = CatalogSamples.socketFolder + "/" + second
        session.claude = nil
        catalog.sessions.append(session)
        catalog.splits = [CatalogSplit(id: split, layout: .pair(CatalogSamples.sessionID, second, direction: .right))]

        return catalog
    }

    @Test func aDragIsForgottenWhenItsSplitGoes() {
        var state = S.mirrored(Self.catalog())

        workspacesReduce(state: &state, action: .splitResized(split: Self.split, path: [], ratio: 0.3))

        #expect(state.splitResize == SplitResize(split: Self.split, path: [], ratio: 0.3, sessions: [CatalogSamples.sessionID, Self.second]))

        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, .split(CatalogEvent.splitRemovedWord, Self.catalog().splits[0], revision: 4))))

        #expect(state.splitResize == nil)
        #expect(S.sent(workspacesReduce(state: &state, action: .splitResizeEnded)).isEmpty)
    }

    /// ⌘2 to another tab while the drag goes on forgets it: the split is not on
    /// screen any more.
    @Test func aDragIsForgottenWhenAnotherEntryIsChosen() {
        var catalog = Self.catalog()
        var other = CatalogSamples.session
        let third = "8F3A1C02-77E4-4B19-9A2B-3C4D5E6F70A1"

        other.id = third
        other.socket = CatalogSamples.socketFolder + "/" + third
        other.claude = nil
        catalog.sessions.append(other)

        var state = S.mirrored(catalog)

        workspacesReduce(state: &state, action: .splitResized(split: Self.split, path: [], ratio: 0.3))

        #expect(state.splitResize != nil)

        workspacesReduce(state: &state, action: .tabs(.goToTab(2), in: 1))

        #expect(state.splitResize == nil)
        #expect(S.sent(workspacesReduce(state: &state, action: .splitResizeEnded)).isEmpty)
    }

    @Test func aDragThatEndsWhereItBeganAsksNothing() {
        var state = S.mirrored(Self.catalog())

        workspacesReduce(state: &state, action: .splitResized(split: Self.split, path: [], ratio: 0.5))

        #expect(S.sent(workspacesReduce(state: &state, action: .splitResizeEnded)).isEmpty)
        #expect(state.splitResize == nil)
    }

    @Test func aDragOfASplitThatIsNotShownIsNotKept() {
        var state = S.mirrored(Self.catalog())

        workspacesReduce(state: &state, action: .splitResized(split: "5C0D1E2F-0000-4C5D-8E6F-7A8B9C0D1E2F", path: [], ratio: 0.3))

        #expect(state.splitResize == nil)
    }
}
