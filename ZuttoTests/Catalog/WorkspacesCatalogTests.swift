//
//  WorkspacesCatalogTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// What a catalog's events and the person's requests do to the window's workspaces.
struct WorkspacesCatalogTests {
    private static let session = CatalogWindowSamples.session

    private static func connected() -> WorkspacesState {
        CatalogWindowSamples.connected()
    }

    private static func mirrored() -> WorkspacesState {
        CatalogWindowSamples.mirrored()
    }

    @Test func aSnapshotBecomesThisMacsWorkspacesAndTheShownTabIsAttached() {
        var state = Self.connected()

        expect(.catalog(.told(.thisMac, .snapshot(CatalogSamples.catalog(revision: 3)))), on: &state, effects: [
            .tabs(.rejoinSession(tabID(1, 1), Self.session, on: .thisMac)),
            // The selection and the count of workspaces are the layout's.
            .layout(.scheduleSave),
        ]) {
            $0.catalog.machines[.thisMac]?.mirror = CatalogSamples.catalog(revision: 3)
            $0.createdCount = 1
            $0.selection = 1
            $0.workspaces = [
                Workspace(
                    id: 1,
                    number: 3,
                    name: "Work",
                    icon: WorkspaceIconChoice(symbol: "hammer"),
                    color: .blue,
                    machine: nil,
                    catalog: CatalogRef(workspace: CatalogSamples.workspaceID),
                    tabs: [WorkspaceTab(id: tabID(1, 1), name: "build", directory: "/Users/me/work", relay: TabRelay(session: Self.session, phase: .rejoining))],
                    selectedTab: tabID(1, 1),
                    createdTabCount: 1
                ),
            ]
        }
    }

    @Test func aWorkspaceClosedByAnotherZuttoGoesAndItsTabsLetGoOfTheirSessions() {
        var state = Self.mirrored()
        let closed = CatalogEvent.workspace(CatalogEvent.workspaceClosedWord, CatalogSamples.workspace, revision: 4)

        let effects = workspacesReduce(state: &state, action: .catalog(.told(.thisMac, closed)))

        // No first workspace is asked for: that is once, when the agent turned ready.
        #expect(effects.first == .tabs(.letGoOfSession(tabID(1, 1))))
        #expect(!effects.contains { if case .catalog(.send) = $0 { true } else { false } })
        #expect(state.workspaces.isEmpty)
        #expect(state.selection == nil)
    }

    /// A session another Zutto moved takes its tab along, under a new id there; the
    /// workspace it left selects a neighbour, and a tab that was never attached has
    /// no session to move.
    @Test func aMovedSessionTakesItsTabAlong() {
        let second = CatalogWorkspace(id: "0C1D2E3F-4A5B-4C6D-8E9F-A0B1C2D3E4F6", number: 4)
        var other = CatalogSamples.session

        other.id = "8F3A1C02-77E4-4B19-9A2B-3C4D5E6F7090"
        other.socket = CatalogSamples.socketFolder + "/" + other.id

        var catalog = CatalogSamples.catalog(revision: 3)

        catalog.items.append(.workspace(second))
        catalog.sessions.append(other)

        var state = CatalogWindowSamples.mirrored(catalog)

        var moved = other

        moved.workspace = second.id

        let effects = workspacesReduce(state: &state, action: .catalog(.told(.thisMac, .session(CatalogEvent.sessionMovedWord, moved, at: 0, revision: 4))))

        #expect(state.workspaces[0].tabs.map(\.name) == ["build"])
        #expect(state.workspaces[0].selectedTab == tabID(1, 1))
        #expect(state.workspaces[1].tabs.map(\.id) == [tabID(2, 1)])
        #expect(state.workspaces[1].tabs[0].relay?.session?.name == other.id)
        #expect(!effects.contains { if case .tabs(.moveSession) = $0 { true } else { false } })
    }

