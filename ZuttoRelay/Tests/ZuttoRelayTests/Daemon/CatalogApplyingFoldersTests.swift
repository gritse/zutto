//
//  CatalogApplyingFoldersTests.swift
//  ZuttoRelayTests
//

import Foundation
import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The requests that change a folder at the top level: made, renamed, moved among the
/// workspaces and folders there and closed, each with one event, what was in it in its
/// place with no event of its own, what does not fit refused, and what is asked again
/// done with none. Every change is checked against a subscriber that follows its events
/// (`CatalogBench`). Folders in folders are in `CatalogNestedFoldersTests`.
struct CatalogApplyingFoldersTests {
    private typealias T = CatalogBench

    private static var folderF: CatalogFolder {
        CatalogFolder(id: T.f, name: "F")
    }

    @Test func createPutsTheFolderLastAndTellsWhere() {
        let new = CatalogFolder(id: T.new, name: "Infra")
        let (catalog, reply, events) = T.applying(.create(id: 1, folder: new), to: T.withFolders)

        #expect(reply == .done(id: 1, revision: 6))
        #expect(catalog.folders.map(\.id) == [T.f, T.g, T.new])
        #expect(events == [.folder(CatalogEvent.folderAddedWord, new, at: 4, revision: 6)])
        #expect(catalog.workspaces == T.withFolders.workspaces)
    }

    @Test func createPutsTheFolderWhereItIsAsked() {
        let new = CatalogFolder(id: T.new, name: "Infra")

        #expect(T.applying(.create(id: 1, folder: new, at: 0), to: T.withFolders).catalog.folders.map(\.id) == [T.new, T.f, T.g])
        #expect(T.siblings(in: nil, T.applying(.create(id: 1, folder: new, at: 1), to: T.withFolders).catalog) == [T.a, T.new, T.c, T.f, T.g])
        #expect(T.applying(.create(id: 1, folder: new, at: 9), to: T.withFolders).events.first?.index == 4)
        #expect(T.applying(.create(id: 1, folder: new, at: -1), to: T.withFolders).events.first?.index == 0)
    }

    /// Made again after a reconnection, under another name too, it changes nothing.
    @Test func createOfAFolderThatIsThereIsDoneWithNoEvent() {
        let (catalog, reply, events) = T.applying(.create(id: 1, folder: CatalogFolder(id: T.f, name: "Other")), to: T.withFolders)

        #expect(reply == .done(id: 1, revision: 5))
        #expect(catalog == T.withFolders)
        #expect(events.isEmpty)
    }

    /// A folder has a name: an empty one is none.
    @Test(arguments: ["", nil] as [String?])
    func createWithoutANameIsRefused(name: String?) {
        var request = CatalogRequest.create(id: 1, folder: CatalogFolder(id: T.new, name: "Infra"))

        request.name = name

        #expect(T.applying(request).reply == .refused(id: 1, "a new folder needs its name"))
    }

    @Test(arguments: [T.new.lowercased(), "infra", ""])
    func idThatIsNoUUIDIsRefused(id: String) {
        let requests: [CatalogRequest] = [
            .create(id: 1, folder: CatalogFolder(id: id, name: "Infra")),
            .rename(id: 1, folder: id, to: "Infra"),
            .move(id: 1, folder: id, to: 0),
            .close(id: 1, folder: id),
        ]

        for request in requests {
            #expect(T.applying(request, to: T.withFolders).reply.status == SessionExitStatus.usage)
        }
    }

    @Test func renameChangesTheNameAndTellsTheFolder() {
        let (catalog, reply, events) = T.applying(.rename(id: 1, folder: T.f, to: "Infrastructure"), to: T.withFolders)
        let renamed = CatalogFolder(id: T.f, name: "Infrastructure")

        #expect(reply == .done(id: 1, revision: 6))
        #expect(catalog.folder(T.f) == renamed)
        #expect(events == [.folder(CatalogEvent.folderChangedWord, renamed, revision: 6)])
    }

    @Test func renameToTheNameItHasIsDoneWithNoEvent() {
        let (catalog, reply, events) = T.applying(.rename(id: 1, folder: T.f, to: "F"), to: T.withFolders)

        #expect(reply == .done(id: 1, revision: 5))
        #expect(catalog == T.withFolders)
        #expect(events.isEmpty)
    }

