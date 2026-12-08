//
//  CatalogBenchWorkspacesTests.swift
//  HangarRelayTests
//

import Testing
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// The requests that change a workspace, applied to the catalog: what they change,
/// the events they make, and what is refused and changes nothing.
struct CatalogBenchWorkspacesTests {
    private typealias T = CatalogBench

    @Test func createPutsTheWorkspaceWhereItIsAskedAndTellsWhere() {
        let new = CatalogWorkspace(id: T.new, number: 3, name: "C", icon: "star", color: "red")
        let (catalog, reply, events) = T.applying(.create(id: 1, new, at: 1))

        #expect(catalog.workspaces.map(\.id) == [T.a, T.new, T.b])
        #expect(reply == .done(id: 1, revision: 6))
        #expect(events == [.workspace(CatalogEvent.workspaceAddedWord, new, at: 1, revision: 6)])
    }

    @Test func createWithoutAPlaceOrPastTheEndPutsItLast() {
        let new = CatalogWorkspace(id: T.new, number: 3)

        #expect(T.applying(.create(id: 1, new)).catalog.workspaces.last == new)
        #expect(T.applying(.create(id: 1, new, at: 9)).events.first?.index == 2)
        #expect(T.applying(.create(id: 1, new, at: -1)).events.first?.index == 0)
    }

    @Test func createOfAWorkspaceThatIsThereIsDoneAndChangesNothing() {
        let (catalog, reply, events) = T.applying(.create(id: 1, CatalogWorkspace(id: T.a, number: 9)))

        #expect(catalog == T.start)
        #expect(reply == .done(id: 1, revision: 5))
        #expect(events.isEmpty)
    }

    @Test func createWithoutANumberOrWithAnIdThatIsNoUUIDIsRefused() {
        var request = CatalogRequest.create(id: 1, CatalogWorkspace(id: T.new, number: 3))

        request.number = nil

        #expect(T.applying(request).reply.status == SessionExitStatus.usage)
        #expect(T.applying(.create(id: 1, CatalogWorkspace(id: T.new.lowercased(), number: 3))).reply.status == SessionExitStatus.usage)
        #expect(T.applying(.create(id: 1, CatalogWorkspace(id: "work", number: 3))).reply.status == SessionExitStatus.usage)
    }

    @Test func renameChangesTheNameAndAnEmptyNameIsNone() {
        let (renamed, _, events) = T.applying(.rename(id: 1, workspace: T.a, to: "Home"))

        #expect(renamed.workspace(T.a)?.name == "Home")
        #expect(events == [.workspace(CatalogEvent.workspaceChangedWord, CatalogWorkspace(id: T.a, number: 1, name: "Home"), revision: 6)])
        #expect(T.applying(.rename(id: 2, workspace: T.b, to: "")).catalog.workspace(T.b)?.name == nil)
        #expect(T.applying(.rename(id: 3, workspace: T.b, to: nil)).events.count == 1)
    }

    @Test func changeToWhatAWorkspaceIsAlreadyMakesNoEvent() {
        #expect(T.applying(.rename(id: 1, workspace: T.b, to: "B")).events.isEmpty)
        #expect(T.applying(.set(id: 2, workspace: T.a, clear: [CatalogRequest.iconField, CatalogRequest.colorField])).events.isEmpty)
        #expect(T.applying(.move(id: 3, workspace: T.b, to: 1)).events.isEmpty)
        #expect(T.applying(.move(id: 4, workspace: T.b, to: 7)).events.isEmpty)
    }

    @Test func setChangesWhatItCarriesClearsWhatItNamesAndKeepsTheRest() {
        let (colored, _, _) = T.applying(.set(id: 1, workspace: T.a, icon: "star", color: "red"))
        let (recolored, _, _) = T.applying(.set(id: 2, workspace: T.a, color: "blue"), to: colored)
        let (cleared, _, events) = T.applying(.set(id: 3, workspace: T.a, clear: [CatalogRequest.iconField, "pattern"]), to: recolored)

        #expect(recolored.workspace(T.a) == CatalogWorkspace(id: T.a, number: 1, icon: "star", color: "blue"))
        #expect(cleared.workspace(T.a) == CatalogWorkspace(id: T.a, number: 1, color: "blue"))
        #expect(events.map(\.event) == [CatalogEvent.workspaceChangedWord])
    }

