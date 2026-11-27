//
//  ProcessRunnerTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar

/// These tests run small programs that come with the system: `echo`, `printenv` and
/// `sleep`. No shell is started.
///
/// A program that is to be ended sleeps for half a minute, far longer than a test takes.
/// A test that failed to end it would get its output in the end, and not the error it
/// expects.
struct ProcessRunnerTests {
    private static let plenty = Duration.seconds(30)

    @Test func outputIsWhatTheProgramPrinted() async throws {
        let output = try await ProcessRunner.output(
            of: "/bin/echo",
            arguments: ["hello"],
            environment: [:],
            timeout: Self.plenty
        )

        #expect(String(decoding: output, as: UTF8.self) == "hello\n")
    }

    @Test func programIsStartedWithTheGivenVariables() async throws {
        let output = try await ProcessRunner.output(
            of: "/usr/bin/printenv",
            arguments: ["HANGAR_TEST"],
            environment: ["HANGAR_TEST": "given"],
            timeout: Self.plenty
        )

        #expect(String(decoding: output, as: UTF8.self) == "given\n")
    }

    @Test func programThatIsNotThereFails() async {
        await #expect(throws: ProcessRunError.self) {
            try await ProcessRunner.output(
                of: "/nowhere/no-such-program",
                arguments: [],
                environment: [:],
                timeout: Self.plenty
            )
        }
    }

    @Test func programThatDoesNotEndInTimeIsEnded() async {
        await #expect(throws: ProcessRunError.timedOut) {
            try await ProcessRunner.output(
                of: "/bin/sleep",
                arguments: ["30"],
                environment: [:],
                timeout: .milliseconds(100)
            )
        }
    }

    /// Before, the wait ended with the task while the program was still running, and
    /// asking how the program had ended brought the app down.
    @Test func cancellingTheTaskEndsTheProgram() async throws {
        let run = Task {
            try await ProcessRunner.output(
                of: "/bin/sleep",
                arguments: ["30"],
                environment: [:],
                timeout: Self.plenty
            )
        }

        try await Task.sleep(for: .milliseconds(100))

        run.cancel()

        await #expect(throws: ProcessRunError.cancelled) {
            try await run.value
        }
    }

    @Test func taskThatWasCancelledBeforehandEndsTheProgramAtOnce() async {
        let run = Task {
            withUnsafeCurrentTask { $0?.cancel() }

            return try await ProcessRunner.output(
                of: "/bin/sleep",
                arguments: ["30"],
                environment: [:],
                timeout: Self.plenty
            )
        }

        await #expect(throws: ProcessRunError.cancelled) {
            try await run.value
        }
    }
}