    /// A folder has a name: an empty one is none, which it cannot be renamed to.
    @Test(arguments: ["", nil] as [String?])
    func renameToNothingIsRefused(name: String?) {
        let reply = T.applying(.rename(id: 1, folder: T.f, to: name), to: T.withFolders).reply

        #expect(reply.status == SessionExitStatus.usage)
    }

    @Test func moveTellsTheFoldersNewPlace() {
        let (catalog, reply, events) = T.applying(.move(id: 1, folder: T.g, to: 0), to: T.withFolders)

        #expect(reply == .done(id: 1, revision: 6))
        #expect(catalog.folders.map(\.id) == [T.g, T.f])
        #expect(events == [.folder(CatalogEvent.folderMovedWord, CatalogFolder(id: T.g, name: "G"), at: 0, revision: 6)])
        #expect(catalog.workspaces == T.withFolders.workspaces)
    }

    @Test func moveGoesBetweenTheWorkspaces() {
        let (catalog, _, events) = T.applying(.move(id: 1, folder: T.f, to: 1), to: T.withFolders)

        #expect(T.siblings(in: nil, catalog) == [T.a, T.f, T.c, T.g])
        #expect(T.siblings(in: T.f, catalog) == [T.b, T.d])
        #expect(events.map(\.index) == [1])
    }

    @Test(arguments: [3, 7])
    func moveToWhereItIsIsDoneWithNoEvent(index: Int) {
        let (catalog, reply, events) = T.applying(.move(id: 1, folder: T.g, to: index), to: T.withFolders)

        #expect(reply == .done(id: 1, revision: 5))
        #expect(catalog == T.withFolders)
        #expect(events.isEmpty)
    }

    @Test func moveWithoutAPlaceIsRefused() {
        var request = CatalogRequest.move(id: 1, folder: T.f, to: 0)

        request.index = nil

        #expect(T.applying(request, to: T.withFolders).reply.status == SessionExitStatus.usage)
    }

    @Test func changeOfAFolderThatIsNotThereDoesNotFit() {
        for request in [CatalogRequest.rename(id: 1, folder: T.new, to: "x"), .move(id: 1, folder: T.new, to: 0)] {
            #expect(T.applying(request, to: T.withFolders).reply == .notApplicable(id: 1, "no folder \(T.new)"))
        }
    }

    /// Its workspaces stay, in the order they had, where the folder was: one event tells
    /// it, and the subscriber works out the rest.
    @Test func closeTakesTheFolderAwayAndItsWorkspacesOutOfIt() {
        let (catalog, reply, events) = T.applying(.close(id: 1, folder: T.f), to: T.withFolders)

        #expect(reply == .done(id: 1, revision: 6))
        #expect(catalog.folders.map(\.id) == [T.g])
        #expect(T.siblings(in: nil, catalog) == [T.a, T.c, T.b, T.d, T.g])
        #expect(catalog.workspaces.allSatisfy { $0.folder == nil })
        #expect(catalog.sessions == T.withFolders.sessions)
        #expect(events == [.folder(CatalogEvent.folderClosedWord, Self.folderF, revision: 6)])
    }

    @Test func closeOfAnEmptyFolderTakesItAlone() {
        let (catalog, _, events) = T.applying(.close(id: 1, folder: T.g), to: T.withFolders)

        #expect(catalog.folders.map(\.id) == [T.f])
        #expect(catalog.workspaces == T.withFolders.workspaces)
        #expect(events.map(\.event) == [CatalogEvent.folderClosedWord])
    }

    @Test func closeOfAFolderThatIsGoneIsDoneWithNoEvent() {
        let (catalog, reply, events) = T.applying(.close(id: 1, folder: T.new), to: T.withFolders)

        #expect(reply == .done(id: 1, revision: 5))
        #expect(catalog == T.withFolders)
        #expect(events.isEmpty)
    }

    /// `set` and `restart` change no folder, there or not.
    @Test(arguments: [CatalogRequest.setWord, CatalogRequest.restartWord, "juggle"], [T.f, T.new])
    func whatIsNoChangeToAFolderIsRefused(ask: String, folder: String) {
        var request = CatalogRequest(ask: ask, id: 1)

        request.folder = folder
        request.icon = "star"
        request.outdated = true

        let reply = T.applying(request, to: T.withFolders).reply

        #expect(reply == .refused(id: 1, "\(ask) is no change to a folder"))
    }

