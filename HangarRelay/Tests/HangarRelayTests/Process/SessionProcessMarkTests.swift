//
//  SessionProcessMarkTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// Which process a session is, kept so that a signal for it later reaches that process
/// or nobody.
@MainActor
struct SessionProcessMarkTests {
    @Test func processThatRunsIsStillThere() throws {
        let mark = try #require(SessionProcessMark(pid: getpid()))

        #expect(mark.pid == getpid())
        #expect(mark.isStillThere)
        #expect(SessionProcessMark(pid: getpid()) == mark)
    }

    /// A program is started and marked, and then ends: its mark no longer names a
    /// process, whatever gets the number next. `/bin/cat` reads a pipe, and ends
    /// when the pipe does. It is not told to end with a signal: on Linux a program
    /// started with `Process` has the signals blocked that the thread it was
    /// started from has, and never takes one that can be blocked.
    @Test func programThatEndedIsNotThere() async throws {
        let (ends, ended) = AsyncStream.makeStream(of: Void.self)
        let program = Process()
        let typed = Pipe()

        program.executableURL = URL(fileURLWithPath: "/bin/cat")
        program.standardInput = typed
        program.standardOutput = FileHandle.nullDevice
        program.terminationHandler = { _ in
            ended.yield()
        }

        try program.run()

        let mark = try #require(SessionProcessMark(pid: program.processIdentifier))

        #expect(mark.isStillThere)

        try typed.fileHandleForWriting.close()

        // A program that does not end is killed, and the test says so.
        let hasEnded = await TimeLimit.finishes(within: .seconds(20)) {
            for await _ in ends {
                break
            }
        }

        if !hasEnded {
            SystemByHand.kill(mark.pid, SIGKILL)
        }

        #expect(hasEnded)
        #expect(!mark.isStillThere)
        #expect(SessionProcessMark(pid: mark.pid) == nil)
    }

    /// The first process is never a session, and the numbers below it name groups
    /// of processes to a signal: none of them is marked.
    @Test(arguments: [1, 0, -1] as [pid_t])
    func processThatIsNoSessionHasNoMark(_ pid: pid_t) {
        #expect(SessionProcessMark(pid: pid) == nil)
    }
}
