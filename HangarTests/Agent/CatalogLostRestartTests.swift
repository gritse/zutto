//
//  CatalogLostRestartTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// The sessions lost while no agent ran, started again by the agent at its start
/// (`CatalogKeeper+Restarting.swift`), served in the test's own process with holders
/// that start nothing (`FakeHolding`), and the settings of the Hangar on the Mac
/// that say whether a new shell brings Claude Code back (`CatalogKeeper+Settings`).
@Suite(.serialized)
@MainActor
struct CatalogLostRestartTests {
    private static let workspace = "0C1D2E3F-0000-4000-8000-000000000001"

    /// A catalog with four sessions, ended as these reasons say, the second with a
    /// Claude Code session, and a peer that subscribed.
    @MainActor
    private struct Served {
        let daemon: ServedCatalog
        let peer: CatalogPeer
        let sessions: [String]
        let tracking: ResumingTracking

        var keeper: CatalogKeeper {
            daemon.catalog.keeper
        }

        var holding: FakeHolding? {
            daemon.fakeHolding
        }

        func socket(_ index: Int) -> String? {
            daemon.kept.session(sessions[index])?.socket
        }

        /// The sockets started since the setup, and their shells.
        func started() -> [String] {
            Array(holding?.started.dropFirst(sessions.count) ?? [])
        }

        func shells() -> [HolderShell] {
            Array(holding?.shells.dropFirst(sessions.count) ?? [])
        }

        func restarted() -> [String] {
            peer.events.filter { $0.event == CatalogEvent.sessionRestartedWord }.compactMap(\.session?.id)
        }
    }

    private func served(_ reasons: [CatalogEndReason] = [.lost, .lost, .exited, .asked], in folder: TemporaryFolder? = nil) async throws -> Served {
        let daemon = try ServedCatalog(in: folder)
        let peer = try await daemon.peer()
        let sessions = reasons.map { _ in UUID().uuidString }

        _ = await peer.ask(.create(id: 1, CatalogWorkspace(id: Self.workspace, number: 1)))

        for (index, session) in sessions.enumerated() {
            _ = await peer.ask(.create(id: 2 + index, session: session, in: Self.workspace, directory: "/tmp/\(index)"))
        }

        var changed = daemon.kept
        var events: [CatalogEvent] = []

        for (session, reason) in zip(sessions, reasons) {
            events += [changed.end(session: session, because: reason)].compactMap { $0 }
        }

        if let event = changed.set(trackedIn: Self.withClaude(changed.session(sessions[1]))) {
            events.append(event)
        }

        _ = daemon.catalog.keeper.commit(changed, events: events)

        let tracking = ResumingTracking()

        daemon.catalog.keeper.reports.tracking = tracking
        _ = await peer.ask(.subscribe(id: 20, since: 0))

        return Served(daemon: daemon, peer: peer, sessions: sessions, tracking: tracking)
    }

    private static func withClaude(_ session: CatalogSession?) -> CatalogSession {
        var session = session ?? CatalogSamples.session

        session.claude = CatalogClaude(id: "11111111-2222-4333-8444-555566667777")

        return session
    }

    /// Only the lost sessions are started again, one at a time with a pause between
    /// two, each in its directory, the one with a Claude Code session typed the line
    /// that resumes it; each is told restarted only once its holder listens, and what
    /// is asked meanwhile is answered at once.
    @Test func lostSessionsAreStartedAgainOneAtATimeAndToldOnceTheyListen() async throws {
        let served = try await served()
        let holding = try #require(served.holding)
        var pauses: [Duration] = []

        served.keeper.pause = { pauses.append($0) }
        holding.holdsStarts = true
        served.keeper.restartLost(served.sessions)

        await waitUntil { holding.startsWaiting == 1 }

        // Not running before its holder listens, and nothing waits for it.
        #expect(served.daemon.kept.session(served.sessions[0])?.state == .ended)
        #expect(served.restarted().isEmpty)
        #expect(await served.peer.ask(.ping(id: 30))?.status == SessionExitStatus.done)

        let late = try await served.daemon.peer()
        let snapshot = await late.ask(.subscribe(id: 1, since: 0))

        #expect(snapshot?.status == SessionExitStatus.done)
        #expect(late.events.first?.sessions?.first { $0.id == served.sessions[0] }?.state == .ended)

        holding.releaseStarts()

        await waitUntil { served.keeper.isDoneRestarting }
        await waitUntil { served.restarted().count == 2 }

        #expect(served.started() == [served.socket(0), served.socket(1)].compactMap { $0 })
        #expect(served.shells().map(\.directory) == ["/tmp/0", "/tmp/1"])
        #expect(served.shells().map(\.input) == [nil, "resume 11111111-2222-4333-8444-555566667777"])
        #expect(served.restarted() == [served.sessions[0], served.sessions[1]])
        #expect(pauses == [CatalogKeeper.restartSpacing])
        #expect(served.sessions.map { served.daemon.kept.session($0)?.state } == [.running, .running, .ended, .ended])
        #expect(served.daemon.kept.session(served.sessions[2])?.endReason == .exited)
        #expect(served.daemon.kept.session(served.sessions[3])?.endReason == .asked)

        late.close()
        await served.daemon.end()
    }

