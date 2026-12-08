//
//  CatalogWindowSamples.swift
//  HangarTests
//

import Foundation
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// Windows connected to this Mac's agent, which keeps the samples' catalog, for the
/// tests of what the catalog does to the window's workspaces.
enum CatalogWindowSamples {
    static let seed = UUID(uuidString: "11111111-2222-4333-8444-555555555555") ?? UUID()
    static let session = SessionID(build: .tests, uuid: UUID(uuidString: CatalogSamples.sessionID) ?? UUID())

    /// A window whose layout was brought back, connected to this Mac's agent and
    /// waiting for its snapshot and the answer to its `subscribe` (1).
    static func connected() -> WorkspacesState {
        var state = WorkspacesState()

        state.layoutPhase = .loaded
        state.catalog.machines[.thisMac] = MachineCatalog(subscription: 1, asked: 1, seed: seed, build: .tests)

        return state
    }

    /// The window once a catalog was mirrored and `subscribe` answered.
    static func mirrored(_ catalog: Catalog = CatalogSamples.catalog(revision: 3)) -> WorkspacesState {
        var state = connected()

        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, .snapshot(catalog))))
        workspacesReduce(state: &state, action: .catalog(.replied(.thisMac, .done(id: 1, revision: catalog.revision))))

        return state
    }
}
