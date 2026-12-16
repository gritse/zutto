//
//  CatalogClaudeSessionsTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// `claude_sessions`: the agent lists, with a `claude` that is a script the test
/// writes, the Claude Code sessions that run outside its catalog, each once.
@Suite(.serialized)
@MainActor
struct CatalogClaudeSessionsTests {
    private static let workspace = "0C1D2E3F-0000-4000-8000-000000000001"
    private static let inCatalog = "5d6e7f80-1111-4222-8333-944455556666"
    private static let inHolder = "6e7f8091-1111-4222-8333-944455556666"
    private static let outside = "7f8091a2-1111-4222-8333-944455556666"

    /// When every process of the test's started: before its sessions.
    private static let processStart: UInt64 = 1_764_000_000_000_000

    /// A line of the listing.
    private static func entry(_ pid: Int, _ id: String, kind: String = "interactive", extra: String = "") -> String {
        #"{"pid":\#(pid),"sessionId":"\#(id)","cwd":"/x","kind":"\#(kind)","startedAt":1765000000000\#(extra)}"#
    }

    /// Four sessions: one the catalog has, one under a holder of the catalog's, one
    /// outside it, and one in the background.
    private static let usual = "[" + [
        entry(3001, inCatalog),
        entry(2002, inHolder),
        entry(4001, outside, extra: #","name":"fix the build","status":"busy""#),
        entry(5001, UUID().uuidString, kind: "background"),
    ].joined(separator: ",") + "]"

    private static func tracking(of daemon: ServedCatalog) throws -> ClaudeTracking {
        try #require(daemon.catalog.keeper.reports.tracking as? ClaudeTracking)
    }

    /// A catalog with two sessions: the first has a Claude Code session, the second
    /// a holder, process 1000, which the keeper knows or only a look at the folder
    /// finds; `claude` is the script in `folder`, and the outside session has a
    /// transcript.
    private static func served(claudeIn folder: TemporaryFolder, holderIsKnown: Bool = true) async throws -> (ServedCatalog, CatalogPeer) {
        let daemon = try ServedCatalog()
        let peer = try await daemon.peer()
        let first = UUID().uuidString
        let second = UUID().uuidString
        let reports = daemon.catalog.keeper.reports

        _ = await peer.ask(.create(id: 1, CatalogWorkspace(id: workspace, number: 1)))
        _ = await peer.ask(.create(id: 2, session: first, in: workspace))
        _ = await peer.ask(.create(id: 3, session: second, in: workspace))

        var changed = daemon.kept
        let event = changed.set(claude: CatalogClaude(id: inCatalog), session: first)

        #expect(daemon.catalog.keeper.commit(changed, events: [try #require(event)]))

        let socket = try #require(daemon.kept.session(second)?.socket)
        let holder = HolderProcess(pid: 1000, socket: socket, started: 1, executable: "/t/Zutto Agent")

        if holderIsKnown {
            daemon.fakeHolding?.running[socket] = holder
        }

        reports.holdersInFolder = { _ in holderIsKnown ? [] : [holder] }
        reports.parentProcess = { [2002: 2001, 2001: 1000, 1000: 1][$0] ?? 1 }
        reports.processStarted = { $0 == 4002 ? nil : $0 == 4003 ? processStart * 2 : processStart }

        let transcripts = folder.url.path + "/config/projects/p"

        try FileManager.default.createDirectory(atPath: transcripts, withIntermediateDirectories: true)
        _ = FileManager.default.createFile(atPath: transcripts + "/\(outside).jsonl", contents: Data())

        let tracking = try Self.tracking(of: daemon)

        tracking.searchFolders = { [folder.url.path] }
        tracking.claudeFolder = folder.url.appending(path: "config")

        return (daemon, peer)
    }

    private static let listedOutside = CatalogClaudeSession(
        id: outside,
        name: "fix the build",
        directory: "/x",
        state: "busy",
        startedAt: 1_765_000_000_000,
        pid: 4001,
        hasConversation: true
    )

    /// Only the session outside the catalog is listed: not the one the catalog has,
    /// not the one in a holder's process tree, not one in the background.
    @Test(arguments: [true, false])
    func listsOnlyTheSessionsOutsideTheCatalog(holderIsKnown: Bool) async throws {
        let folder = try TemporaryFolder()

        _ = try FakeClaude.write(in: folder, answer: Self.usual)

        let (daemon, peer) = try await Self.served(claudeIn: folder, holderIsKnown: holderIsKnown)
        let reply = await peer.ask(.claudeSessions(id: 10))

        #expect(reply?.status == SessionExitStatus.done)
        #expect(reply?.claudeSessions == [Self.listedOutside])

        await daemon.end()
    }

    /// Ids are compared and listed in lowercase, each once: the catalog's own in
    /// capitals is left out, and the outside one, which runs twice, is listed once.
    @Test func idsAreComparedWithoutCaseAndListedOnce() async throws {
        let folder = try TemporaryFolder()
        let answer = "[" + [
            Self.entry(3001, Self.inCatalog.uppercased()),
            Self.entry(4001, Self.outside.uppercased(), extra: #","name":"fix the build","status":"busy""#),
            Self.entry(4004, Self.outside),
        ].joined(separator: ",") + "]"

        _ = try FakeClaude.write(in: folder, answer: answer)

        let (daemon, peer) = try await Self.served(claudeIn: folder)

        #expect(await peer.ask(.claudeSessions(id: 10))?.claudeSessions == [Self.listedOutside])

        await daemon.end()
    }

    /// A process that is gone, or one that started after its session did, as its
    /// number is another's by now, is not listed.
    @Test func goneOrLaterProcessIsLeftOut() async throws {
        let folder = try TemporaryFolder()
        let answer = "[" + [Self.entry(4002, UUID().uuidString), Self.entry(4003, UUID().uuidString)].joined(separator: ",") + "]"

        _ = try FakeClaude.write(in: folder, answer: answer)

        let (daemon, peer) = try await Self.served(claudeIn: folder)

        #expect(await peer.ask(.claudeSessions(id: 10))?.claudeSessions == [])

        await daemon.end()
    }

    @Test func atMostSixtyFourAreListed() async throws {
        let folder = try TemporaryFolder()
        let answer = "[" + (0..<70).map { Self.entry(6000 + $0, UUID().uuidString) }.joined(separator: ",") + "]"

        _ = try FakeClaude.write(in: folder, answer: answer)

        let (daemon, peer) = try await Self.served(claudeIn: folder)

        #expect(await peer.ask(.claudeSessions(id: 10))?.claudeSessions?.count == CatalogLimits.claudeSessions)

        await daemon.end()
    }

    /// No `claude` in any folder is its own status, which names the folders.
    @Test func noClaudeIsSaidWithTheFoldersLookedIn() async throws {
        let folder = try TemporaryFolder()
        let (daemon, peer) = try await Self.served(claudeIn: folder)
        let reply = await peer.ask(.claudeSessions(id: 10))

        #expect(reply?.status == CatalogReply.claudeNotFoundStatus)
        #expect(reply?.message?.contains(folder.url.path) == true)
        #expect(reply?.claudeSessions == nil)

        await daemon.end()
    }

    /// A `claude` that prints nothing, or what is no list, did not answer.
    @Test(arguments: ["", "Unknown command: agents"])
    func emptyOrUnreadableOutputIsNoAnswer(output: String) async throws {
        let folder = try TemporaryFolder()

        _ = try FakeClaude.write(in: folder, answer: output)

        let (daemon, peer) = try await Self.served(claudeIn: folder)

        #expect(await peer.ask(.claudeSessions(id: 10))?.status == CatalogReply.claudeNoAnswerStatus)

        await daemon.end()
    }

    /// A `claude` that does not answer has the next one asked; the one last seen in
    /// front of a session is one more.
    @Test func nextClaudeIsAskedWhenOneDoesNotAnswer() async throws {
        let silent = try TemporaryFolder()
        let answering = try TemporaryFolder()

        _ = try FakeClaude.write(in: silent)

        let seen = try FakeClaude.write(in: answering, answer: Self.usual)
        let (daemon, peer) = try await Self.served(claudeIn: silent)

        try Self.tracking(of: daemon).seenExecutable = seen

        #expect(await peer.ask(.claudeSessions(id: 10))?.claudeSessions?.map(\.id) == [Self.outside])

        await daemon.end()
    }

    /// A `claude` that does not answer in time is given up, and killed with what it
    /// started.
    @Test func claudeThatDoesNotAnswerInTimeIsKilled() async throws {
        let folder = try TemporaryFolder()

        _ = try FakeClaude.write(in: folder, sleeping: 30, answer: Self.usual)

        let (daemon, peer) = try await Self.served(claudeIn: folder)

        try Self.tracking(of: daemon).listingLimit = .milliseconds(500)

        #expect(await peer.ask(.claudeSessions(id: 10))?.status == CatalogReply.claudeNoAnswerStatus)

        try await FakeClaude.expectGone(in: folder)

        await daemon.end()
    }

    /// A listing under way when the keeper closes is ended, with what it ran.
    @Test func listingIsEndedWhenTheKeeperCloses() async throws {
        let folder = try TemporaryFolder()

        _ = try FakeClaude.write(in: folder, sleeping: 30, answer: Self.usual)

        let (daemon, peer) = try await Self.served(claudeIn: folder)
        let tracking = try Self.tracking(of: daemon)

        // Not about the limits: a busy run reaches no limit before the close.
        tracking.listingLimit = .seconds(60)
        tracking.listingBudget = .seconds(60)

        let asked = Task { await peer.ask(.claudeSessions(id: 10)) }

        await waitUntil { FileManager.default.fileExists(atPath: folder.url.path + "/child") }

        daemon.catalog.keeper.close()

        #expect(await asked.value?.status == CatalogReply.handingOverStatus)

        try await FakeClaude.expectGone(in: folder)

        await daemon.end()
    }
}
