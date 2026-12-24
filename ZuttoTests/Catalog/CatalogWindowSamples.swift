//
//  CatalogWindowSamples.swift
//  ZuttoTests
//

import Foundation
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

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

        catalog.items.append(.workspace(CatalogWorkspace(id: otherWorkspaceID, number: 4, name: "Play")))
        catalog.sessions.append(session(testID, named: "test", in: CatalogSamples.workspaceID))
        catalog.sessions.append(session(shellID, named: "shell", in: otherWorkspaceID))

        return catalog
    }

    static let infraID = CatalogSamples.folderID
    static let emptyFolderID = "7E0F1A2B-3C4D-4E5F-8A6B-000000000002"
    static let labID = "0C1D2E3F-4A5B-4C6D-8E9F-A0B1C2D3E4F7"
    static let buildID = "0C1D2E3F-4A5B-4C6D-8E9F-A0B1C2D3E4F8"

    /// `twoWorkspaces()` with folders (0.1.6): "Infra", with "Play" and "Build", and the
    /// empty "Empty", and a loose "Lab" beside "Work". Among all items the catalog
    /// has Play, Work, Build, Lab, Infra, Empty, so that the top level is Work, Lab,
    /// Infra, Empty, and the sidebar's order, Work, Lab, Play, Build, is the window's ids
    /// 1 to 4. Build and Lab have a tab each.
    static func withFolders() -> Catalog {
        var catalog = twoWorkspaces()

        catalog.items = [
            .workspace(CatalogWorkspace(id: otherWorkspaceID, number: 4, name: "Play", folder: infraID)),
            .workspace(CatalogSamples.workspace),
            .workspace(CatalogWorkspace(id: buildID, number: 5, name: "Build", folder: infraID)),
            .workspace(CatalogWorkspace(id: labID, number: 6, name: "Lab")),
            .folder(CatalogFolder(id: infraID, name: "Infra")),
            .folder(CatalogFolder(id: emptyFolderID, name: "Empty")),
        ]
        catalog.sessions.append(session(sessionID(91), named: "make", in: buildID))
        catalog.sessions.append(session(sessionID(92), named: "notes", in: labID))

        return catalog
    }

    /// This Mac's folders of `withFolders()`, by the window's ids.
    static let infra = WorkspaceFolder.ID(machine: .thisMac, folder: infraID)
    static let emptyFolder = WorkspaceFolder.ID(machine: .thisMac, folder: emptyFolderID)

    /// A window that shows `withFolders()` on this Mac, Work (1) selected through the
    /// reducer, so that its tab is attached already: Work (1), Lab (2), and Infra with
    /// Play (3) and Build (4), and the empty folder Empty.
    static func foldersWindow() -> WorkspacesState {
        var state = mirrored(withFolders())

        workspacesReduce(state: &state, action: .selectWorkspace(1))

        return state
    }

    /// `foldersWindow()` with a Mac in the list, "Work", whose catalog is the same
    /// `withFolders()`, as a clone of one disk has, mirrored and subscribed: its
    /// workspaces are 5 (Work), 6 (Lab), 7 (Play) and 8 (Build).
    static func foldersOnBoth() -> WorkspacesState {
        var state = foldersWindow()
        let mac = ListedMachineSamples.mac

        state.remotes.machines = [ListedMachineSamples.work]
        state.catalog.machines[mac] = MachineCatalog(subscription: 1, asked: 1, seed: ListedMachineSamples.seed, build: .tests)

        workspacesReduce(state: &state, action: .catalog(.told(mac, .snapshot(withFolders()))))
        workspacesReduce(state: &state, action: .catalog(.replied(mac, .done(id: 1, revision: 3))))

        return state
    }

    /// The requests among a reducer's effects that are sent to one machine's agent.
    static func sent(_ effects: [WorkspacesEffect], to machine: CatalogMachine) -> [CatalogRequest] {
        effects.compactMap { effect in
            if case .catalog(.send(machine, let request)) = effect { request } else { nil }
        }
    }

    /// The id of the `number`th session of `sessions(_:splits:)`.
    static func sessionID(_ number: Int) -> String {
        String(format: "8F3A1C02-77E4-4B19-9A2B-%012d", number)
    }

    /// The samples' catalog with only "Work", of so many sessions, 1 first, in these
    /// splits, each named by its sessions' numbers in the layout of
    /// `CatalogSplitNode.sample` and given an id of its own.
    static func sessions(_ count: Int, splits: [[Int]] = []) -> Catalog {
        var catalog = CatalogSamples.catalog(revision: 3)

        catalog.sessions = (1...count).map { session(sessionID($0), named: "s\($0)", in: CatalogSamples.workspaceID) }
        catalog.splits = splits.enumerated().map { index, numbers in
            CatalogSplit(id: String(format: "5C0D1E2F-3A4B-4C5D-8E6F-%012d", index + 1), layout: .sample(numbers.map(sessionID)))
        }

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