    /// A window with nothing in sight, on an empty catalog, asks for a first
    /// workspace once the agent answered, under ids made from the catalog's.
    @Test func anEmptyCatalogGetsOneFirstWorkspaceOnce() {
        var state = Self.connected()
        let empty = Catalog(id: CatalogSamples.catalogID, revision: 1)

        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, .snapshot(empty))))

        let effects = workspacesReduce(state: &state, action: .catalog(.replied(.thisMac, .done(id: 1, revision: 1))))
        let ids = MachineCatalog(mirror: empty).firstIDs

        #expect(effects.prefix(3) == [
            .catalog(.send(.thisMac, MachineCatalog.settings(of: state.config, colors: nil))),
            .catalog(.send(.thisMac, .create(id: 2, CatalogWorkspace(id: ids?.workspace ?? "", number: 1)))),
            .catalog(.send(.thisMac, .create(id: 3, session: ids?.session ?? "", in: ids?.workspace ?? ""))),
        ])
        #expect(state.workspaces.count == 1)

        // Refused: the note says so, and nothing is asked again.
        let refused = workspacesReduce(state: &state, action: .catalog(.replied(.thisMac, .notApplicable(id: 2, "no room"))))

        #expect(state.catalogNote == .refused("no room"))
        #expect(refused.filter { if case .catalog(.send(_, let request)) = $0 { request.ask == CatalogRequest.createWord } else { false } }.isEmpty)
    }

    /// This Mac is never left without a workspace: an empty catalog gets its first one
    /// also while a workspace of another machine is shown, which stays selected.
    @Test func anEmptyCatalogGetsAFirstWorkspaceBesideAnotherMachinesWorkspace() {
        var state = Self.connected()
        let empty = Catalog(id: CatalogSamples.catalogID, revision: 1)

        state.remotes.machines = [.sample(name: "Playground")]
        state.workspaces = [.sample(id: 5, tabs: [1], selected: 1, machine: "Playground")]
        state.selection = 5
        state.createdCount = 5

        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, .snapshot(empty))))

        let effects = workspacesReduce(state: &state, action: .catalog(.replied(.thisMac, .done(id: 1, revision: 1))))
        let ids = MachineCatalog(mirror: empty).firstIDs

        #expect(effects.contains(.catalog(.send(.thisMac, .create(id: 2, CatalogWorkspace(id: ids?.workspace ?? "", number: 1))))))
        #expect(state.workspaces.count == 2)
        #expect(state.workspaces.contains { $0.machine == nil && $0.catalog != nil })
        #expect(state.selection == 5)
    }

    /// The mirror changes nothing when the window already is what the catalog shows.
    @Test func mirroringAgainChangesNothing() {
        var state = Self.mirrored()
        let before = state

        #expect(state.mirrorCatalog(of: .thisMac) == [])
        #expect(state == before)
    }

    @Test func aNewTabInACatalogsWorkspaceIsAskedOfTheAgentAndShownAtOnce() {
        var state = Self.mirrored()
        let session = "11111111-2222-4333-8444-555555555554"
        let create = CatalogRequest.create(id: 2, session: session, in: CatalogSamples.workspaceID, directory: "/tmp")

        // The selected tab is kept in the layout, by the catalog's ids.
        expect(.tabs(.newTabDirectoryChecked("/tmp"), in: 1), on: &state, effects: [.catalog(.send(.thisMac, create)), .layout(.scheduleSave)]) {
            $0.catalog.machines[.thisMac]?.made = 1
            $0.catalog.machines[.thisMac]?.asked = 2
            $0.catalog.machines[.thisMac]?.pending = [2: create]
            $0.workspaces[0].createdTabCount = 2
            $0.workspaces[0].tabs.append(
                WorkspaceTab(id: tabID(1, 2), directory: "/tmp", relay: TabRelay(session: SessionID(build: .tests, uuid: UUID(uuidString: session) ?? UUID()), phase: .unattached))
            )
            $0.workspaces[0].selectedTab = tabID(1, 2)
        }
    }

    @Test func closingACatalogsTabLetsGoOfItsSessionAndAsksTheAgentToCloseIt() {
        var state = Self.mirrored()
        let close = CatalogRequest.close(id: 2, workspace: CatalogSamples.workspaceID, session: CatalogSamples.sessionID)

        expect(.tabs(.terminal(tabID(1, 1), .exited(code: 0, ranFor: .seconds(10))), in: 1), on: &state, effects: [
            .tabs(.letGoOfSession(tabID(1, 1))),
            .catalog(.send(.thisMac, close)),
            .layout(.scheduleSave),
        ]) {
            $0.catalog.machines[.thisMac]?.asked = 2
            $0.catalog.machines[.thisMac]?.pending = [2: close]
            $0.workspaces[0].tabs = []
            $0.workspaces[0].selectedTab = nil
        }
    }

    @Test func aCatalogsWorkspaceIsNotKeptInTheLayout() {
        let state = Self.mirrored()

        #expect(state.layout.workspaces.isEmpty)
    }
}
