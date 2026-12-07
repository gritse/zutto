//
//  CatalogFollowingTests.swift
//  HangarRelayTests
//

import Testing
@testable import HangarRelay

/// A subscriber's copy of the catalog as it follows the events: a gap is noticed and
/// changes nothing, a snapshot replaces everything, and what changes no catalog
/// leaves it as it was. That following a request's events comes to the agent's
/// catalog is checked with every request in the tests of applying.
struct CatalogFollowingTests {
    private typealias T = CatalogApplying

    @Test func eventThatDoesNotFollowTheRevisionIsAGapAndChangesNothing() {
        var catalog = T.start
        let added = CatalogEvent.workspace(CatalogEvent.workspaceAddedWord, CatalogWorkspace(id: T.new, number: 3), revision: 7)

        let gap = catalog.follow(added)

        #expect(gap == false)
        #expect(catalog == T.start)

        var behind = added

        behind.revision = 5

        let behindToo = catalog.follow(behind)

        #expect(behindToo == false)
        #expect(catalog == T.start)
    }

    @Test func snapshotReplacesTheCatalogWhateverItsRevision() {
        var catalog = T.start
        let other = Catalog(revision: 2, workspaces: [CatalogSamples.workspace], sessions: [CatalogSamples.session])

        let followed = catalog.follow(.snapshot(other))

        #expect(followed)
        #expect(catalog == other)
    }

    @Test func whatChangesNoCatalogLeavesItAsItWas() {
        var catalog = T.start

        let events: [CatalogEvent] = [
            .status([T.a1: [CatalogProgramStatus(id: "", state: "done")]]),
            .facts([T.a1: CatalogFacts(directory: "/tmp")]),
            .retiring(revision: 5),
        ]

        for event in events {
            let followed = catalog.follow(event)

            #expect(followed)
        }

        #expect(catalog == T.start)
    }

    @Test func eventThatIsNotKnownCountsItsRevisionAndNothingElse() {
        var catalog = T.start

        let followed = catalog.follow(CatalogEvent(event: "workspace_pinned", revision: 6))

        #expect(followed)
        #expect(catalog.revision == 6)
        #expect(catalog.workspaces == T.start.workspaces)
        #expect(catalog.sessions == T.start.sessions)
    }
}
