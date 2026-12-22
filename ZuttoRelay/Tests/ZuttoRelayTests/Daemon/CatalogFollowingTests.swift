//
//  CatalogFollowingTests.swift
//  ZuttoRelayTests
//

import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// A subscriber's copy of the catalog as it follows the events: a gap is noticed and
/// changes nothing, a snapshot replaces everything, and what changes no catalog
/// leaves it as it was. That following a request's events comes to the agent's
/// catalog is checked with every request in the tests of applying.
struct CatalogFollowingTests {
    private typealias T = CatalogBench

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
        let other = CatalogSamples.catalog(revision: 2)

        let followed = catalog.follow(.snapshot(other))

        #expect(followed)
        #expect(catalog == other)
    }

    @Test func whatChangesNoCatalogLeavesItAsItWas() {
        var catalog = T.start

        let events: [CatalogEvent] = [
            .status([T.a1: [CatalogProgramStatus(id: "", state: "done")]]),
            .facts([T.a1: CatalogFacts(directory: "/tmp")]),
            .retiring,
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

    /// A change to what the copy does not have means the copy is not the agent's.
    @Test(arguments: [CatalogEvent.sessionChangedWord, CatalogEvent.sessionEndedWord, CatalogEvent.sessionRestartedWord])
    func changeOfASessionTheCopyDoesNotHaveIsAGap(word: String) {
        var catalog = T.start
        let followed = catalog.follow(.session(word, T.session(T.new, in: T.a), revision: 6))

        #expect(followed == false)
        #expect(catalog == T.start)
    }

    @Test func changeOfAWorkspaceTheCopyDoesNotHaveIsAGap() {
        var catalog = T.start
        let followed = catalog.follow(.workspace(CatalogEvent.workspaceChangedWord, CatalogWorkspace(id: T.new, number: 9), revision: 6))

        #expect(followed == false)
        #expect(catalog == T.start)
    }

    @Test func changeOfAFolderTheCopyDoesNotHaveIsAGap() {
        var catalog = T.withFolders
        let followed = catalog.follow(.folder(CatalogEvent.folderChangedWord, CatalogFolder(id: T.new, name: "N"), revision: 6))

        #expect(followed == false)
        #expect(catalog == T.withFolders)
    }

    /// A workspace in a folder the copy does not have would be in none here.
    @Test(arguments: [CatalogEvent.workspaceAddedWord, CatalogEvent.workspaceChangedWord, CatalogEvent.workspaceMovedWord, CatalogEvent.workspaceClosedWord])
    func workspaceInAFolderTheCopyDoesNotHaveIsAGap(word: String) {
        var catalog = T.withFolders
        let followed = catalog.follow(.workspace(word, CatalogWorkspace(id: T.a, number: 1, folder: T.new), at: 0, revision: 6))

        #expect(followed == false)
        #expect(catalog == T.withFolders)
    }

    /// A folder the copy does not have closed or moved is no gap, as a workspace's
    /// is not: it is followed and its revision counted, a closed one changing
    /// nothing and a moved one added where the event says.
    @Test func folderClosedOrMovedThatTheCopyDoesNotHaveIsFollowed() {
        var closed = T.withFolders
        var moved = T.withFolders
        let new = CatalogFolder(id: T.new, name: "N")

        let closedIsFollowed = closed.follow(.folder(CatalogEvent.folderClosedWord, new, revision: 6))
        let movedIsFollowed = moved.follow(.folder(CatalogEvent.folderMovedWord, new, at: 3, revision: 6))

        #expect(closedIsFollowed)
        #expect(closed.revision == 6)
        #expect(closed.folders == T.withFolders.folders)
        #expect(closed.workspaces == T.withFolders.workspaces)
        #expect(movedIsFollowed)
        #expect(moved.revision == 6)
        #expect(T.siblings(in: nil, moved) == [T.a, T.c, T.f, T.new, T.g])
    }

    /// A folder in one the copy does not have, or in itself, would be nowhere here.
    @Test(arguments: [CatalogEvent.folderAddedWord, CatalogEvent.folderChangedWord, CatalogEvent.folderMovedWord], [T.new, T.f, T.g])
    func folderInOneThatCannotHoldItIsAGap(word: String, parent: String) {
        var catalog = T.applying(.move(id: 1, folder: T.g, into: T.f, to: 0), to: T.withFolders).catalog
        let before = catalog
        let followed = catalog.follow(.folder(word, CatalogFolder(id: T.f, name: "F", folder: parent), at: 0, revision: 7))

        #expect(followed == false)
        #expect(catalog == before)
    }

    /// A catalog without folders leaves them out of its snapshot.
    @Test func snapshotWithoutFoldersHasNone() {
        var catalog = T.withFolders
        var snapshot = CatalogEvent.snapshot(T.start)

        snapshot.folders = nil

        let followed = catalog.follow(snapshot)

        #expect(followed)
        #expect(catalog.folders.isEmpty)
        #expect(catalog == T.start)
    }

    /// Many requests and changes one after another, followed from the start by one
    /// subscriber, come to the agent's catalog.
    @Test func subscriberThatFollowsEveryEventHasTheAgentsCatalog() {
        let requests: [CatalogRequest] = [
            .create(id: 1, CatalogWorkspace(id: T.new, number: 3), at: 0),
            .create(id: 2, session: CatalogSamples.sessionID, in: T.new, name: "x"),
            .move(id: 3, workspace: T.new, session: T.a1, to: 0),
            .rename(id: 4, workspace: T.b, to: "Home"),
            .set(id: 5, workspace: T.new, icon: "star"),
            .move(id: 6, workspace: T.b, to: 0),
            .close(id: 7, workspace: T.a),
            .close(id: 8, session: T.b1),
            .restart(id: 9, session: T.a1),
        ]

        var agent = T.start
        var events: [CatalogEvent] = []

        for request in requests {
            events += agent.apply(request, socketFolder: T.folder).events
        }

        events += [agent.end(session: T.a1), agent.restart(session: T.a1), agent.set(directory: "/tmp", session: CatalogSamples.sessionID)].compactMap { $0 }

        #expect(agent.workspaces.map(\.id) == [T.b, T.new])
        #expect(T.order(in: T.new, agent) == [T.a1, CatalogSamples.sessionID])
        T.expectFollowed(events, from: T.start, to: agent)
    }
}
