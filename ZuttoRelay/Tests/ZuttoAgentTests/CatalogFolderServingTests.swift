//
//  CatalogFolderServingTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// Folders on the agent's socket, served in the test's own process (`ServedCatalog`):
/// what one Zutto asks is told to another, kept in the file and across a restart of
/// the daemon, in a snapshot and in the answer to `list`; a folder closed is one
/// event, its workspaces in its place with none of their own; and ending everything
/// leaves the folders, empty.
@Suite(.serialized)
@MainActor
struct CatalogFolderServingTests {
    nonisolated private static let workspace = "0C1D2E3F-0000-4000-8000-000000000001"
    nonisolated private static let other = "0C1D2E3F-0000-4000-8000-000000000002"
    nonisolated private static let session = "8F3A1C02-0000-4000-8000-000000000001"
    nonisolated private static let folder = "7E0F1A2B-0000-4000-8000-000000000001"

    private static let infra = CatalogFolder(id: folder, name: "Infra")

    /// Two workspaces, the first with a session, and the folder with the first in
    /// it, asked by a peer: revision 5.
    private func aWorkspaceInAFolder(asking peer: CatalogPeer) async {
        _ = await peer.ask(.create(id: 101, CatalogWorkspace(id: Self.workspace, number: 1)))
        _ = await peer.ask(.create(id: 102, CatalogWorkspace(id: Self.other, number: 2)))
        _ = await peer.ask(.create(id: 103, session: Self.session, in: Self.workspace))
        _ = await peer.ask(.create(id: 104, folder: Self.infra))
        _ = await peer.ask(.move(id: 105, workspace: Self.workspace, into: Self.folder, to: 0))
    }

    @Test func aFolderOneZuttoAsksIsToldToAnotherAndKeptAcrossARestart() async throws {
        let daemon = try ServedCatalog()
        let asker = try await daemon.peer()
        let other = try await daemon.peer()

        _ = await other.ask(.subscribe(id: 1, since: 0))

        await aWorkspaceInAFolder(asking: asker)

        let added = CatalogEvent.folder(CatalogEvent.folderAddedWord, Self.infra, at: 2, revision: 4)
        let filed = CatalogWorkspace(id: Self.workspace, number: 1, folder: Self.folder)
        let moved = CatalogEvent.workspace(CatalogEvent.workspaceMovedWord, filed, at: 0, revision: 5)

        await waitUntil(timeout: .seconds(60)) { other.events.contains(moved) || other.hasEnded }

        #expect(other.events.contains(added))
        #expect(other.events.contains(moved))
        #expect(daemon.kept.folders == [Self.infra])
        #expect(daemon.kept.workspace(Self.workspace) == filed)
        #expect(await asker.ask(.list(id: 2))?.folders == [Self.infra])

        let late = try await daemon.peer()

        _ = await late.ask(.subscribe(id: 1, since: 0))

        #expect(late.events.first?.folders == [Self.infra])
        #expect(late.events.first?.workspaces?.contains(filed) == true)

        let kept = daemon.kept

        await daemon.end()

        let again = try ServedCatalog(in: daemon.folder)

        #expect(again.kept.folders == kept.folders)
        #expect(again.kept.workspaces == kept.workspaces)

        await again.end()
    }

    /// The folder's `folder_closed` is all that is told; the subscriber works out
    /// that its workspace is where the folder was, as the agent did.
    @Test func aFolderClosedIsOneEventAndItsWorkspacesFollow() async throws {
        let daemon = try ServedCatalog()
        let peer = try await daemon.peer()

        await aWorkspaceInAFolder(asking: peer)

        var followed = daemon.kept

        _ = await peer.ask(.subscribe(id: 2, since: followed.revision, catalog: followed.id))

        let told = peer.events.count

        // What a change tells reaches its asker before the reply.
        #expect(await peer.ask(.close(id: 3, folder: Self.folder))?.status == SessionExitStatus.done)

        let changes = peer.events.dropFirst(told).filter { $0.revision != nil }

        #expect(changes == [.folder(CatalogEvent.folderClosedWord, Self.infra, revision: 6)])

        for event in changes {
            _ = followed.follow(event)
        }

        #expect(daemon.kept.folders.isEmpty)
        #expect(daemon.kept.workspaces.map(\.id) == [Self.other, Self.workspace])
        #expect(daemon.kept.workspaces.allSatisfy { $0.folder == nil })
        #expect(followed == daemon.kept)
        #expect(try CatalogFile(place: daemon.place).read() == daemon.kept)

        await daemon.end()
    }

    /// Ending everything closes every workspace with its sessions; the folders the
    /// person named stay, empty.
    @Test func endingEverythingLeavesTheFoldersEmpty() async throws {
        let daemon = try ServedCatalog()
        let peer = try await daemon.peer()

        await aWorkspaceInAFolder(asking: peer)

        #expect(await peer.ask(.end(id: 2, all: true))?.status == SessionExitStatus.done)
        #expect(daemon.kept.workspaces.isEmpty)
        #expect(daemon.kept.sessions.isEmpty)
        #expect(daemon.kept.folders == [Self.infra])
        #expect(try CatalogFile(place: daemon.place).read().folders == [Self.infra])

        await daemon.end()
    }
}
