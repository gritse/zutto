//
//  LostSessionsCatalog.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// A catalog served in the test's own process with sessions ended for given reasons,
/// for the tests of the lost sessions the agent starts again
/// (`CatalogKeeper+Restarting.swift`).
@MainActor
enum LostSessionsCatalog {
    static let workspace = "0C1D2E3F-0000-4000-8000-000000000001"

    /// A catalog with sessions ended as these reasons say, each in a folder of its
    /// own, the second with a Claude Code session, and a peer that subscribed.
    @MainActor
    struct Served {
        let daemon: ServedCatalog
        let peer: CatalogPeer
        let sessions: [String]
        let tracking: ResumingTracking
        let folders: [String]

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

    static func served(_ reasons: [CatalogEndReason] = [.lost, .lost, .lost, .exited, .asked], missingFolder: Int? = nil) async throws -> Served {
        let daemon = try ServedCatalog()
        let peer = try await daemon.peer()
        let sessions = reasons.map { _ in UUID().uuidString }
        let folders = sessions.indices.map { daemon.folder.url.path + "/\($0)" }

        _ = await peer.ask(.create(id: 1, CatalogWorkspace(id: workspace, number: 1)))

        for (index, session) in sessions.enumerated() {
            if index != missingFolder {
                try FileManager.default.createDirectory(atPath: folders[index], withIntermediateDirectories: true)
            }

            _ = await peer.ask(.create(id: 2 + index, session: session, in: workspace, directory: folders[index]))
        }

        var changed = daemon.kept
        var events = zip(sessions, reasons).compactMap { changed.end(session: $0, because: $1) }

        if let event = changed.set(trackedIn: Self.withClaude(changed.session(sessions[1]))) {
            events.append(event)
        }

        _ = daemon.catalog.keeper.commit(changed, events: events)

        let tracking = ResumingTracking()

        daemon.catalog.keeper.reports.tracking = tracking
        daemon.catalog.keeper.lostRestarts.pause = { _ in }
        _ = await peer.ask(.subscribe(id: 20, since: 0))

        return Served(daemon: daemon, peer: peer, sessions: sessions, tracking: tracking, folders: folders)
    }

    private static func withClaude(_ session: CatalogSession?) -> CatalogSession {
        var session = session ?? CatalogSamples.session

        session.claude = CatalogClaude(id: "11111111-2222-4333-8444-555566667777")

        return session
    }

    /// What tells the line that resumes a session with a Claude Code session.
    @MainActor
    final class ResumingTracking: SessionProgramTracking {
        var delay = Duration.milliseconds(10)
        var asked = false

        /// What happens while the line is looked for, before it is told.
        var whileResuming: (@MainActor (CatalogSession) async -> Void)?

        func asks(after records: [CatalogProgramStatus], isNew: Bool, in session: CatalogSession) -> Bool {
            false
        }

        func find(looking look: @escaping @MainActor () -> TrackedSession?) async -> CatalogSession? {
            nil
        }

        func resumeLine(for session: CatalogSession) async -> String? {
            asked = true

            await whileResuming?(session)

            return session.claude.map { "resume " + $0.id }
        }

        func running() async -> Result<[CatalogClaudeSession], ProgramListingFailure> {
            .success([])
        }
    }
}
