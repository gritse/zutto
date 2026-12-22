//
//  PerBuildStartTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The per-build socket's `start`, which no app of this version asks (0.6): the
/// word keeps its meaning, a session that could not be started, and the agent
/// answers it with that refusal and starts nothing, whether it keeps the catalog
/// or not. The sessions an older agent's `start` made, which no workspace has, are
/// taken out of the catalog when it is opened.
@Suite(.serialized)
@MainActor
struct PerBuildStartTests {
    static let refusal = DaemonAskError.refused(status: DaemonReply.startRefusedStatus, message: DaemonReply.startRefusedMessage)

    @Test func startIsRefusedWithItsStatusAndStartsNothing() async throws {
        let folder = try TemporaryFolder.short()
        let catalog = try TemporaryFolder()

        try await SessionSandbox.run { sandbox in
            let daemon = try await sandbox.startDaemon(catalog: catalog.url.path, socket: folder.url.path + "/d")
            let peer = try await CatalogSessions.subscriber(of: daemon)
            let socket = folder.url.path + "/" + UUID().uuidString

            sandbox.sockets.append(socket)

            await #expect(throws: Self.refusal) {
                try await daemon.connection.start(socket: socket)
            }

            #expect(DaemonReply.startRefusedStatus == SessionExitStatus.noSession)
            #expect(await peer.ask(.list(id: 2))?.sessions == [])
            #expect(CatalogSessions.holders(in: folder).isEmpty)
        }
    }

    @Test func daemonWithoutACatalogRefusesStartToo() async throws {
        try await SessionSandbox.run { sandbox in
            let daemon = try await sandbox.startDaemon()

            await #expect(throws: Self.refusal) {
                try await daemon.connection.start(socket: sandbox.newSocket())
            }

            #expect(try await daemon.connection.hello().pid == daemon.pid)
        }
    }

    @Test func sessionsNoWorkspaceHasAreTakenOutOfTheCatalogWhenItIsOpened() throws {
        let folder = try TemporaryFolder()
        let file = CatalogFile(place: CatalogPlace(folder: folder.url.path))
        let workspace = CatalogWorkspace(id: "0C1D2E3F-0000-4000-8000-000000000003", number: 1)
        let filed = CatalogSession(id: UUID().uuidString, socket: "/t/zutto/filed", workspace: workspace.id)
        let catalog = Catalog(
            id: UUID().uuidString,
            workspaces: [workspace],
            sessions: [CatalogSession(id: UUID().uuidString, socket: "/t/zutto/unfiled", workspace: nil), filed]
        )

        try file.write(catalog)

        let keeper = try CatalogKeeper(file: file, socketFolder: "/t/zutto", holding: FakeHolding(), log: .none)

        #expect(keeper.catalog.sessions == [filed])
        #expect(keeper.catalog.revision == catalog.revision + 1)
        #expect(try file.read().sessions == [filed])
    }
}
