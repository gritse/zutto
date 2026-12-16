//
//  CopyDaemonGoneTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// When another copy's daemon counts as gone, so that the holders of that copy the
/// catalog does not have are the agent's to end: nothing listens on its socket
/// (only a missing or left file says so, and a full queue reads the same on this
/// Mac), no process runs its program as a daemon, and two looks a while apart found
/// it so.
@Suite(.serialized)
@MainActor
struct CopyDaemonGoneTests {
    private typealias R = CatalogReconciler

    @Test func socketThatIsMissingOrLeftBehindIsGoneAndOneThatListensIsNot() throws {
        let folder = try TemporaryFolder.short()
        let listening = folder.url.path + "/listening"
        let stale = folder.url.path + "/stale"
        let listener = try SessionListener(path: listening)

        defer {
            listener.close()
        }

        try SocketByHand.leaveStaleSocket(at: stale)

        #expect(!R.socketIsGone(at: listening))
        #expect(R.socketIsGone(at: folder.url.path + "/missing"))
        #expect(R.socketIsGone(at: stale))
    }

    /// A failure that says nothing of the daemon, as a path too long to connect to,
    /// counts as one that listens.
    @Test func socketThatCannotBeAskedIsNotGone() {
        #expect(!R.socketIsGone(at: String(repeating: "x", count: 200)))
    }

    /// A daemon that listens with its queue full is refused as one that is not there
    /// (ECONNREFUSED on this Mac): a process that runs the copy's program as a daemon
    /// keeps it from counting as gone, whatever its socket says.
    @Test func daemonWhoseProcessRunsIsNotGoneWhateverItsSocketSays() async throws {
        let folder = try TemporaryFolder.short()

        try await SessionSandbox.run { sandbox in
            _ = try await sandbox.startDaemon()

            let mine = folder.url.path + "/daemon-aaaaaaaaaaaaaaaa"

            #expect(R.socketIsGone(at: DaemonSocket.path(ofCopy: "bbbbbbbbbbbbbbbb", besideDaemon: mine)))
            #expect(!R.daemonIsGone(ofCopy: "bbbbbbbbbbbbbbbb", besideDaemon: mine, program: SessionSandbox.agentProgram))
            #expect(R.daemonIsGone(ofCopy: "bbbbbbbbbbbbbbbb", besideDaemon: mine, program: "/nowhere/Zutto Agent"))
        }
    }

    @Test func copysSocketIsWhereItsDaemonListens() {
        let own = ProgramBuild(text: "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa")
        let other = ProgramBuild(text: "c9b3f262f8a19080edcd4ea1c19cce07b052cd9b")
        let mine = DaemonSocket.path(of: .tests, agent: own, in: "/t/")

        #expect(DaemonSocket.path(ofCopy: other.text, besideDaemon: mine) == DaemonSocket.path(of: .tests, agent: other, in: "/t/"))
    }

    @Test func daemonOfAProgramIsFoundAmongTheProcesses() async throws {
        try await SessionSandbox.run { sandbox in
            _ = try await sandbox.startDaemon()

            #expect(ProgramProcesses.isDaemonRunning(SessionSandbox.agentProgram))
            #expect(!ProgramProcesses.isDaemonRunning("/nowhere/Zutto Agent"))
        }
    }

    @Test(arguments: [
        // Found there: forgotten, whatever was found before.
        (isGoneNow: false, since: nil, now: 100_000_000, counts: false, after: nil),
        (isGoneNow: false, since: 1, now: 100_000_000, counts: false, after: nil),
        // Found gone for the first time: remembered, not counted.
        (isGoneNow: true, since: nil, now: 100_000_000, counts: false, after: 100_000_000),
        // Found gone again too soon, then a minute after the first.
        (isGoneNow: true, since: 50_000_000, now: 100_000_000, counts: false, after: 50_000_000),
        (isGoneNow: true, since: 40_000_000, now: 100_000_000, counts: true, after: 40_000_000),
    ] as [(isGoneNow: Bool, since: UInt64?, now: UInt64, counts: Bool, after: UInt64?)])
    func copyCountsAsGoneOnlyAtTwoLooksAMinuteApart(row: (isGoneNow: Bool, since: UInt64?, now: UInt64, counts: Bool, after: UInt64?)) {
        let decided = R.copyCountsAsGone(isGoneNow: row.isGoneNow, since: row.since, now: row.now, after: .seconds(60))

        #expect(decided.counts == row.counts)
        #expect(decided.since == row.after)
    }
}
