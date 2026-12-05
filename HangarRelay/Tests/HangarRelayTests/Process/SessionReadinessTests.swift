//
//  SessionReadinessTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// The line a session says to whoever started it, once it listens or cannot, and the
/// numbers the program exits with, which the app on another machine goes by.
struct SessionReadinessTests {
    @Test func readinessIsWrittenAsOneLineAndReadBack() {
        #expect(SessionReadiness.ready.line == "ready\n")
        #expect(SessionReadiness.listensAlready.line == "listens already\n")
        #expect(SessionReadiness.failed("bind failed: Permission denied").line == "error: bind failed: Permission denied\n")
        #expect(SessionReadiness(line: "ready\n") == .ready)
        #expect(SessionReadiness(line: "ready") == .ready)
        #expect(SessionReadiness(line: "listens already\n") == .listensAlready)
        #expect(SessionReadiness(line: "listens already") == .listensAlready)
        #expect(SessionReadiness(line: "error: bind failed: Permission denied") == .failed("bind failed: Permission denied"))
    }

    /// A reason that is worded as the other lines are is still a reason.
    @Test func reasonIsReadAsAReasonWhateverItSays() {
        #expect(SessionReadiness(line: "error: ready") == .failed("ready"))
        #expect(SessionReadiness(line: "error: listens already") == .failed("listens already"))
    }

    @Test(arguments: ["", "\n", "readying", "ok", "Error: no", "listens", "listens already there"])
    func lineThatIsNeitherIsNotRead(line: String) {
        #expect(SessionReadiness(line: line) == nil)
    }

    /// The statuses are an interface between versions: the app on one machine goes by
    /// what the program on another exits with. A number that changes here changes
    /// what an app that is out already makes of it.
    @Test func exitStatusesAreTheNumbersTheyWereWrittenDownAs() {
        #expect(SessionExitStatus.done == 0)
        #expect(SessionExitStatus.usage == 64)
        #expect(SessionExitStatus.noSession == 69)
        #expect(SessionExitStatus.endedEarly == 70)
        #expect(SessionExitStatus.systemFailure == 71)
        #expect(SessionExitStatus.listensAlready == 73)
        #expect(SessionExitStatus.noAnswer == 75)
        #expect(SessionExitStatus.notOurs == 77)
    }
}
