//
//  CatalogBench.swift
//  ZuttoRelayTests
//

import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// A catalog to change, which the tests of applying and keeping share: two
/// workspaces, A and B, and three sessions, two in A with one of B's between them,
/// and the same with a split of A's two (`withSplit`). Every change made through it
/// is checked against a subscriber: one that follows the events from the catalog
/// before has the catalog after.
enum CatalogBench {
    static let a = "0A000000-0000-4000-8000-00000000000A"
    static let b = "0B000000-0000-4000-8000-00000000000B"
    static let a1 = "1A000000-0000-4000-8000-0000000000A1"
    static let a2 = "2A000000-0000-4000-8000-0000000000A2"
    static let b1 = "1B000000-0000-4000-8000-0000000000B1"
    static let new = "3C000000-0000-4000-8000-0000000000C3"
    static let split = "5D000000-0000-4000-8000-0000000000D5"

    static let folder = CatalogSamples.socketFolder

    static var start: Catalog {
        Catalog(
            id: CatalogSamples.catalogID,
            revision: 5,
            workspaces: [CatalogWorkspace(id: a, number: 1), CatalogWorkspace(id: b, number: 2, name: "B")],
            sessions: [session(a1, in: a), session(b1, in: b), session(a2, in: a)]
        )
    }

    /// The start with A's two sessions side by side, a1 on the left.
    static var withSplit: Catalog {
        var catalog = start

        catalog.splits = [CatalogSplit(id: split, layout: side(a1, a2))]

        return catalog
    }

    /// Two panes side by side, the first taking `ratio` of the room.
    static func side(_ first: String, _ second: String, ratio: Double = 0.5) -> CatalogSplitNode {
        .split(axis: .horizontal, ratio: ratio, first: .pane(session: first), second: .pane(session: second))
    }

    /// Sessions in a row, each split off the rest: the deepest layout of so many
    /// panes.
    static func chain(_ sessions: [String]) -> CatalogSplitNode {
        guard sessions.count > 1 else {
            return .pane(session: sessions.first ?? "")
        }

        return .split(axis: .vertical, ratio: 0.5, first: .pane(session: sessions[0]), second: chain(Array(sessions.dropFirst())))
    }

    static func session(_ id: String, in workspace: String?, state: CatalogSessionState = .running) -> CatalogSession {
        CatalogSession(id: id, socket: folder + "/" + id, workspace: workspace, state: state)
    }

    /// The ids of the sessions of a workspace, or of none, in their order.
    static func order(in workspace: String?, _ catalog: Catalog) -> [String] {
        catalog.sessions(in: workspace).map(\.id)
    }

    /// Applies a request to a catalog, and checks the subscriber.
    static func applying(_ request: CatalogRequest, to catalog: Catalog = start) -> (catalog: Catalog, reply: CatalogReply, events: [CatalogEvent]) {
        var applied = catalog
        let (reply, events) = applied.apply(request, socketFolder: folder)

        expectFollowed(events, from: catalog, to: applied)

        if reply.status != SessionExitStatus.done {
            #expect(applied == catalog)
            #expect(events.isEmpty)
        }

        return (applied, reply, events)
    }

    /// Makes a change the agent makes by itself, and checks the subscriber.
    static func keeping(_ catalog: Catalog = start, _ change: (inout Catalog) -> CatalogEvent?) -> (catalog: Catalog, event: CatalogEvent?) {
        var kept = catalog
        let event = change(&kept)

        expectFollowed(event.map { [$0] } ?? [], from: catalog, to: kept)

        return (kept, event)
    }

    /// Checks that following the events from one catalog comes to the other, one
    /// revision for each.
    static func expectFollowed(_ events: [CatalogEvent], from before: Catalog, to after: Catalog) {
        var followed = before

        for event in events {
            let isFollowed = followed.follow(event)

            #expect(isFollowed)
        }

        #expect(followed == after)
        #expect(after.revision == before.revision + events.count)

        expectSplitsHold(in: after)
    }

    /// Checks what is true of every split of a catalog: each leaf a session it has,
    /// no session a leaf twice, in one split or in two, 2 to the most panes, all of
    /// them in one workspace, and every ratio as the catalog keeps it.
    static func expectSplitsHold(in catalog: Catalog) {
        let leaves = catalog.splits.flatMap(\.sessions)

        #expect(Set(leaves).count == leaves.count)

        for split in catalog.splits {
            let workspaces = Set(split.sessions.map { catalog.session($0)?.workspace })

            #expect(split.sessions.allSatisfy { catalog.session($0) != nil })
            #expect((2...CatalogLimits.splitPanes).contains(split.sessions.count))
            #expect(workspaces.count == 1 && !workspaces.contains(nil))
            #expect(split.layout == split.layout.kept)
            #expect(ratios(of: split.layout).allSatisfy { CatalogSplitNode.ratios.contains($0) })
        }
    }

    private static func ratios(of node: CatalogSplitNode) -> [Double] {
        switch node {
        case .pane:
            []

        case .split(_, let ratio, let first, let second):
            [ratio] + ratios(of: first) + ratios(of: second)
        }
    }
}
