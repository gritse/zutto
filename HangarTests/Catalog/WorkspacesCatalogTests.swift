//
//  WorkspacesCatalogTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// What a catalog's events and the person's requests do to the window's workspaces.
struct WorkspacesCatalogTests {
    private static let seed = UUID(uuidString: "11111111-2222-4333-8444-555555555555") ?? UUID()
    private static let session = SessionID(build: .tests, uuid: UUID(uuidString: CatalogSamples.sessionID) ?? UUID())

    /// A window whose layout was brought back, connected to this Mac's agent and
    /// waiting for its snapshot.
    private static func connected() -> WorkspacesState {
        var state = WorkspacesState()

        state.layoutPhase = .loaded
        state.catalog.machines[.thisMac] = MachineCatalog(asked: 1, seed: seed, build: .tests)

        return state
    }

    /// The window once the samples' catalog was mirrored: workspace 1, "Work", with
    /// its tab "build" attaching.
    private static func mirrored() -> WorkspacesState {
        var state = connected()

        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, .snapshot(CatalogSamples.catalog(revision: 3)))))

        return state
    }

    @Test func aSnapshotBecomesThisMacsWorkspacesAndTheShownTabIsAttached() {
        var state = Self.connected()

        expect(.catalog(.told(.thisMac, .snapshot(CatalogSamples.catalog(revision: 3)))), on: &state, effects: [
            .tabs(.attachSession(tabID(1, 1), Self.session, directory: "/Users/me/work", on: .thisMac)),
            // The selection and the count of workspaces are the layout's.
            .layout(.scheduleSave),
        ]) {
            $0.catalog.machines[.thisMac]?.mirror = CatalogSamples.catalog(revision: 3)
            $0.catalog.machines[.thisMac]?.phase = .ready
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

    @Test func aWorkspaceClosedByAnotherHangarGoesAndItsTabsLetGoOfTheirSessions() {
        var state = Self.mirrored()
        let closed = CatalogEvent.workspace(CatalogEvent.workspaceClosedWord, CatalogSamples.workspace, revision: 4)

        // The window has no workspace in sight then, and asks for one.
        let workspace = "11111111-2222-4333-8444-555555555554"
        let session = "11111111-2222-4333-8444-555555555557"

        let effects = workspacesReduce(state: &state, action: .catalog(.told(.thisMac, closed)))

        #expect(effects.prefix(3) == [
            .tabs(.letGoOfSession(tabID(1, 1))),
            .catalog(.send(.thisMac, .create(id: 2, CatalogWorkspace(id: workspace, number: 1)))),
            .catalog(.send(.thisMac, .create(id: 3, session: session, in: workspace))),
        ])
        #expect(state.workspaces.map(\.catalog) == [CatalogRef(workspace: workspace)])
        #expect(state.selection == 2)
    }

    @Test func aNewTabInACatalogsWorkspaceIsAskedOfTheAgentAndShownAtOnce() {
        var state = Self.mirrored()
        let session = "11111111-2222-4333-8444-555555555554"
        let create = CatalogRequest.create(id: 2, session: session, in: CatalogSamples.workspaceID, directory: "/tmp")

        expect(.tabs(.newTabDirectoryChecked("/tmp"), in: 1), on: &state, effects: [.catalog(.send(.thisMac, create))]) {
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

    @Test func aCatalogsWorkspaceIsNotRenamedInTheWindow() {
        var state = Self.mirrored()

        expect(.workspace(1, .rename("Elsewhere")), on: &state)
    }
}
