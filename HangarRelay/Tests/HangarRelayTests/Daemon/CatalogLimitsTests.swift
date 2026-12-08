//
//  CatalogLimitsTests.swift
//  HangarRelayTests
//

import Foundation
import Testing
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// What a Hangar may put into the catalog: over a limit, a request does not fit it,
/// and changes nothing.
struct CatalogLimitsTests {
    private typealias T = CatalogBench

    private static let long = String(repeating: "é", count: CatalogLimits.textBytes / 2 + 1)

    @Test(arguments: [
        CatalogRequest.create(id: 1, CatalogWorkspace(id: T.new, number: 3, name: long)),
        CatalogRequest.rename(id: 1, workspace: T.a, to: long),
        CatalogRequest.set(id: 1, workspace: T.a, icon: long),
        CatalogRequest.set(id: 1, workspace: T.a, color: long),
        CatalogRequest.rename(id: 1, workspace: T.a, session: T.a1, to: long),
        CatalogRequest.create(id: 1, session: T.new, in: T.a, directory: "/" + String(repeating: "d", count: CatalogLimits.directoryBytes)),
    ])
    func textOverItsLimitDoesNotFitTheCatalog(request: CatalogRequest) {
        let (catalog, reply, events) = T.applying(request)

        #expect(reply.status == CatalogReply.notApplicableStatus)
        #expect(catalog == T.start)
        #expect(events.isEmpty)
    }

    @Test func textAtItsLimitFits() {
        let name = String(repeating: "n", count: CatalogLimits.textBytes)

        #expect(T.applying(.rename(id: 1, workspace: T.a, to: name)).catalog.workspace(T.a)?.name == name)
    }

    @Test func workspaceOverTheMostIsRefusedAndOneThatIsThereIsStillDone() {
        var catalog = Catalog(id: T.new)

        for number in 0..<CatalogLimits.workspaces {
            _ = catalog.apply(.create(id: 1, CatalogWorkspace(id: UUID().uuidString, number: number)), socketFolder: T.folder)
        }

        let full = catalog
        let reply = catalog.apply(.create(id: 2, CatalogWorkspace(id: T.a, number: 1)), socketFolder: T.folder).reply
        let again = catalog.apply(.create(id: 3, full.workspaces[0]), socketFolder: T.folder).reply

        #expect(full.workspaces.count == CatalogLimits.workspaces)
        #expect(reply.status == CatalogReply.notApplicableStatus)
        #expect(again == .done(id: 3, revision: full.revision))
        #expect(catalog == full)
    }

    @Test func sessionOverTheMostIsRefused() {
        var catalog = T.start

        while catalog.sessions.count < CatalogLimits.sessions {
            _ = catalog.apply(.create(id: 1, session: UUID().uuidString, in: T.b), socketFolder: T.folder)
        }

        let full = catalog
        let reply = catalog.apply(.create(id: 2, session: T.new, in: T.a), socketFolder: T.folder).reply

        #expect(reply.status == CatalogReply.notApplicableStatus)
        #expect(catalog == full)
    }
}
