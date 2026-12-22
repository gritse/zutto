//
//  CatalogBenchWorkspacesTests.swift
//  ZuttoRelayTests
//

import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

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

    /// A workspace another Zutto put a session into is kept by a close that asks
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

    // MARK: Folders

    /// A workspace's place is its place among those with the same parent: here F has B
    /// and D, with C between them among all items.
    @Test func createInAFolderPutsItAmongTheFoldersWorkspaces() {
        let new = CatalogWorkspace(id: T.new, number: 5, folder: T.f)
        let (catalog, reply, events) = T.applying(.create(id: 1, new, at: 1), to: T.withFolders)

        #expect(reply == .done(id: 1, revision: 6))
        #expect(T.order(inFolder: T.f, catalog) == [T.b, T.new, T.d])
        #expect(T.order(inFolder: nil, catalog) == [T.a, T.c])
        #expect(events == [.workspace(CatalogEvent.workspaceAddedWord, new, at: 1, revision: 6)])
    }

    @Test func createInAFolderWithoutAPlacePutsItLastThere() {
        let new = CatalogWorkspace(id: T.new, number: 5, folder: T.g)
        let (catalog, _, events) = T.applying(.create(id: 1, new), to: T.withFolders)

        #expect(T.order(inFolder: T.g, catalog) == [T.new])
        #expect(events.first?.index == 0)
    }

    /// An empty folder is none: the workspace is at the top level.
    @Test func createInAnEmptyFolderMakesItLoose() {
        var request = CatalogRequest.create(id: 1, CatalogWorkspace(id: T.new, number: 5), at: 0)

        request.folder = ""

        let catalog = T.applying(request, to: T.withFolders).catalog

        #expect(T.order(inFolder: nil, catalog) == [T.new, T.a, T.c])
        #expect(catalog.workspace(T.new)?.folder == nil)
    }

    /// A place before the first or past the last of the folder's is kept within
    /// them, for a new workspace and a moved one.
    @Test func aPlaceInAFolderIsKeptWithinItsWorkspaces() {
        let early = T.applying(.create(id: 1, CatalogWorkspace(id: T.new, number: 5, folder: T.f), at: -3), to: T.withFolders)
        let late = T.applying(.create(id: 1, CatalogWorkspace(id: T.new, number: 5, folder: T.f), at: 9), to: T.withFolders)
        let movedEarly = T.applying(.move(id: 1, workspace: T.a, into: T.f, to: -1), to: T.withFolders)
        let movedLate = T.applying(.move(id: 1, workspace: T.a, into: T.f, to: 9), to: T.withFolders)

        #expect(T.order(inFolder: T.f, early.catalog) == [T.new, T.b, T.d])
        #expect(early.events.first?.index == 0)
        #expect(T.order(inFolder: T.f, late.catalog) == [T.b, T.d, T.new])
        #expect(late.events.first?.index == 2)
        #expect(T.order(inFolder: T.f, movedEarly.catalog) == [T.a, T.b, T.d])
        #expect(movedEarly.events.first?.index == 0)
        #expect(T.order(inFolder: T.f, movedLate.catalog) == [T.b, T.d, T.a])
        #expect(movedLate.events.first?.index == 2)
    }

    /// A workspace made again, after a reconnection, is done with no event, also
    /// when the folder it names is gone by now.
    @Test func createOfAWorkspaceThatIsThereInAFolderThatIsGoneIsDoneWithNoEvent() {
        let (catalog, reply, events) = T.applying(.create(id: 1, CatalogWorkspace(id: T.b, number: 2, folder: T.new)), to: T.withFolders)

        #expect(reply == .done(id: 1, revision: 5))
        #expect(catalog == T.withFolders)
        #expect(events.isEmpty)
    }

    @Test func createInAFolderThatIsNotThereDoesNotFitAndMakesNothing() {
        let reply = T.applying(.create(id: 1, CatalogWorkspace(id: T.new, number: 5, folder: T.new)), to: T.withFolders).reply

        #expect(reply == .notApplicable(id: 1, "no folder \(T.new)"))
    }

    @Test(arguments: [T.f.lowercased(), "infra"])
    func aFolderThatIsNoUUIDIsRefused(folder: String) {
        let create = CatalogRequest.create(id: 1, CatalogWorkspace(id: T.new, number: 5, folder: folder))
        let move = CatalogRequest.move(id: 1, workspace: T.a, into: folder, to: 0)

        #expect(T.applying(create, to: T.withFolders).reply.status == SessionExitStatus.usage)
        #expect(T.applying(move, to: T.withFolders).reply.status == SessionExitStatus.usage)
    }

    @Test func moveIntoAFolderPutsItThereAndTellsTheWorkspaceWithItsFolder() {
        let (catalog, reply, events) = T.applying(.move(id: 1, workspace: T.a, into: T.f, to: 1), to: T.withFolders)
        let moved = CatalogWorkspace(id: T.a, number: 1, folder: T.f)

        #expect(reply == .done(id: 1, revision: 6))
        #expect(T.order(inFolder: T.f, catalog) == [T.b, T.a, T.d])
        #expect(T.order(inFolder: nil, catalog) == [T.c])
        #expect(events == [.workspace(CatalogEvent.workspaceMovedWord, moved, at: 1, revision: 6)])
    }

    /// At the same place among other siblings is a move all the same.
    @Test func moveIntoAnotherFolderAtTheSamePlaceIsAMove() {
        let (catalog, _, events) = T.applying(.move(id: 1, workspace: T.a, into: T.g, to: 0), to: T.withFolders)

        #expect(T.order(inFolder: T.g, catalog) == [T.a])
        #expect(events.map(\.index) == [0])
    }

    @Test func moveOutOfAFolderPutsItAmongTheLooseOnes() {
        let (catalog, _, events) = T.applying(.move(id: 1, workspace: T.d, into: nil, to: 1), to: T.withFolders)

        #expect(T.order(inFolder: nil, catalog) == [T.a, T.d, T.c])
        #expect(T.order(inFolder: T.f, catalog) == [T.b])
        #expect(events.first?.workspace?.folder == nil)
        #expect(events.first?.index == 1)
    }

    /// Without a folder a move keeps the workspace in its own, and its index is
    /// among the workspaces and folders there.
    @Test func moveWithoutAFolderMovesItAmongItsSiblings() {
        let inFolder = T.applying(.move(id: 1, workspace: T.d, to: 0), to: T.withFolders)
        let loose = T.applying(.move(id: 2, workspace: T.c, to: 0), to: T.withFolders)

        #expect(T.order(inFolder: T.f, inFolder.catalog) == [T.d, T.b])
        #expect(inFolder.events.first?.workspace?.folder == T.f)
        #expect(T.order(inFolder: nil, loose.catalog) == [T.c, T.a])
    }

    /// Where it is already, among its siblings, it stays where it is among all of
    /// them too: the subscriber is told nothing.
    @Test(arguments: [
        CatalogRequest.move(id: 1, workspace: T.c, to: 1),
        .move(id: 1, workspace: T.d, to: 9),
        .move(id: 1, workspace: T.b, into: T.f, to: 0),
        .move(id: 1, workspace: T.a, into: nil, to: 0),
    ])
    func moveToWhereItIsIsDoneWithNoEvent(request: CatalogRequest) {
        let (catalog, reply, events) = T.applying(request, to: T.withFolders)

        #expect(reply == .done(id: 1, revision: 5))
        #expect(catalog == T.withFolders)
        #expect(events.isEmpty)
    }

    /// Its place counts the folders too, and is told as it is among both.
    @Test func aWorkspaceGoesAfterAFolder() {
        let last = T.applying(.move(id: 1, workspace: T.a, to: 9), to: T.withFolders)
        let between = T.applying(.move(id: 1, workspace: T.a, to: 2), to: T.withFolders)
        let new = T.applying(.create(id: 1, CatalogWorkspace(id: T.new, number: 5), at: 3), to: T.withFolders)

        #expect(T.siblings(in: nil, last.catalog) == [T.c, T.f, T.g, T.a])
        #expect(last.events.map(\.index) == [3])
        #expect(T.siblings(in: nil, between.catalog) == [T.c, T.f, T.a, T.g])
        #expect(between.events.map(\.index) == [2])
        #expect(T.siblings(in: nil, new.catalog) == [T.a, T.c, T.f, T.new, T.g])
    }

    /// An id names one item in the order, so a folder's is not a workspace's too.
    @Test func createWithAFoldersIdDoesNotFit() {
        let reply = T.applying(.create(id: 1, CatalogWorkspace(id: T.f, number: 5)), to: T.withFolders).reply

        #expect(reply == .notApplicable(id: 1, "a folder has the id \(T.f)"))
    }

    @Test func moveIntoAFolderThatIsNotThereDoesNotFit() {
        let reply = T.applying(.move(id: 1, workspace: T.a, into: T.new, to: 0), to: T.withFolders).reply

        #expect(reply == .notApplicable(id: 1, "no folder \(T.new)"))
    }

    /// A folder stays when its last workspace closes.
    @Test func closingTheWorkspacesOfAFolderLeavesItEmpty() {
        let (closed, _, _) = T.applying(.close(id: 1, workspace: T.b), to: T.withFolders)
        let (catalog, _, _) = T.applying(.close(id: 2, workspace: T.d), to: closed)

        #expect(catalog.folders == T.withFolders.folders)
        #expect(T.order(inFolder: T.f, catalog).isEmpty)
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
