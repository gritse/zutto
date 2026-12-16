//
//  CatalogSessionEndTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// How a session's end is decided from what its holder's watch heard, with real
/// holders served in the test's own process (`HolderReconcilingTests.holders`): a
/// shell that ended by itself after a while closes its session, one that ended too
/// soon leaves it ended as `exited`, and an end the current watch did not hear leaves
/// it `lost`. And a watch that was lost is dialled again at the next look.
@Suite(.serialized)
@MainActor
struct CatalogSessionEndTests {
    private static let workspace = "0C1D2E3F-0000-4000-8000-000000000001"

    private struct Served {
        let daemon: ServedCatalog
        let holders: Holders
        let session: String
        let socket: String
        let holder: HolderProcess
    }

    private static func served(in folder: TemporaryFolder, _ sandbox: SessionSandbox) async throws -> Served {
        let daemon = try ServedCatalog(in: folder, holders: HolderReconcilingTests.holders)
        let peer = try await daemon.peer()
        let session = UUID().uuidString
        let socket = folder.url.path + "/" + session

        sandbox.sockets.append(socket)

        _ = await peer.ask(.create(id: 1, CatalogWorkspace(id: workspace, number: 1)))
        _ = await peer.ask(.create(id: 2, session: session, in: workspace))

        let holders = try #require(daemon.holders)

        await waitUntil { holders.statusWatches[socket] != nil && holders.awaitingFirstReport.isEmpty }

        let holder = try #require(holders.holder(at: socket))

        sandbox.note(session: holder.pid)

        return Served(daemon: daemon, holders: holders, session: session, socket: socket, holder: holder)
    }

    /// The exit is heard, the holder is killed: whichever the agent learns first, the
    /// session is closed once the watch said all it heard.
    @Test func shellThatEndedByItselfAfterAWhileClosesItsSession() async throws {
        let folder = try TemporaryFolder.short()

        try await SessionSandbox.run { sandbox in
            let served = try await Self.served(in: folder, sandbox)

            try await Task.sleep(for: Holders.earlyExit + .milliseconds(100))

            SystemByHand.kill(served.holder.pid, SIGKILL)
            served.holders.heard(.shellEnded(normally: true), from: served.holder)

            await waitUntil(timeout: .seconds(10)) { served.daemon.kept.session(served.session) == nil }

            #expect(served.daemon.kept.session(served.session) == nil)

            await served.daemon.end()
        }
    }

    /// A shell that ended right after it started leaves its session ended, saying so.
    @Test func earlyExitLeavesTheSessionEnded() async throws {
        let folder = try TemporaryFolder.short()

        try await SessionSandbox.run { sandbox in
            let served = try await Self.served(in: folder, sandbox)

            served.holders.heard(.shellEnded(normally: true), from: served.holder)
            SystemByHand.kill(served.holder.pid, SIGKILL)

            await waitUntil(timeout: .seconds(10)) { served.daemon.kept.session(served.session)?.state == .ended }

            #expect(served.daemon.kept.session(served.session)?.endReason == .exited)

            await served.daemon.end()
        }
    }

    /// What a watch of another holder says is not taken: the session is lost.
    @Test func whatAnOlderWatchSaysIsDropped() async throws {
        let folder = try TemporaryFolder.short()

        try await SessionSandbox.run { sandbox in
            let served = try await Self.served(in: folder, sandbox)
            let older = HolderProcess(pid: 1, socket: served.socket, started: 1, executable: "/old", isWatchable: true)

            served.holders.heard(.shellEnded(normally: true), from: older)
            SystemByHand.kill(served.holder.pid, SIGKILL)

            await waitUntil(timeout: .seconds(10)) { served.daemon.kept.session(served.session)?.state == .ended }

            #expect(served.daemon.kept.session(served.session)?.endReason == .lost)

            await served.daemon.end()
        }
    }

    /// A watch that was lost while its holder runs is dialled again at the next look.
    @Test func lostWatchIsDialledAgain() async throws {
        let folder = try TemporaryFolder.short()

        try await SessionSandbox.run { sandbox in
            let served = try await Self.served(in: folder, sandbox)

            served.holders.statusWatches[served.socket]?.cancel()

            await waitUntil { served.holders.statusWatches[served.socket] == nil }

            served.daemon.catalog.look()

            #expect(served.holders.statusWatches[served.socket]?.holder == served.holder)

            await waitUntil { served.holders.awaitingFirstReport.isEmpty }

            #expect(served.daemon.kept.session(served.session)?.state == .running)

            _ = try await served.daemon.peer().ask(.close(id: 5, session: served.session))
            await served.daemon.end()
        }
    }
}
