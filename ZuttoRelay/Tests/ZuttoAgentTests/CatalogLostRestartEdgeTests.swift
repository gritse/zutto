//
//  CatalogLostRestartEdgeTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The lost sessions the agent starts again (`CatalogKeeper+Restarting.swift`) in a
/// folder that is gone, with the resume setting off, and while the catalog is handed
/// over, served in the test's own process with holders that start nothing.
@Suite(.serialized)
@MainActor
struct CatalogLostRestartEdgeTests {
    /// A session whose folder is gone starts in the home folder, typed nothing, and
    /// keeps the folder it had until what runs in it says otherwise.
    @Test func aSessionWhoseFolderIsGoneStartsAtHomeTypedNothing() async throws {
        let served = try await LostSessionsCatalog.served([.lost, .lost], missingFolder: 1)

        served.keeper.restartLost([served.sessions[1]])

        await waitUntil { served.keeper.isDoneRestarting && served.restarted().count == 1 }

        #expect(served.shells().map(\.directory) == [nil])
        #expect(served.shells().map(\.input) == [nil])
        #expect(!served.tracking.asked)
        #expect(served.daemon.kept.session(served.sessions[1])?.directory == served.folders[1])
        #expect(served.restarted() == [served.sessions[1]])

        await served.daemon.end()
    }

    /// A start under way is counted as an answer under way, which a hand-over waits
    /// for; the daemon that ends meanwhile starts no other and tells nothing.
    @Test func aHandOverWaitsForTheStartUnderWayAndEndsTheQueue() async throws {
        let served = try await LostSessionsCatalog.served([.lost, .lost])
        let holding = try #require(served.holding)
        var answered = false

        holding.holdsStarts = true
        served.keeper.restartLost(served.sessions)

        await waitUntil { holding.startsWaiting == 1 }

        let waiting = Task {
            await served.keeper.answersEnded()
            answered = true
        }

        #expect(served.keeper.answering.count == 1)
        #expect(!answered)

        await served.daemon.end()

        holding.releaseStarts()
        await waiting.value

        #expect(answered)
        #expect(served.keeper.isDoneRestarting)
        #expect(served.started().count == 1)
        #expect(served.restarted().isEmpty)
    }

    /// With the setting off, a lost session's new shell is typed nothing, and so is
    /// that of a session a Zutto restarts without saying `resume`.
    @Test func theSettingOffStartsPlainShells() async throws {
        let served = try await LostSessionsCatalog.served([.lost, .lost, .lost])

        #expect(await served.peer.ask(.settings(id: 50, CatalogSettings(resumeClaude: false)))?.status == SessionExitStatus.done)

        served.keeper.restartLost([served.sessions[1]])

        await waitUntil { served.keeper.isDoneRestarting }

        #expect(await served.peer.ask(.restart(id: 51, session: served.sessions[2]))?.status == SessionExitStatus.done)
        #expect(served.shells().map(\.input) == [nil, nil])
        #expect(!served.tracking.asked)

        await served.daemon.end()
    }
}