    /// A request that names a workspace is about the workspace, and its folder is
    /// where the workspace goes.
    @Test func aRequestThatNamesAWorkspaceIsAboutTheWorkspace() {
        let (catalog, _, events) = T.applying(.rename(id: 1, workspace: T.a, folder: T.f, to: "Home"), to: T.withFolders)

        #expect(catalog.workspace(T.a)?.name == "Home")
        #expect(catalog.folder(T.f)?.name == "F")
        #expect(events.map(\.event) == [CatalogEvent.workspaceChangedWord])
    }

    /// A request that names a session is about the session, and leaves the folder
    /// it names as it is.
    @Test func aRequestThatNamesASessionIsAboutTheSession() {
        var request = CatalogRequest.rename(id: 1, workspace: T.a, session: T.a1, to: "build")

        request.folder = T.f

        let (catalog, _, events) = T.applying(request, to: T.withFolders)

        #expect(catalog.session(T.a1)?.name == "build")
        #expect(catalog.folders == T.withFolders.folders)
        #expect(catalog.workspaces == T.withFolders.workspaces)
        #expect(events.map(\.event) == [CatalogEvent.sessionChangedWord])
    }

    /// The `split` word is about the split, whatever else the request names.
    @Test func theSplitWordIsAboutTheSplit() {
        var request = CatalogRequest.split(id: 1, split: T.split, layout: T.side(T.a1, T.a2))

        request.folder = T.f

        let (catalog, _, events) = T.applying(request, to: T.withFolders)

        #expect(catalog.splits.map(\.id) == [T.split])
        #expect(catalog.folders == T.withFolders.folders)
        #expect(events.map(\.event) == [CatalogEvent.splitChangedWord])
    }

    @Test func folderOverTheMostIsRefusedAndOneThatIsThereIsStillDone() {
        var catalog = T.start

        for index in 0..<CatalogLimits.folders {
            _ = catalog.apply(.create(id: 1, folder: CatalogFolder(id: UUID().uuidString, name: "\(index)")), socketFolder: T.folder)
        }

        let full = catalog
        let more = T.applying(.create(id: 2, folder: CatalogFolder(id: T.f, name: "F")), to: full)
        let again = T.applying(.create(id: 3, folder: full.folders[0]), to: full)

        #expect(full.folders.count == CatalogLimits.folders)
        #expect(more.reply == .notApplicable(id: 2, "a catalog has at most \(CatalogLimits.folders) folders"))
        #expect(again.reply == .done(id: 3, revision: full.revision))
        T.expectFoldersHold(in: full)
    }

    /// Many folder requests one after another, followed from the start by one
    /// subscriber, come to the agent's catalog.
    @Test func subscriberThatFollowsEveryEventHasTheAgentsCatalog() {
        let requests: [CatalogRequest] = [
            .create(id: 1, folder: CatalogFolder(id: T.new, name: "N"), at: 0),
            .move(id: 2, workspace: T.a, into: T.new, to: 0),
            .create(id: 3, CatalogWorkspace(id: CatalogSamples.workspaceID, number: 9, folder: T.new)),
            .move(id: 4, workspace: T.c, into: T.f, to: 1),
            .rename(id: 5, folder: T.f, to: "Infra"),
            .move(id: 6, folder: T.g, to: 0),
            .move(id: 7, workspace: T.d, into: nil, to: 0),
            .close(id: 8, workspace: T.b),
            .close(id: 9, folder: T.new),
            .move(id: 10, workspace: T.a, to: 0),
        ]

        var agent = T.withFolders
        var events: [CatalogEvent] = []

        for request in requests {
            let (reply, told) = agent.apply(request, socketFolder: T.folder)

            #expect(reply.status == SessionExitStatus.done)
            events += told
        }

        #expect(agent.folders.map(\.id) == [T.g, T.f])
        #expect(T.order(inFolder: T.f, agent) == [T.c])
        #expect(T.siblings(in: nil, agent) == [T.a, T.d, T.g, CatalogSamples.workspaceID, T.f])
        T.expectFollowed(events, from: T.withFolders, to: agent)
    }
}
