//
//  WorkspacesCatalogLogInTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// "Log In…" on a machine's header while this Mac's tabs are its catalog's: an
/// ordinary workspace of the catalog, whose tab has the machine's login line entered
/// once its holder listens and the tab is attached.
struct WorkspacesCatalogLogInTests {
    private static let playground = RemoteMachine.sample(name: "Playground")

    private static func window() -> WorkspacesState {
        var state = CatalogWindowSamples.mirrored()

        state.remotes.machines = [Self.playground]

        return state
    }

    @Test func logInAsksForACatalogWorkspaceAndEntersTheLineOnceItsTabIsAttached() throws {
        var state = Self.window()
        let asked = workspacesReduce(state: &state, action: .machine(.machine("Playground"), .logIn))
        let requests = CatalogWindowSamples.sent(asked)
        let session = try #require(requests.last?.session)
        let added = try #require(state.workspaces.first { $0.tabs.contains { $0.relay?.session?.name == session } })

        #expect(requests.map(\.ask) == [CatalogRequest.createWord, CatalogRequest.createWord])
        #expect(added.catalog != nil)
        #expect(added.machine == nil)
        #expect(state.selection == added.id)
        #expect(state.catalog.machines[.thisMac]?.logIns == [session: Self.playground])
        // Not before its holder listens.
        #expect(!asked.contains { if case .remotes = $0 { true } else { false } })

        // The agent's events come before its answers: as a snapshot here.
        var shown = try #require(state.catalog.machines[.thisMac]?.view)

        shown.revision = 5
        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, .snapshot(shown))))
        workspacesReduce(state: &state, action: .catalog(.replied(.thisMac, .done(id: requests[0].id, revision: 4))))

        let tab = try #require(state.workspaces[id: added.id]?.tabs.first?.id)
        let attached = workspacesReduce(state: &state, action: .catalog(.replied(.thisMac, .done(id: requests[1].id, revision: 5))))

        #expect(attached.contains(.tabs(.rejoinSession(tab, SessionID(build: .tests, uuid: UUID(uuidString: session) ?? UUID()), on: .thisMac))))
        #expect(attached.contains(.remotes(.logIn(Self.playground, inTab: tab))))
        #expect(state.catalog.machines[.thisMac]?.logIns.isEmpty == true)
        #expect(state.layout.workspaces.isEmpty)
    }

    @Test func aTabWhoseHolderWasRefusedHasNothingEntered() throws {
        var state = Self.window()
        let requests = CatalogWindowSamples.sent(workspacesReduce(state: &state, action: .machine(.machine("Playground"), .logIn)))
        let refused = workspacesReduce(state: &state, action: .catalog(.replied(.thisMac, .notApplicable(id: requests[1].id, "no room"))))

        #expect(!refused.contains { if case .remotes = $0 { true } else { false } })
        #expect(state.catalog.machines[.thisMac]?.logIns.isEmpty == true)
    }
}
