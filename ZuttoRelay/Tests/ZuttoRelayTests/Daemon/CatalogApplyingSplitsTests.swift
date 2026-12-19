//
//  CatalogApplyingSplitsTests.swift
//  ZuttoRelayTests
//

import Foundation
import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The `split` ask: a split made, changed and taken away whole, each with one event,
/// what does not fit the catalog refused, and what is asked again done with none.
/// Every change is checked against a subscriber that follows its events
/// (`CatalogBench`).
struct CatalogApplyingSplitsTests {
    private typealias T = CatalogBench

    @Test func aSplitIsMadeAndToldWhole() {
        let (catalog, reply, events) = T.applying(.split(id: 1, split: T.split, layout: T.side(T.a1, T.a2)))
        let split = CatalogSplit(id: T.split, layout: T.side(T.a1, T.a2))

        #expect(reply == .done(id: 1, revision: 6))
        #expect(catalog.splits == [split])
        #expect(events == [.split(CatalogEvent.splitChangedWord, split, revision: 6)])
        #expect(catalog.sessions == T.start.sessions)
        #expect(catalog.split(of: T.a2) == split)
        #expect(catalog.split(of: T.b1) == nil)
    }

    @Test func aSplitIsChangedWhole() {
        let layout = CatalogSplitNode.split(axis: .vertical, ratio: 0.7, first: .pane(session: T.a2), second: .pane(session: T.a1))
        let (catalog, reply, events) = T.applying(.split(id: 1, split: T.split, layout: layout), to: T.withSplit)

        #expect(reply == .done(id: 1, revision: 6))
        #expect(catalog.splits == [CatalogSplit(id: T.split, layout: layout)])
        #expect(events.map(\.event) == [CatalogEvent.splitChangedWord])
    }

    /// Without a layout the split is gone, told as it was, and its sessions stay.
    @Test func aSplitWithoutALayoutIsGoneAndItsSessionsStay() {
        let (catalog, reply, events) = T.applying(.split(id: 1, split: T.split, layout: nil), to: T.withSplit)

        #expect(reply == .done(id: 1, revision: 6))
        #expect(catalog.splits.isEmpty)
        #expect(catalog.sessions == T.start.sessions)
        #expect(events == [.split(CatalogEvent.splitRemovedWord, T.withSplit.splits[0], revision: 6)])
    }

    /// Asked again, after a reconnection, it changes nothing and tells nothing.
    @Test(arguments: [CatalogRequest.split(id: 1, split: T.split, layout: T.side(T.a1, T.a2)), .split(id: 1, split: T.new, layout: nil)])
    func whatIsAskedAgainIsDoneWithNoEvent(request: CatalogRequest) {
        let (catalog, reply, events) = T.applying(request, to: T.withSplit)

        #expect(reply == .done(id: 1, revision: 5))
        #expect(catalog == T.withSplit)
        #expect(events.isEmpty)
    }

    /// A ratio is kept within a tenth and nine tenths of the room, to three
    /// decimals: one that comes to the ratio kept changes nothing.
    @Test(arguments: [(0.95, 0.9), (0.04, 0.1), (1 / 3, 0.333), (0.6666, 0.667), (0.5, 0.5)])
    func ratiosAreKeptWithinTheirBoundsToThreeDecimals(asked: Double, kept: Double) {
        let made = T.applying(.split(id: 1, split: T.new, layout: T.side(T.a1, T.a2, ratio: asked))).catalog
        let again = T.applying(.split(id: 2, split: T.new, layout: T.side(T.a1, T.a2, ratio: kept + 0.0001)), to: made)

        #expect(made.splits == [CatalogSplit(id: T.new, layout: T.side(T.a1, T.a2, ratio: kept))])
        #expect(again.events.isEmpty)
    }

    @Test func aSplitOfTheMostPanesFitsAndOneMoreDoesNot() {
        var catalog = T.start
        let sessions = (1...CatalogLimits.splitPanes).map { "4E000000-0000-4000-8000-00000000000\($0)" }

        for (index, session) in sessions.enumerated() {
            _ = catalog.apply(.create(id: index, session: session, in: T.b), socketFolder: T.folder)
        }

        let fits = T.applying(.split(id: 1, split: T.split, layout: T.chain(sessions)), to: catalog)
        let tooMany = T.applying(.split(id: 2, split: T.split, layout: T.chain(sessions + [T.b1])), to: catalog)

        #expect(fits.reply.status == SessionExitStatus.done)
        #expect(fits.catalog.split(T.split)?.sessions == sessions)
        #expect(tooMany.reply.status == CatalogReply.notApplicableStatus)
    }

    /// What does not fit the catalog changes nothing (`CatalogBench.applying`).
    @Test(arguments: [
        (CatalogSplitNode.pane(session: T.a1), "a split has 2 to 8 panes"),
        (T.side(T.a1, T.new), "no session \(T.new)"),
        (T.side(T.a1, T.a1), "a split names a session twice"),
        (T.side(T.a1, T.b1), "a split's sessions are in one workspace"),
    ])
    func layoutThatDoesNotFitTheCatalogIsRefused(layout: CatalogSplitNode, message: String) {
        let reply = T.applying(.split(id: 1, split: T.new, layout: layout)).reply

        #expect(reply == .notApplicable(id: 1, message))
    }

    @Test func aSessionThatIsAPaneOfAnotherSplitIsRefused() {
        let reply = T.applying(.split(id: 1, split: T.new, layout: T.side(T.a2, T.a1)), to: T.withSplit).reply

        #expect(reply == .notApplicable(id: 1, "session \(T.a2) is a pane of split \(T.split)"))
    }

    /// A session no workspace has is no tab, and no pane either.
    @Test func sessionsOfNoWorkspaceAreRefused() {
        var catalog = T.start

        catalog.sessions += [T.session(T.new, in: nil), T.session(CatalogSamples.paneID, in: nil)]

        let reply = T.applying(.split(id: 1, split: T.split, layout: T.side(T.new, CatalogSamples.paneID)), to: catalog).reply

        #expect(reply == .notApplicable(id: 1, "a split's sessions are in one workspace"))
    }

    @Test(arguments: ["5c0d1e2f-3a4b-4c5d-8e6f-7a8b9c0d1e2f", "split", ""])
    func idThatIsNoUUIDIsRefused(id: String) {
        let reply = T.applying(.split(id: 1, split: id, layout: T.side(T.a1, T.a2))).reply

        #expect(reply.status == SessionExitStatus.usage)
    }

    @Test func splitThatNamesNoSplitIsRefused() {
        var request = CatalogRequest(ask: CatalogRequest.splitWord, id: 1)

        request.layout = T.side(T.a1, T.a2)

        #expect(T.applying(request).reply.status == SessionExitStatus.usage)
    }
}
