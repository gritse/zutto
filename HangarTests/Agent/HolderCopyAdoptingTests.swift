//
//  HolderCopyAdoptingTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// Holders of another copy of the agent, served in the test's own process with real
/// holders, no grace and a list of processes the test gives: one whose session the
/// catalog has is adopted, one the catalog does not have is left alone, whatever its
/// age, until the old local sessions are gone (0.6, step 8). The processes are
/// `sleep`s, said to run another copy's program.
@Suite(.serialized)
@MainActor
struct HolderCopyAdoptingTests {
    @Test func anotherCopysHolderIsAdoptedForAFiledSessionAndLeftAloneOtherwise() async throws {
        let folder = try TemporaryFolder.short()
        let filedID = UUID().uuidString
        let filed = folder.url.path + "/" + filedID
        let unknown = folder.url.path + "/" + UUID().uuidString

        // The catalog has the one session, whose holder is gone.
        let first = try ServedCatalog(in: folder)
        let peer = try await first.peer()
        let workspace = CatalogWorkspace(id: "0C1D2E3F-0000-4000-8000-000000000003", number: 1)

        _ = await peer.ask(.create(id: 1, workspace))
        _ = await peer.ask(.create(id: 2, session: filedID, in: workspace.id))
        await first.end()

        let other = SessionProgram.agentInThisApp.executable.replacingOccurrences(of: "/Helpers/", with: "/Other/")
        let sleeps = try (0..<2).map { _ in try Self.sleep() }

        defer {
            for sleep in sleeps {
                sleep.terminate()
            }
        }

        let listed = try zip(sleeps, [filed, unknown]).map { sleep, socket in
            HolderProcess(pid: sleep.processIdentifier, socket: socket, started: try #require(ProgramProcesses.started(sleep.processIdentifier)), executable: other)
        }

        let served = try ServedCatalog(in: folder, holders: HolderReconcilingTests.holders, scan: { _ in listed })
        let holders = try #require(served.holders)

        served.catalog.look()

        #expect(holders.isCopy(listed[0]) && holders.isCopy(listed[1]))
        #expect(holders.known(at: filed) == .running(listed[0]))
        #expect(holders.known(at: unknown) == nil)
        #expect(served.kept.session(filedID)?.state == .running)
        let running = sleeps.filter { $0.isRunning }

        #expect(running.count == 2)

        await served.end()
    }

    private static func sleep() throws -> Process {
        let process = Process()

        process.executableURL = URL(fileURLWithPath: "/bin/sleep")
        process.arguments = ["60"]
        try process.run()

        return process
    }
}
