//
//  CatalogEndHoldersTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// `end` of every session with the agent's real holders, and `Holders.endAll` alone:
/// the answer once every holder is gone, a holder no look found yet ended too, one
/// that does not end when told killed at the limit, and a look that cannot tell what
/// runs said so.
@Suite(.serialized)
@MainActor
struct CatalogEndHoldersTests {
    private static let workspace = LostSessionsCatalog.workspace

    /// With real holders: the answer comes once every holder is gone.
    @Test func endAllAnswersOnceEveryHolderIsGone() async throws {
        let folder = try TemporaryFolder.short()

        try await SessionSandbox.run { sandbox in
            let daemon = try ServedCatalog(in: folder, holders: HolderReconcilingTests.holders)
            let peer = try await daemon.peer()
            let sessions = [UUID().uuidString, UUID().uuidString]

            _ = await peer.ask(.create(id: 1, CatalogWorkspace(id: Self.workspace, number: 1)))

            for (index, session) in sessions.enumerated() {
                sandbox.sockets.append(folder.url.path + "/" + session)
                _ = await peer.ask(.create(id: 2 + index, session: session, in: Self.workspace))
            }

            let holders = try #require(daemon.holders)
            let running = sessions.compactMap { holders.holder(at: folder.url.path + "/" + $0) }

            #expect(running.count == 2)

            for holder in running {
                sandbox.note(session: holder.pid)
            }

            let reply = await peer.ask(.end(id: 10, all: true))

            #expect(reply?.status == SessionExitStatus.done)
            // None listed any more: a holder is the test process's child here, and
            // one that ended is not reaped yet, so its process id is still there.
            #expect(ProgramProcesses.holders(inside: folder.url.path)?.isEmpty == true)
            #expect(daemon.kept.sessions.isEmpty && daemon.kept.workspaces.isEmpty)

            await daemon.end()
        }
    }

    @Test func holderThatIgnoresTheTermSignalIsKilledAtTheLimit() async throws {
        let folder = try TemporaryFolder.short()
        let log = LogLines()
        let holders = Holders(program: .agentUnderTest, kinship: Holders.kinshipUnderTest, folder: folder.url.path, endTime: .seconds(600), shellProgram: "/bin/cat", log: log.log)
        let stubborn = Process()
        let said = Pipe()

        // A shell that ignores the signal, and runs on as `sleep`, which keeps it
        // ignored.
        stubborn.executableURL = URL(fileURLWithPath: "/bin/sh")
        stubborn.arguments = ["-c", "trap '' TERM; echo ready; exec sleep 60"]
        stubborn.standardOutput = said
        try stubborn.run()

        _ = try said.fileHandleForReading.read(upToCount: 6)

        let pid = stubborn.processIdentifier
        let holder = HolderProcess(pid: pid, socket: folder.url.path + "/x", started: try #require(ProgramProcesses.started(pid)), executable: "/bin/sh")

        holders.adopt(holder)

        #expect(await holders.endAll([holder.socket], within: .milliseconds(300)))

        await waitUntil(timeout: .seconds(20)) { !stubborn.isRunning }

        #expect(stubborn.terminationStatus == SIGKILL)
        #expect(log.errors.contains { $0.contains("still there, and are killed") })
    }

    /// A holder on one of the sockets that no look found yet is ended too, and the
    /// answer waits for it.
    @Test func holderNoLookFoundYetIsEndedToo() async throws {
        let folder = try TemporaryFolder.short()
        let holders = Holders(program: .agentUnderTest, kinship: Holders.kinshipUnderTest, folder: folder.url.path, shellProgram: "/bin/cat", log: .none)
        let sleeping = try ProgramByHand("/bin/sleep", arguments: ["60"])
        let pid = sleeping.processIdentifier
        let holder = HolderProcess(pid: pid, socket: folder.url.path + "/y", started: try #require(ProgramProcesses.started(pid)), executable: "/bin/sleep")

        holders.scan = { _ in [holder] }

        #expect(await holders.endAll([holder.socket], within: .seconds(20)))
        #expect(holders.known(at: holder.socket) == nil)

        await waitUntil(timeout: .seconds(20)) { !sleeping.isRunning }

        #expect(sleeping.terminationStatus == SIGTERM)
    }

    /// A look that cannot tell what runs says so.
    @Test func endAllSaysWhenWhatRunsCannotBeTold() async throws {
        let folder = try TemporaryFolder.short()
        let holders = Holders(program: .agentUnderTest, kinship: Holders.kinshipUnderTest, folder: folder.url.path, shellProgram: "/bin/cat", log: .none)

        holders.scan = { _ in nil }

        #expect(await !holders.endAll([folder.url.path + "/z"], within: .seconds(5)))
    }
}
