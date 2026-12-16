//
//  CatalogEndTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// What the agent does when it is asked to `end` every session ("End All Sessions and
/// Quit", `CatalogKeeper+Ending.swift`), served in the test's own process with
/// holders that start nothing (`FakeHolding`): every workspace and session closed,
/// their holders ended, also one being started, the sessions waiting to be started
/// again no longer started, no session made meanwhile, the login job taken away, and
/// the answer only once every holder is gone.
@Suite(.serialized)
@MainActor
struct CatalogEndTests {
    private static let workspace = LostSessionsCatalog.workspace

    private static func closed(_ events: [CatalogEvent], _ word: String) -> Int {
        events.filter { $0.event == word }.count
    }

    /// Every workspace and session, running or ended, is closed, and each holder's
    /// socket is ended; nothing is kept.
    @Test func endAllClosesEveryWorkspaceAndSessionAndEndsTheirHolders() async throws {
        let served = try await LostSessionsCatalog.served([.lost, .exited])
        let holding = try #require(served.holding)
        let running = UUID().uuidString

        _ = await served.peer.ask(.create(id: 30, session: running, in: Self.workspace))

        let sockets = (served.sessions + [running]).compactMap { served.daemon.kept.session($0)?.socket }
        let reply = await served.peer.ask(.end(id: 31, all: true))

        #expect(reply?.status == SessionExitStatus.done)
        #expect(served.daemon.kept.workspaces.isEmpty)
        #expect(served.daemon.kept.sessions.isEmpty)
        #expect(Set(holding.ended) == Set(sockets))
        #expect(holding.endAllLimits == [CatalogKeeper.endLimit])
        #expect(Self.closed(served.peer.events, CatalogEvent.sessionClosedWord) == 3)
        #expect(Self.closed(served.peer.events, CatalogEvent.workspaceClosedWord) == 1)

        await served.daemon.end()
    }

    /// An empty catalog is done at once, with no event.
    @Test func endAllOfAnEmptyCatalogTellsNothing() async throws {
        let served = try await LostSessionsCatalog.served([.lost, .lost])

        _ = await served.peer.ask(.end(id: 31, all: true))

        let revision = served.daemon.kept.revision
        let reply = await served.peer.ask(.end(id: 32, all: true))

        #expect(reply?.status == SessionExitStatus.done)
        #expect(served.daemon.kept.revision == revision)

        await served.daemon.end()
    }

    /// An `end` of one session is refused, also while a restart is under way.
    @Test func endOfOneSessionIsRefused() async throws {
        let served = try await LostSessionsCatalog.served([.lost, .lost])
        let holding = try #require(served.holding)

        holding.holdsStarts = true
        served.keeper.restartLost(served.sessions)

        await waitUntil { holding.startsWaiting == 1 }

        let reply = await served.peer.ask(.end(id: 31, session: served.sessions[0]))

        holding.releaseStarts()

        await waitUntil { served.keeper.isDoneRestarting }

        #expect(reply?.status == SessionExitStatus.usage)
        #expect(served.daemon.kept.sessions.count == 2)
        #expect(holding.endAllLimits.isEmpty)

        await served.daemon.end()
    }

    /// The lost sessions waiting to be started again at the agent's start are not
    /// started any more, and the one whose start was under way is not kept.
    @Test func endAllCancelsTheRestartsAndTheStartUnderWayIsNotKept() async throws {
        let served = try await LostSessionsCatalog.served([.lost, .lost, .lost])
        let holding = try #require(served.holding)

        holding.holdsStarts = true
        served.keeper.restartLost(served.sessions)

        await waitUntil { holding.startsWaiting == 1 }

        let ending = Task { await served.peer.ask(.end(id: 31, all: true)) }

        await waitUntil { served.daemon.kept.sessions.isEmpty }

        holding.releaseStarts()

        let reply = await ending.value

        await waitUntil { served.keeper.isDoneRestarting }

        #expect(reply?.status == SessionExitStatus.done)
        #expect(served.started().count == 1)
        #expect(served.restarted().isEmpty)
        #expect(served.daemon.kept.sessions.isEmpty)

        await served.daemon.end()
    }

    /// A keeper that hands the catalog over answers 76, which the window asks again
    /// of the next agent.
    @Test func endWhileHandingOverIsAnsweredAsHandingOver() async throws {
        let served = try await LostSessionsCatalog.served([.lost, .lost])

        served.keeper.close()

        let reply = await served.peer.ask(.end(id: 31, all: true))

        #expect(reply?.status == CatalogReply.handingOverStatus)
        #expect(served.daemon.kept.sessions.count == 2)

        await served.daemon.end()
    }

    /// A session asked for while every one is being ended is refused, so that none
    /// is left running.
    @Test func aSessionAskedForWhileEveryOneIsEndedIsRefused() async throws {
        let served = try await LostSessionsCatalog.served([.lost, .lost])
        let holding = try #require(served.holding)
        let other = try await served.daemon.peer()
        var created: CatalogReply?

        holding.whileEndingAll = {
            created = await other.ask(.create(id: 50, session: UUID().uuidString, in: Self.workspace))
        }

        let reply = await served.peer.ask(.end(id: 31, all: true))

        #expect(reply?.status == SessionExitStatus.done)
        #expect(created?.status == CatalogReply.notApplicableStatus)
        #expect(served.daemon.kept.sessions.isEmpty)

        other.close()
        await served.daemon.end()
    }

    /// When the system does not say what runs, a holder may be left: not done.
    @Test func endAllIsNotDoneWhenWhatRunsCannotBeTold() async throws {
        let served = try await LostSessionsCatalog.served([.lost, .lost])
        let holding = try #require(served.holding)

        holding.cannotTellWhatRuns = true

        let reply = await served.peer.ask(.end(id: 31, all: true))

        #expect(reply?.status == SessionExitStatus.noAnswer)

        await served.daemon.end()
    }

    /// The login job goes before the answer: nothing starts at the next login.
    @Test func endAllTakesTheLoginJobAway() async throws {
        let served = try await LostSessionsCatalog.served([.lost, .lost])
        let folder = try TemporaryFolder()
        let prefix = "com.secfolder.Zutto.tests.agent."
        let job = folder.url.path + "/" + prefix + "abc.plist"
        let other = folder.url.path + "/com.example.other.plist"

        for file in [job, other] {
            try Data("x".utf8).write(to: URL(fileURLWithPath: file))
        }

        served.keeper.loginJob = LoginJob(folder: folder.url.path, copyJob: "/nowhere", prefix: prefix)

        let reply = await served.peer.ask(.end(id: 31, all: true))

        #expect(reply?.status == SessionExitStatus.done)
        #expect(!FileManager.default.fileExists(atPath: job))
        #expect(FileManager.default.fileExists(atPath: other))

        await served.daemon.end()
    }
}
