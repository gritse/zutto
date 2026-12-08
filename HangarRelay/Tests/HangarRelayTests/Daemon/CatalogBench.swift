//
//  CatalogBench.swift
//  HangarRelayTests
//

import Testing
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// A catalog to change, which the tests of applying and keeping share: two
/// workspaces, A and B, and three sessions, two in A with one of B's between them.
/// Every change made through it is checked against a subscriber: one that follows
/// the events from the catalog before has the catalog after.
enum CatalogBench {
    static let a = "0A000000-0000-4000-8000-00000000000A"
    static let b = "0B000000-0000-4000-8000-00000000000B"
    static let a1 = "1A000000-0000-4000-8000-0000000000A1"
    static let a2 = "2A000000-0000-4000-8000-0000000000A2"
    static let b1 = "1B000000-0000-4000-8000-0000000000B1"
    static let new = "3C000000-0000-4000-8000-0000000000C3"

    static let folder = CatalogSamples.socketFolder

    static var start: Catalog {
        Catalog(
            id: CatalogSamples.catalogID,
            revision: 5,
            workspaces: [CatalogWorkspace(id: a, number: 1), CatalogWorkspace(id: b, number: 2, name: "B")],
            sessions: [session(a1, in: a), session(b1, in: b), session(a2, in: a)]
        )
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
    }
}
