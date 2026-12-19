//
//  CatalogSplitsKeepingTests.swift
//  ZuttoRelayTests
//

import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// What a change to the sessions does to their splits, asked or the agent's own: a
/// session that closes is taken out of its split, which is gone when one pane is
/// left; a pane moved to another workspace takes its split along. No event is told
/// for it: a subscriber that follows the session's event works it out the same
/// way, which `CatalogBench` checks for every change.
struct CatalogSplitsKeepingTests {
    private typealias T = CatalogBench

    private static let a3 = "3A000000-0000-4000-8000-0000000000A3"

    /// A's three sessions, a1 on the left and a2 above a3 on the right.
    private static var three: Catalog {
        var catalog = T.start

        catalog.sessions.append(T.session(a3, in: T.a))
        catalog.splits = [CatalogSplit(id: T.split, layout: threeLayout)]

        return catalog
    }

    private static let threeLayout = CatalogSplitNode.split(
        axis: .horizontal,
        ratio: 0.4,
        first: .pane(session: T.a1),
        second: .split(axis: .vertical, ratio: 0.5, first: .pane(session: T.a2), second: .pane(session: a3))
    )

    /// The node the pane was in is replaced by the other one.
    @Test func aPaneThatClosesLeavesTheRestOfItsSplit() {
        let (catalog, _, events) = T.applying(.close(id: 1, session: T.a2), to: Self.three)

        #expect(catalog.splits == [CatalogSplit(id: T.split, layout: T.side(T.a1, Self.a3, ratio: 0.4))])
        #expect(events.map(\.event) == [CatalogEvent.sessionClosedWord])
    }

    @Test func theLastButOnePaneClosingTakesTheSplitAway() {
        let (catalog, _, events) = T.applying(.close(id: 1, session: T.a1), to: T.withSplit)

        #expect(catalog.splits.isEmpty)
        #expect(catalog.session(T.a2) != nil)
        #expect(events.map(\.event) == [CatalogEvent.sessionClosedWord])
    }

    /// A shell that ended by itself with no window closes its session, as the agent
    /// does by itself.
    @Test func aSessionTheAgentClosesLeavesItsSplit() {
        let (catalog, event) = T.keeping(Self.three) { $0.close(session: Self.a3) }

        #expect(event?.event == CatalogEvent.sessionClosedWord)
        #expect(catalog.splits == [CatalogSplit(id: T.split, layout: T.side(T.a1, T.a2, ratio: 0.4))])
    }

    /// A session that only ended stays a pane, to be started again there.
    @Test func aSessionThatEndedStaysAPane() {
        let (catalog, _) = T.keeping(T.withSplit) { $0.end(session: T.a1) }

        #expect(catalog.splits == T.withSplit.splits)
    }

    @Test func aWorkspaceThatClosesTakesItsSplitsAway() {
        let (catalog, _, events) = T.applying(.close(id: 1, workspace: T.a), to: Self.three)

        #expect(catalog.splits.isEmpty)
        #expect(events.map(\.event) == [CatalogEvent.sessionClosedWord, CatalogEvent.sessionClosedWord, CatalogEvent.sessionClosedWord, CatalogEvent.workspaceClosedWord])
    }

    @Test func anotherWorkspaceThatClosesLeavesTheSplit() {
        let (catalog, _, _) = T.applying(.close(id: 1, workspace: T.b), to: T.withSplit)

        #expect(catalog.splits == T.withSplit.splits)
    }

    /// The others come right after it, in the order they had, with one event for
    /// the session moved.
    @Test func aPaneMovedToAnotherWorkspaceTakesItsSplitAlong() {
        let (catalog, _, events) = T.applying(.move(id: 1, workspace: T.b, session: T.a2, to: 0), to: Self.three)

        #expect(T.order(in: T.b, catalog) == [T.a2, T.a1, Self.a3, T.b1])
        #expect(T.order(in: T.a, catalog).isEmpty)
        #expect(catalog.splits == Self.three.splits)
        #expect(events.map(\.event) == [CatalogEvent.sessionMovedWord])
        #expect(events.first?.session?.id == T.a2)
    }

    @Test func aPaneMovedAtTheEndOfAnotherWorkspaceTakesItsSplitAlong() {
        let (catalog, _, _) = T.applying(.move(id: 1, workspace: T.b, session: T.a1, to: 5), to: T.withSplit)

        #expect(T.order(in: T.b, catalog) == [T.b1, T.a1, T.a2])
    }

    /// Within its workspace a pane moves alone, as any tab does.
    @Test func aPaneMovedWithinItsWorkspaceMovesAlone() {
        let (catalog, _, events) = T.applying(.move(id: 1, workspace: T.a, session: T.a2, to: 0), to: T.withSplit)

        #expect(T.order(in: T.a, catalog) == [T.a2, T.a1])
        #expect(catalog.splits == T.withSplit.splits)
        #expect(events.count == 1)
    }

    /// A tab of its own moved to another workspace takes nothing along.
    @Test func aSessionOfNoSplitMovesAlone() {
        let (catalog, _, _) = T.applying(.move(id: 1, workspace: T.a, session: T.b1, to: 0), to: T.withSplit)

        #expect(T.order(in: T.a, catalog) == [T.b1, T.a1, T.a2])
        #expect(T.order(in: T.b, catalog).isEmpty)
    }

    /// A snapshot brings the splits, and a split removed is followed.
    @Test func aSubscriberTakesTheSplitsOfASnapshot() {
        var catalog = T.start

        let followed = catalog.follow(.snapshot(T.withSplit))

        #expect(followed)
        #expect(catalog == T.withSplit)
    }
}
