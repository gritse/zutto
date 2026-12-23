//
//  CatalogShellIntegrationTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The folder of the shell integration's scripts as the keeper hands it to the holder
/// of every shell it has started, beside the catalog, and none while the settings of
/// the Zutto on the machine say `none`. Holders that start nothing stand in.
@Suite(.serialized)
@MainActor
struct CatalogShellIntegrationTests {
    private static let workspace = "0C1D2E3F-0000-4000-8000-000000000001"

    /// A daemon with one workspace.
    private static func served() async throws -> (ServedCatalog, CatalogPeer) {
        let daemon = try ServedCatalog()
        let peer = try await daemon.peer()

        _ = await peer.ask(.create(id: 1, CatalogWorkspace(id: workspace, number: 1)))

        return (daemon, peer)
    }

    /// A new session's shell is handed the folder; told `none`, the next one is handed
    /// nothing, and told `detect` again, the folder.
    @Test func newSessionsAreHandedTheFolderUnlessToldNone() async throws {
        let (daemon, peer) = try await Self.served()
        let holding = try #require(daemon.fakeHolding)
        let folder = daemon.place.folder + "/shell-integration"

        #expect(await peer.ask(.create(id: 2, session: UUID().uuidString, in: Self.workspace))?.status == SessionExitStatus.done)

        #expect(holding.shells.map(\.integration) == [folder])

        #expect(await peer.ask(.settings(id: 3, CatalogSettings(shellIntegration: "none")))?.status == SessionExitStatus.done)
        #expect(await peer.ask(.create(id: 4, session: UUID().uuidString, in: Self.workspace))?.status == SessionExitStatus.done)

        #expect(holding.shells.map(\.integration) == [folder, nil])

        #expect(await peer.ask(.settings(id: 5, CatalogSettings(shellIntegration: "detect")))?.status == SessionExitStatus.done)
        #expect(await peer.ask(.create(id: 6, session: UUID().uuidString, in: Self.workspace))?.status == SessionExitStatus.done)

        #expect(holding.shells.map(\.integration) == [folder, nil, folder])

        await daemon.end()
    }

    /// A session that ended and is started again when a Zutto asks gets the folder
    /// with its new shell.
    @Test func sessionStartedAgainOnRequestIsHandedTheFolder() async throws {
        let served = try await LostSessionsCatalog.served([.exited, .exited])
        let folder = served.daemon.place.folder + "/shell-integration"

        #expect(await served.peer.ask(.restart(id: 41, session: served.sessions[0]))?.status == SessionExitStatus.done)

        #expect(served.shells().map(\.integration) == [folder])

        await served.daemon.end()
    }

    /// The lost sessions an agent starts again by itself get it too, by what a Zutto
    /// told it last: nothing, with which the setting is on, or `none`, told here as a
    /// Zutto tells it, on the agent's socket.
    @Test(arguments: [nil, "none"] as [String?])
    func lostSessionsStartedAgainAreHandedTheFolderAsTheSettingsSay(told: String?) async throws {
        let served = try await LostSessionsCatalog.served([.lost, .lost])
        let folder = served.daemon.place.folder + "/shell-integration"

        if let told {
            #expect(await served.peer.ask(.settings(id: 40, CatalogSettings(shellIntegration: told)))?.status == SessionExitStatus.done)
        }

        served.keeper.restartLost(served.sessions)

        await waitUntil { served.keeper.isDoneRestarting && served.restarted().count == 2 }

        #expect(served.shells().map(\.integration) == (told == nil ? [folder, folder] : [nil, nil]))

        await served.daemon.end()
    }
}
