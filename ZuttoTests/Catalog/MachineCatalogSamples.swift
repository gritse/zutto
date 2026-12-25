//
//  MachineCatalogSamples.swift
//  ZuttoTests
//

import Foundation
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// A machine's catalog with no window around it, for the tests of what is asked of
/// its agent by the catalog's ids alone (`MachineCatalogAskingTests`,
/// `MachineCatalogChangesTests`).
///
/// The list, from the top: Work, the folder Infra with Play and the folder DNS, in
/// which Deep is, then Lab and the empty folder Empty. Work has the sessions 1, 2
/// and 3, of which 1 and 2 are a split; Lab has 4 and 5, of which 5 ended; Play has
/// 6, 7, 8 and 9, of which 7, 8 and 9 are a split; Deep has 10. The catalog keeps
/// Deep before every other item, so that the order of its workspaces is not the
/// list's: Deep, Work, Play, Lab there, and Work, Play, Deep, Lab in the list.
enum MachineCatalogSamples {
    static let work = workspace(1)
    static let lab = workspace(2)
    static let play = workspace(3)
    static let deep = workspace(4)

    static let infra = folder(1)
    static let dns = folder(2)
    static let empty = folder(3)

    static let pair = split(1)
    static let triple = split(2)

    static func workspace(_ number: Int) -> String {
        String(format: "0C1D2E3F-4A5B-4C6D-8E9F-%012d", number)
    }

    static func session(_ number: Int) -> String {
        String(format: "8F3A1C02-77E4-4B19-9A2B-%012d", number)
    }

    static func folder(_ number: Int) -> String {
        String(format: "7E0F1A2B-3C4D-4E5F-8A6B-%012d", number)
    }

    static func split(_ number: Int) -> String {
        String(format: "5C0D1E2F-3A4B-4C5D-8E6F-%012d", number)
    }

    static func entry(_ number: Int, in workspace: String, named name: String? = nil, ended: Bool = false) -> CatalogSession {
        CatalogSession(
            id: session(number),
            socket: CatalogSamples.socketFolder + "/" + session(number),
            workspace: workspace,
            name: name,
            state: ended ? .ended : .running,
            endReason: ended ? .exited : nil
        )
    }

    static func catalog() -> Catalog {
        Catalog(
            id: CatalogSamples.catalogID,
            revision: 7,
            workspaces: [
                CatalogWorkspace(id: work, number: 1, name: "Work"),
                CatalogWorkspace(id: play, number: 3, name: "Play", folder: infra),
                CatalogWorkspace(id: deep, number: 4, folder: dns),
                CatalogWorkspace(id: lab, number: 2, name: "Lab"),
            ],
            sessions: [
                entry(1, in: work, named: "build"), entry(2, in: work), entry(3, in: work),
                entry(4, in: lab), entry(5, in: lab, ended: true),
                entry(6, in: play), entry(7, in: play), entry(8, in: play), entry(9, in: play),
                entry(10, in: deep),
            ],
            splits: [
                CatalogSplit(id: pair, layout: .sample([session(1), session(2)])),
                CatalogSplit(id: triple, layout: .sample([session(7), session(8), session(9)])),
            ],
            folders: [
                CatalogFolder(id: infra, name: "Infra"),
                CatalogFolder(id: dns, name: "DNS", folder: infra),
                CatalogFolder(id: empty, name: "Empty"),
            ],
            order: [deep, work, infra, play, dns, lab, empty]
        )
    }

    /// What an app knows of a machine whose agent told this catalog and answered
    /// `subscribe`, with so many requests asked before.
    static func ready(_ catalog: Catalog = catalog(), asked: Int = 0) -> MachineCatalog {
        MachineCatalog(phase: .ready, mirror: catalog, asked: asked, seed: CatalogWindowSamples.seed, build: .tests)
    }

    /// The ids of a workspace's sessions as the catalog shows them, by their numbers.
    static func sessions(in workspace: String, of known: MachineCatalog) -> [String] {
        known.view?.sessions(in: workspace).map(\.id) ?? []
    }
}
