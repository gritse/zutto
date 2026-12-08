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

    static let otherWorkspaceID = "0C1D2E3F-4A5B-4C6D-8E9F-A0B1C2D3E4F6"
    static let testID = "8F3A1C02-77E4-4B19-9A2B-3C4D5E6F7082"
    static let shellID = "8F3A1C02-77E4-4B19-9A2B-3C4D5E6F7083"

    /// The samples' catalog with a second tab in "Work", "test", and a second
    /// workspace, "Play", with a tab "shell".
    static func twoWorkspaces() -> Catalog {
        var catalog = CatalogSamples.catalog(revision: 3)

        catalog.workspaces.append(CatalogWorkspace(id: otherWorkspaceID, number: 4, name: "Play"))
        catalog.sessions.append(session(testID, named: "test", in: CatalogSamples.workspaceID))
        catalog.sessions.append(session(shellID, named: "shell", in: otherWorkspaceID))

        return catalog
    }

    private static func session(_ id: String, named name: String, in workspace: String) -> CatalogSession {
        var session = CatalogSamples.session

        session.id = id
        session.name = name
        session.workspace = workspace
        session.socket = CatalogSamples.socketFolder + "/" + id
        session.claude = nil

        return session
    }

    /// A window whose layout was brought back, connected to this Mac's agent and
    /// waiting for its snapshot and the answer to its `subscribe` (1).
    static func connected() -> WorkspacesState {
        var state = WorkspacesState()

        state.layoutPhase = .loaded
        state.catalog.machines[.thisMac] = MachineCatalog(subscription: 1, asked: 1, seed: seed, build: .tests)

        return state
    }

    /// A window's state with one change asked, as request 2, and laid over the
    /// catalog: what a reducer test expects after the first change it asks for.
    static func asked(_ request: CatalogRequest, in state: inout WorkspacesState) {
        state.catalog.machines[.thisMac]?.asked = 2
        state.catalog.machines[.thisMac]?.pending = [2: request]
    }

    /// The requests among a reducer's effects that are sent to an agent.
    static func sent(_ effects: [WorkspacesEffect]) -> [CatalogRequest] {
        effects.compactMap { effect in
            if case .catalog(.send(_, let request)) = effect { request } else { nil }
        }
    }

    /// The window once a catalog was mirrored and `subscribe` answered.
    static func mirrored(_ catalog: Catalog = CatalogSamples.catalog(revision: 3)) -> WorkspacesState {
        var state = connected()

        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, .snapshot(catalog))))
        workspacesReduce(state: &state, action: .catalog(.replied(.thisMac, .done(id: 1, revision: catalog.revision))))

        return state
    }
}
