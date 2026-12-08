//
//  CatalogLostRestartTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// The lost sessions started again by the agent at its start
/// (`CatalogKeeper+Restarting.swift`), served in the test's own process with holders
/// that start nothing (`FakeHolding`): one at a time, told once they listen, typed
/// the line that resumes Claude Code as the settings say and only in a folder that
/// is there, and stopped or waited for by a hand-over.
@Suite(.serialized)
@MainActor
struct CatalogLostRestartTests {
    /// Only the lost sessions, and those ended as asked, are started again, one at a
    /// time, a longer pause after the one typed the line that resumes it, and none
    /// for one ended as asked; each is told restarted only once its holder listens,
    /// and what is asked meanwhile is answered at once.
    @Test func lostSessionsAreStartedAgainOneAtATimeAndToldOnceTheyListen() async throws {
        let served = try await LostSessionsCatalog.served()
        let holding = try #require(served.holding)
        var pauses: [Duration] = []

        served.keeper.lostRestarts.pause = { pauses.append($0) }
        holding.holdsStarts = true
        served.keeper.restartLost(served.sessions)

        await waitUntil { holding.startsWaiting == 1 }

        #expect(served.daemon.kept.session(served.sessions[0])?.state == .ended)
        #expect(served.restarted().isEmpty)
        #expect(await served.peer.ask(.ping(id: 30))?.status == SessionExitStatus.done)

        let late = try await served.daemon.peer()

        #expect(await late.ask(.subscribe(id: 1, since: 0))?.status == SessionExitStatus.done)
        #expect(late.events.first?.sessions?.first { $0.id == served.sessions[0] }?.state == .ended)

        holding.releaseStarts()

        await waitUntil { served.keeper.isDoneRestarting && served.restarted().count == 4 }

        let again = [0, 1, 2, 4]

        #expect(served.started() == again.compactMap { served.socket($0) })
        #expect(served.shells().map(\.directory) == again.map { served.folders[$0] })
        #expect(served.shells().map(\.input) == [nil, "resume 11111111-2222-4333-8444-555566667777", nil, nil])
        #expect(served.restarted() == again.map { served.sessions[$0] })
        #expect(pauses == [LostRestarts.spacing, LostRestarts.resumeSpacing, LostRestarts.spacing])
        #expect(served.sessions.map { served.daemon.kept.session($0)?.endReason } == [nil, nil, nil, .exited, nil])

        late.close()
        await served.daemon.end()
    }

    /// A holder that does not start leaves its session ended, and the next one is
    /// started all the same.
    @Test func aSessionWhoseHolderDoesNotStartStaysEnded() async throws {
        let served = try await LostSessionsCatalog.served([.lost, .lost])
        let holding = try #require(served.holding)

        holding.outcome = .failed(SessionExitStatus.noSession, "no")
        served.keeper.restartLost(served.sessions)

        await waitUntil { served.keeper.isDoneRestarting }

        #expect(served.started().count == 2)
        #expect(served.restarted().isEmpty)
        #expect(served.daemon.kept.session(served.sessions[0])?.state == .ended)

        await served.daemon.end()
    }

    /// A session a Hangar closed while it waited is left as it is.
    @Test func aSessionChangedMeanwhileIsLeftAsItIs() async throws {
        let served = try await LostSessionsCatalog.served([.lost, .lost])
        let holding = try #require(served.holding)

        holding.holdsStarts = true
        served.keeper.restartLost(served.sessions)

        await waitUntil { holding.startsWaiting == 1 }

        _ = await served.peer.ask(.close(id: 40, session: served.sessions[1]))

        holding.releaseStarts()

        await waitUntil { served.keeper.isDoneRestarting }

        #expect(served.started().count == 1)
        #expect(served.restarted() == [served.sessions[0]])

        await served.daemon.end()
    }
}