    /// A holder that does not start leaves its session ended, and the next one is
    /// started all the same.
    @Test func aSessionWhoseHolderDoesNotStartStaysEnded() async throws {
        let served = try await served([.lost, .lost])
        let holding = try #require(served.holding)

        served.keeper.pause = { _ in }
        holding.outcome = .failed(SessionExitStatus.noSession, "no")
        served.keeper.restartLost(served.sessions)

        await waitUntil { served.keeper.isDoneRestarting }

        #expect(served.started().count == 2)
        #expect(served.restarted().isEmpty)
        #expect(served.daemon.kept.session(served.sessions[0])?.state == .ended)

        await served.daemon.end()
    }

    /// A session a Hangar started again, or closed, while it waited is left as it is.
    @Test func aSessionChangedMeanwhileIsLeftAsItIs() async throws {
        let served = try await served([.lost, .lost])
        let holding = try #require(served.holding)

        served.keeper.pause = { _ in }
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

    /// With the setting off, a lost session's new shell is typed nothing, and so is
    /// that of a session a Hangar restarts without saying `resume`.
    @Test func theSettingOffStartsPlainShells() async throws {
        let served = try await served([.lost, .lost, .lost])

        served.keeper.pause = { _ in }

        #expect(await served.peer.ask(.settings(id: 50, CatalogSettings(resumeClaude: false)))?.status == SessionExitStatus.done)

        served.keeper.restartLost([served.sessions[1]])

        await waitUntil { served.keeper.isDoneRestarting }

        #expect(await served.peer.ask(.restart(id: 51, session: served.sessions[2]))?.status == SessionExitStatus.done)
        #expect(served.shells().map(\.input) == [nil, nil])
        #expect(!served.tracking.asked)

        await served.daemon.end()
    }

    /// The settings are kept beside the catalog and read by the next agent; a
    /// setting left out is kept, and one never told is on.
    @Test func theSettingsAreKeptForTheNextAgent() async throws {
        let folder = try TemporaryFolder()
        let first = try ServedCatalog(in: folder)
        let peer = try await first.peer()

        #expect(first.catalog.keeper.settings.resumesClaude)
        #expect(await peer.ask(.settings(id: 1, CatalogSettings(resumeClaude: false)))?.status == SessionExitStatus.done)
        #expect(await peer.ask(.settings(id: 2, CatalogSettings()))?.status == SessionExitStatus.done)

        await first.end()

        let next = try ServedCatalog(in: folder)

        #expect(next.catalog.keeper.settings == CatalogSettings(resumeClaude: false))
        #expect(FileManager.default.contents(atPath: next.place.settings).map { String(decoding: $0, as: UTF8.self) } == #"{"resume_claude":false}"#)

        await next.end()
    }

    /// What tells the line that resumes a session with a Claude Code session.
    @MainActor
    final class ResumingTracking: SessionProgramTracking {
        var delay = Duration.milliseconds(10)
        var asked = false

        func asks(after records: [CatalogProgramStatus], isNew: Bool, in session: CatalogSession) -> Bool {
            false
        }

        func find(looking look: @escaping @MainActor () -> TrackedSession?) async -> CatalogSession? {
            nil
        }

        func resumeLine(for session: CatalogSession) async -> String? {
            asked = true

            return session.claude.map { "resume " + $0.id }
        }
    }
}
