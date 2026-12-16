//
//  CatalogRetiringHoldersTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// A holder that the agent told to end, of a session closed just before a newer
/// agent asked for the catalog, is ended before the lock is let go: waited for a
/// while, and killed when it does not end, as the next agent would not know it.
@Suite(.serialized)
@MainActor
struct CatalogRetiringHoldersTests {
    @Test func holderThatIgnoresTheTermSignalIsKilledBeforeTheHandOver() async throws {
        let limits = CatalogServingLimits(helloTime: .seconds(60), handover: .milliseconds(300))
        let served = try ServedCatalog(limits: limits, holders: { folder in
            Holders(program: .agentUnderTest, kinship: Holders.kinshipUnderTest, folder: folder, endTime: .seconds(600), shellProgram: "/bin/cat", log: .none)
        })
        let holders = try #require(served.holders)
        let stubborn = Process()
        let said = Pipe()

        // A shell that ignores the signal, and runs on as `sleep`, which keeps it
        // ignored.
        stubborn.executableURL = URL(fileURLWithPath: "/bin/sh")
        stubborn.arguments = ["-c", "trap '' TERM; echo ready; exec sleep 60"]
        stubborn.standardOutput = said
        try stubborn.run()

        // It ignores the signal once it said so.
        _ = try said.fileHandleForReading.read(upToCount: 6)

        let pid = stubborn.processIdentifier
        let holder = HolderProcess(pid: pid, socket: served.folder.url.path + "/x", started: try #require(ProgramProcesses.started(pid)), executable: "/bin/sh")

        holders.terminate(holder)

        #expect(holders.endingHolders == [holder])

        let newer = try await served.peer()

        #expect(await newer.ask(.retire(id: 1, agent: 8))?.status == SessionExitStatus.done)

        await waitUntil(timeout: .seconds(20)) { !stubborn.isRunning }

        #expect(!stubborn.isRunning)
        #expect(stubborn.terminationReason == .uncaughtSignal && stubborn.terminationStatus == SIGKILL)
        #expect(await served.exitStatus() == EX_OK)
    }
}
