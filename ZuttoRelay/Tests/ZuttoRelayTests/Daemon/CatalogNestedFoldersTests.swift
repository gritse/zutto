//
//  CatalogNestedFoldersTests.swift
//  ZuttoRelayTests
//

import Foundation
import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// Folders in folders (version 4): made in one, moved from one to another with what is
/// in them, never into themselves, and closed with what was in them in their place. Every
/// change is checked against a subscriber that follows its events (`CatalogBench`).
struct CatalogNestedFoldersTests {
    private typealias T = CatalogBench

    /// The bench's folders with G in F, first there: F has G, B and D, and the top level
    /// has A, C and F; and with A in G.
    private static var nested: Catalog {
        var catalog = T.withFolders

        _ = catalog.apply(.move(id: 1, folder: T.g, into: T.f, to: 0), socketFolder: T.folder)
        _ = catalog.apply(.move(id: 2, workspace: T.a, into: T.g, to: 0), socketFolder: T.folder)

        return catalog
    }

    @Test func createPutsTheFolderIntoAnother() {
        let new = CatalogFolder(id: T.new, name: "DNS", folder: T.f)
        let (catalog, reply, events) = T.applying(.create(id: 1, folder: new, at: 1), to: T.withFolders)

        #expect(reply == .done(id: 1, revision: 6))
        #expect(T.siblings(in: T.f, catalog) == [T.b, T.new, T.d])
        #expect(T.siblings(in: nil, catalog) == [T.a, T.c, T.f, T.g])
        #expect(events == [.folder(CatalogEvent.folderAddedWord, new, at: 1, revision: 6)])
    }

    @Test func createWithAnEmptyParentPutsItAtTheTopLevel() {
        var request = CatalogRequest.create(id: 1, folder: CatalogFolder(id: T.new, name: "DNS"))

        request.parent = ""

        #expect(T.siblings(in: nil, T.applying(request, to: T.withFolders).catalog) == [T.a, T.c, T.f, T.g, T.new])
    }

    @Test func moveIntoAnotherTakesWhatIsInItAlong() {
        let (catalog, reply, events) = T.applying(.move(id: 1, folder: T.f, into: T.g, to: 0), to: T.withFolders)
        let moved = CatalogFolder(id: T.f, name: "F", folder: T.g)

        #expect(reply == .done(id: 1, revision: 6))
        #expect(T.siblings(in: nil, catalog) == [T.a, T.c, T.g])
        #expect(T.siblings(in: T.g, catalog) == [T.f])
        #expect(T.siblings(in: T.f, catalog) == [T.b, T.d])
        #expect(events == [.folder(CatalogEvent.folderMovedWord, moved, at: 0, revision: 6)])
    }

    @Test func moveWithAnEmptyParentPutsItAtTheTopLevel() {
        let (catalog, _, events) = T.applying(.move(id: 1, folder: T.g, into: nil, to: 0), to: Self.nested)

        #expect(T.siblings(in: nil, catalog) == [T.g, T.c, T.f])
        #expect(T.siblings(in: T.g, catalog) == [T.a])
        #expect(events.first?.folder == CatalogFolder(id: T.g, name: "G"))
        #expect(events.map(\.index) == [0])
    }

    /// Without a parent a move keeps the folder in its own.
    @Test func moveWithoutAParentMovesItAmongItsSiblings() {
        let (catalog, _, events) = T.applying(.move(id: 1, folder: T.g, to: 9), to: Self.nested)

        #expect(T.siblings(in: T.f, catalog) == [T.b, T.d, T.g])
        #expect(events.first?.folder?.folder == T.f)
        #expect(events.map(\.index) == [2])
    }

    @Test func moveToWhereItIsIsDoneWithNoEvent() {
        let (catalog, reply, events) = T.applying(.move(id: 1, folder: T.g, into: T.f, to: 0), to: Self.nested)

        #expect(reply == .done(id: 1, revision: 7))
        #expect(catalog == Self.nested)
        #expect(events.isEmpty)
    }

    /// Two Zuttos that move two folders into each other at once come to this.
    @Test(arguments: [T.f, T.g])
    func aFolderDoesNotGoIntoItselfOrWhatIsInIt(parent: String) {
        let reply = T.applying(.move(id: 1, folder: T.f, into: parent, to: 0), to: Self.nested).reply

        #expect(reply == .notApplicable(id: 1, "the folder \(parent) is in the folder \(T.f)"))
    }

    @Test func aParentThatIsNotThereDoesNotFit() {
        let create = CatalogRequest.create(id: 1, folder: CatalogFolder(id: T.new, name: "DNS", folder: T.c))
        let move = CatalogRequest.move(id: 1, folder: T.f, into: T.c, to: 0)

        // C is a workspace.
        #expect(T.applying(create, to: T.withFolders).reply == .notApplicable(id: 1, "no folder \(T.c)"))
        #expect(T.applying(move, to: T.withFolders).reply == .notApplicable(id: 1, "no folder \(T.c)"))
    }

    @Test(arguments: [T.f.lowercased(), "infra"])
    func aParentThatIsNoUUIDIsRefused(parent: String) {
        let create = CatalogRequest.create(id: 1, folder: CatalogFolder(id: T.new, name: "DNS", folder: parent))
        let move = CatalogRequest.move(id: 1, folder: T.g, into: parent, to: 0)

        #expect(T.applying(create, to: T.withFolders).reply.status == SessionExitStatus.usage)
        #expect(T.applying(move, to: T.withFolders).reply.status == SessionExitStatus.usage)
    }

    @Test func createWithAWorkspacesIdDoesNotFit() {
        let reply = T.applying(.create(id: 1, folder: CatalogFolder(id: T.a, name: "A")), to: T.withFolders).reply

        #expect(reply == .notApplicable(id: 1, "a workspace has the id \(T.a)"))
    }

    @Test func aFolderKeepsItsPlaceAndParentWhenItIsRenamed() {
        let (catalog, _, events) = T.applying(.rename(id: 1, folder: T.g, to: "DNS"), to: Self.nested)

        #expect(T.siblings(in: T.f, catalog) == [T.g, T.b, T.d])
        #expect(events.first?.folder == CatalogFolder(id: T.g, name: "DNS", folder: T.f))
    }

    /// What was in it, folders too, is in its parent then, where it was, and what is in
    /// those stays in them.
    @Test func closeLeavesWhatWasInItInItsPlace() {
        let inner = T.applying(.close(id: 1, folder: T.g), to: Self.nested)
        let outer = T.applying(.close(id: 1, folder: T.f), to: Self.nested)

        #expect(T.siblings(in: T.f, inner.catalog) == [T.a, T.b, T.d])
        #expect(T.siblings(in: nil, inner.catalog) == [T.c, T.f])
        #expect(inner.events == [.folder(CatalogEvent.folderClosedWord, CatalogFolder(id: T.g, name: "G", folder: T.f), revision: 8)])

        #expect(T.siblings(in: nil, outer.catalog) == [T.c, T.g, T.b, T.d])
        #expect(T.siblings(in: T.g, outer.catalog) == [T.a])
        #expect(outer.events == [.folder(CatalogEvent.folderClosedWord, CatalogFolder(id: T.f, name: "F"), revision: 8)])
    }
}