    /// An empty symbol or colour is none, as an empty name is.
    @Test func setWithAnEmptySymbolOrColourClearsIt() {
        let (colored, _, _) = T.applying(.set(id: 1, workspace: T.a, icon: "star", color: "red"))
        let (cleared, _, _) = T.applying(.set(id: 2, workspace: T.a, icon: "", color: ""), to: colored)

        #expect(cleared.workspace(T.a) == CatalogWorkspace(id: T.a, number: 1))
    }

    @Test func moveTellsTheWorkspacesNewPlace() {
        let (catalog, _, events) = T.applying(.move(id: 1, workspace: T.b, to: 0))

        #expect(catalog.workspaces.map(\.id) == [T.b, T.a])
        #expect(events == [.workspace(CatalogEvent.workspaceMovedWord, CatalogWorkspace(id: T.b, number: 2, name: "B"), at: 0, revision: 6)])
    }

    @Test func moveWithoutAPlaceIsRefused() {
        var request = CatalogRequest.move(id: 1, workspace: T.a, to: 0)

        request.index = nil

        #expect(T.applying(request).reply.status == SessionExitStatus.usage)
    }

    @Test func closeClosesTheSessionsOneByOneAndThenTheWorkspace() {
        let (catalog, reply, events) = T.applying(.close(id: 1, workspace: T.a))

        #expect(catalog.workspaces.map(\.id) == [T.b])
        #expect(catalog.sessions.map(\.id) == [T.b1])
        #expect(events.map(\.event) == [CatalogEvent.sessionClosedWord, CatalogEvent.sessionClosedWord, CatalogEvent.workspaceClosedWord])
        #expect(events.map(\.session?.id) == [T.a1, T.a2, nil])
        #expect(events.map(\.revision) == [6, 7, 8])
        #expect(reply == .done(id: 1, revision: 8))
    }

    /// A workspace another Hangar put a session into is kept by a close that asks
    /// for an empty one: done, with no event.
    @Test func closeOnlyIfEmptyKeepsAWorkspaceWithASession() {
        let (catalog, reply, events) = T.applying(.close(id: 1, workspace: T.b, onlyIfEmpty: true))

        #expect(catalog == T.start)
        #expect(reply == .done(id: 1, revision: 5))
        #expect(events.isEmpty)
    }

    @Test func closeOnlyIfEmptyClosesAWorkspaceWithoutSessions() {
        let (emptied, _, _) = T.applying(.close(id: 1, session: T.b1))
        let (catalog, reply, events) = T.applying(.close(id: 2, workspace: T.b, onlyIfEmpty: true), to: emptied)

        #expect(catalog.workspaces.map(\.id) == [T.a])
        #expect(events.map(\.event) == [CatalogEvent.workspaceClosedWord])
        #expect(reply == .done(id: 2, revision: 7))
    }

    @Test func closeOfAWorkspaceThatIsGoneIsDoneAndChangesNothing() {
        let (catalog, reply, events) = T.applying(.close(id: 1, workspace: T.new))

        #expect(catalog == T.start)
        #expect(reply == .done(id: 1, revision: 5))
        #expect(events.isEmpty)
    }

    @Test func changeOfAWorkspaceThatIsNotThereDoesNotFit() {
        for request in [CatalogRequest.rename(id: 1, workspace: T.new, to: "x"), .set(id: 1, workspace: T.new, icon: "star"), .move(id: 1, workspace: T.new, to: 0)] {
            #expect(T.applying(request).reply == .notApplicable(id: 1, "no workspace \(T.new)"))
        }
    }

    @Test func whatIsNoChangeToTheCatalogIsRefused() {
        for request in [CatalogRequest.list(id: 1), .ping(id: 1), .subscribe(id: 1, since: 0), .end(id: 1, all: true), .retire(id: 1, agent: 9)] {
            #expect(T.applying(request).reply.status == SessionExitStatus.usage)
        }

        var juggle = CatalogRequest(ask: "juggle", id: 2)

        juggle.workspace = T.a

        #expect(T.applying(juggle).reply.status == SessionExitStatus.usage)
    }
}
