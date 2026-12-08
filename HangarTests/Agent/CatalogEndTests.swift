//
//  CatalogEndTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// What the agent does when it is asked to `end` a session, or every one ("End All
/// Sessions and Quit", `CatalogKeeper+Ending.swift`): the sessions kept as ended
/// because they were asked, their holders ended, also one being started, the lost
/// sessions that wait to be started again no longer started, and the answer only
/// once every holder is gone.
@Suite(.serialized)
@MainActor
struct CatalogEndTests {
    private static let workspace = LostSessionsCatalog.workspace

    /// Every session, running or ended, is ended as asked, each holder's socket is
    /// ended, and the answer is done.
    @Test func endAllEndsEverySessionAsAskedAndItsHolder() async throws {
        let served = try await LostSessionsCatalog.served([.lost, .exited])
        let holding = try #require(served.holding)
        let running = UUID().uuidString

        _ = await served.peer.ask(.create(id: 30, session: running, in: Self.workspace))

        let reply = await served.peer.ask(.end(id: 31, all: true))
        let sessions = served.sessions + [running]

        #expect(reply?.status == SessionExitStatus.done)
        #expect(sessions.map { served.daemon.kept.session($0)?.state } == [.ended, .ended, .ended])
        #expect(sessions.map { served.daemon.kept.session($0)?.endReason } == [.asked, .asked, .asked])
        #expect(Set(holding.ended) == Set(sessions.compactMap { served.daemon.kept.session($0)?.socket }))
        #expect(holding.endAllLimits == [CatalogKeeper.endLimit])
        #expect(served.peer.events.filter { $0.event == CatalogEvent.sessionEndedWord }.count >= 3)

        await served.daemon.end()
    }

    /// A session ended as asked already is not told again; the workspaces stay.
    @Test func endAllTellsNothingOfSessionsEndedAsAskedAlready() async throws {
        let served = try await LostSessionsCatalog.served([.asked, .asked])
        let revision = served.daemon.kept.revision

        let reply = await served.peer.ask(.end(id: 31, all: true))

        #expect(reply?.status == SessionExitStatus.done)
        #expect(served.daemon.kept.revision == revision)
        #expect(served.daemon.kept.workspaces.map(\.id) == [Self.workspace])

        await served.daemon.end()
    }

    /// One session alone is ended as asked; one that is not there is not applicable.
    @Test func endOfOneSessionEndsItAlone() async throws {
        let served = try await LostSessionsCatalog.served([.lost, .lost])
        let holding = try #require(served.holding)

        let reply = await served.peer.ask(.end(id: 31, session: served.sessions[0]))
        let missing = await served.peer.ask(.end(id: 32, session: UUID().uuidString))

        #expect(reply?.status == SessionExitStatus.done)
        #expect(missing?.status == CatalogReply.notApplicableStatus)
        #expect(served.sessions.map { served.daemon.kept.session($0)?.endReason } == [.asked, .lost])
        #expect(holding.ended.last == served.socket(0))

        await served.daemon.end()
    }

    /// The lost sessions waiting to be started again at the agent's start are not
    /// started any more, and the one whose start was under way stays ended.
    @Test func endAllCancelsTheRestartsAndTheStartUnderWayStaysEnded() async throws {
        let served = try await LostSessionsCatalog.served([.lost, .lost, .lost])
        let holding = try #require(served.holding)

        holding.holdsStarts = true
        served.keeper.restartLost(served.sessions)

        await waitUntil { holding.startsWaiting == 1 }

        let reply = await served.peer.ask(.end(id: 31, all: true))

        holding.releaseStarts()

        await waitUntil { served.keeper.answering.count == 0 }

        #expect(reply?.status == SessionExitStatus.done)
        #expect(served.started().count == 1)
        #expect(served.restarted().isEmpty)
        #expect(served.sessions.map { served.daemon.kept.session($0)?.endReason } == [.asked, .asked, .asked])

        await served.daemon.end()
    }

    /// A keeper that hands the catalog over answers 76, which the window asks again
    /// of the next agent.
    @Test func endWhileHandingOverIsAnsweredAsHandingOver() async throws {
        let served = try await LostSessionsCatalog.served([.lost, .lost])

        served.keeper.close()

        let reply = await served.peer.ask(.end(id: 31, all: true))

        #expect(reply?.status == CatalogReply.handingOverStatus)
        #expect(served.daemon.kept.session(served.sessions[0])?.endReason == .lost)

        await served.daemon.end()
    }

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
            #expect(sessions.map { daemon.kept.session($0)?.endReason } == [.asked, .asked])

            await daemon.end()
        }
    }
}

/// `Holders.endAll` alone: a holder that does not end when told is killed once the
/// limit is over, and the call returns then.
@Suite(.serialized)
@MainActor
struct HolderEndAllTests {
    @Test func holderThatIgnoresTheTermSignalIsKilledAtTheLimit() async throws {
        let folder = try TemporaryFolder.short()
        let log = LogLines()
        let holders = Holders(program: .agentInThisApp, folder: folder.url.path, endTime: .seconds(600), shellProgram: "/bin/cat", log: log.log)
        let stubborn = Process()
        let said = Pipe()

        stubborn.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        stubborn.arguments = ["-e", "$SIG{TERM} = 'IGNORE'; $| = 1; print \"ready\\n\"; sleep 60"]
        stubborn.standardOutput = said
        try stubborn.run()

        _ = try said.fileHandleForReading.read(upToCount: 6)

        let pid = stubborn.processIdentifier
        let holder = HolderProcess(pid: pid, socket: folder.url.path + "/x", started: try #require(ProgramProcesses.started(pid)), executable: "/usr/bin/perl")

        holders.adopt(holder)
        await holders.endAll([holder.socket], within: .milliseconds(300))

        await waitUntil(timeout: .seconds(20)) { !stubborn.isRunning }

        #expect(stubborn.terminationStatus == SIGKILL)
        #expect(log.errors.contains { $0.contains("still there, and are killed") })
    }
}
