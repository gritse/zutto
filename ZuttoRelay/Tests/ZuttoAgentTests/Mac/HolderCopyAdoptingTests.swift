//
//  HolderCopyAdoptingTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// Holders of another copy of the agent, served in the test's own process with real
/// holders, no grace and a list of processes the test gives: one whose session the
/// catalog has is adopted; one the catalog does not have is its copy's daemon's until
/// two looks a while apart found that daemon gone, and an orphan, ended, then (0.6).
/// The processes are
/// `sleep`s, said to run another copy's program.
@Suite(.serialized)
@MainActor
struct HolderCopyAdoptingTests {
    @Test func anotherCopysHolderIsAdoptedForAFiledSessionAndLeftAloneWhileItsDaemonAnswers() async throws {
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

        let other = SessionProgram.agentUnderTest.executable.replacingOccurrences(of: "/Helpers/", with: "/Other/")
        let sleeps = try (0..<2).map { _ in try Self.sleep() }

        defer {
            for sleep in sleeps {
                sleep.terminate()
            }
        }

        let listed = try zip(sleeps, [filed, unknown]).map { sleep, socket in
            HolderProcess(pid: sleep.processIdentifier, socket: socket, started: try #require(ProgramProcesses.started(sleep.processIdentifier)), executable: other)
        }

        let asked = AskedBuilds()
        let served = try ServedCatalog(in: folder, holders: HolderReconcilingTests.holders, scan: { _ in listed }, copyDaemonIsGone: { _, build in
            asked.builds.append(build)

            return false
        })
        let holders = try #require(served.holders)

        served.catalog.look()

        #expect(holders.isCopy(listed[0]) && holders.isCopy(listed[1]))
        #expect(asked.builds == ["Other"])
        #expect(holders.known(at: filed) == .running(listed[0]))
        #expect(holders.known(at: unknown) == nil)
        #expect(served.kept.session(filedID)?.state == .running)
        let running = sleeps.filter { $0.isRunning }

        #expect(running.count == 2)

        await served.end()
    }

    /// Once two looks found its copy's daemon gone, a holder of another copy that the
    /// catalog does not have is an orphan, and is ended; one of the agent inside an
    /// app (no copy) never is.
    @Test func anotherCopysHolderThatTheCatalogDoesNotHaveIsEndedOnceItsDaemonDoesNotAnswer() async throws {
        let folder = try TemporaryFolder.short()

        // A catalog with a file: one that started without spares every holder.
        await (try ServedCatalog(in: folder)).end()

        let other = SessionProgram.agentUnderTest.executable.replacingOccurrences(of: "/Helpers/", with: "/Other/")
        let sleeps = try (0..<2).map { _ in try Self.sleep() }

        defer {
            for sleep in sleeps {
                sleep.terminate()
            }
        }

        let listed = try zip(sleeps, [other, SessionProgram.agentUnderTest.executable + "-in-an-app"]).map { sleep, program in
            HolderProcess(pid: sleep.processIdentifier, socket: folder.url.path + "/" + UUID().uuidString, started: try #require(ProgramProcesses.started(sleep.processIdentifier)), executable: program)
        }

        let served = try ServedCatalog(in: folder, holders: HolderReconcilingTests.holders, scan: { _ in listed }, copyDaemonIsGone: { _, _ in true }, copyGoneAfter: .zero)
        let holders = try #require(served.holders)

        // One look that finds the daemon gone is not enough.
        served.catalog.look()

        #expect(holders.known(at: listed[0].socket) == nil)
        #expect(sleeps[0].isRunning)

        served.catalog.look()

        // Told to end (SIGTERM, then SIGKILL), and watched until it has.
        #expect(holders.known(at: listed[0].socket) == .ending(listed[0]))
        #expect(holders.known(at: listed[1].socket) == nil)
        #expect(sleeps[1].isRunning)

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

/// The builds whose copies' daemons the reconciler asked about.
@MainActor
private final class AskedBuilds {
    var builds: [String] = []
}
