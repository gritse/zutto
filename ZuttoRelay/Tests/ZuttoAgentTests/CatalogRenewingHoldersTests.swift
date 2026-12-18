//
//  CatalogRenewingHoldersTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The sessions from before an update started again with the agent's real holders
/// (`CatalogKeeper+Renewing.swift`): what stops the renewal while it waits for an old
/// holder's end does not cut that wait short, which would kill every holder being
/// ended.
@Suite(.serialized)
@MainActor
struct CatalogRenewingHoldersTests {
    private static let workspace = LostSessionsCatalog.workspace

    /// Every holder runs another copy's program: each session is from before an
    /// update.
    private struct AnotherCopys: HolderKinship {
        func isOwn(_ holder: HolderProcess) -> Bool {
            false
        }

        func copy(of holder: HolderProcess) -> String? {
            "1"
        }
    }

    /// "End All Sessions and Quit" asked while the renewal waits for the old holder,
    /// which ignores the signal to end: the holder is not killed before its end time,
    /// nothing says it was, and both end once it is gone.
    @Test func endingEverythingWhileAnOldHolderEndsKillsItNoSooner() async throws {
        let folder = try TemporaryFolder.short()
        let log = LogLines()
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

        defer {
            if stubborn.isRunning {
                kill(pid, SIGKILL)
            }
        }

        let daemon = try ServedCatalog(in: folder, holders: { path in
            Holders(program: .agentUnderTest, kinship: { _ in AnotherCopys() }, folder: path, grace: .zero, endTime: .seconds(600), log: log.log, spawn: { _, _ in
                .started(pid, disclaimed: true)
            })
        })

        let peer = try await daemon.peer()
        let session = UUID().uuidString

        _ = await peer.ask(.create(id: 1, CatalogWorkspace(id: Self.workspace, number: 1)))
        _ = await peer.ask(.create(id: 2, session: session, in: Self.workspace))

        let holders = try #require(daemon.holders)
        let socket = try #require(daemon.kept.session(session)?.socket)

        #expect(holders.isOutdated(at: socket))
        #expect(await peer.ask(.restartOutdated(id: 3))?.status == SessionExitStatus.done)

        await waitUntil(timeout: .seconds(20)) { holders.endingHolders.map(\.pid) == [pid] }

        #expect(daemon.kept.session(session)?.endReason == .renewing)

        let ending = Task { await peer.ask(.end(id: 4, all: true)) }

        await waitUntil(timeout: .seconds(20)) { daemon.kept.sessions.isEmpty }
        try await Task.sleep(for: .milliseconds(500))

        #expect(stubborn.isRunning)
        #expect(!log.errors.contains { $0.contains("are killed") })

        // The test ends it, as its end time would.
        kill(pid, SIGKILL)

        #expect(await ending.value?.status == SessionExitStatus.done)

        await daemon.catalog.keeper.answersEnded()

        #expect(!log.errors.contains { $0.contains("are killed") })
        #expect(holders.endingHolders.isEmpty)

        await daemon.end()
    }
}
